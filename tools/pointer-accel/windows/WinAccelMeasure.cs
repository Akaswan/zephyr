// WinAccelMeasure -- record Windows' touchpad acceleration curve.
//
// Logs two signals per motion event:
//   * the raw device delta, from Raw Input (WM_INPUT / RAWMOUSE), which is
//     documented as bypassing pointer ballistics;
//   * the cursor position afterwards, from GetCursorPos, which is post-ballistics.
//
// gain = |cursor delta| / |raw delta|, binned by raw speed, IS the curve. Same
// quantity the Linux side measures from libinput's accelerated vs unaccelerated
// deltas, on the same physical touchpad (31 units/mm), so the two are directly
// comparable.
//
// If RAWMOUSE turns out to be POST-acceleration for a precision touchpad -- the
// OS synthesises mouse input from the digitizer and it is not documented which
// side of ballistics that happens on -- then measured gain will come out as a
// flat 1.00 and we will need to parse the HID digitizer reports instead. The
// data tells us which, so this is worth trying first: it is far less work.
//
// No install needed on Windows. Compile with the csc.exe that ships with .NET
// Framework (see run.bat).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

static class Native
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUTDEVICE
    {
        public ushort usUsagePage;
        public ushort usUsage;
        public uint dwFlags;
        public IntPtr hwndTarget;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }

    public const uint RIDEV_INPUTSINK = 0x00000100;
    public const uint RID_INPUT = 0x10000003;
    public const uint RIM_TYPEMOUSE = 0;
    public const int WM_INPUT = 0x00FF;

    // SystemParametersInfo actions -- recorded so the measurement can be
    // normalised later. What we measure is curve x slider, and without the
    // slider value the curve alone cannot be recovered.
    public const uint SPI_GETMOUSE = 0x0003;
    public const uint SPI_GETMOUSESPEED = 0x0070;

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterRawInputDevices(
        RAWINPUTDEVICE[] pRawInputDevices, uint uiNumDevices, uint cbSize);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint GetRawInputData(IntPtr hRawInput, uint uiCommand,
        IntPtr pData, ref uint pcbSize, uint cbSizeHeader);

    [DllImport("user32.dll")]
    public static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll")]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam,
        IntPtr pvParam, uint fWinIni);

    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();

    [DllImport("user32.dll")]
    public static extern int GetSystemMetrics(int nIndex);

    [DllImport("kernel32.dll")]
    public static extern bool QueryPerformanceCounter(out long v);

    [DllImport("kernel32.dll")]
    public static extern bool QueryPerformanceFrequency(out long v);
}

class Recorder : Form
{
    readonly StreamWriter _out;
    readonly long _freq;
    readonly int _screenW, _screenH;
    long _t0;
    int _lastX, _lastY;
    bool _havePos;
    public long Samples;

    public Recorder(StreamWriter w, int seconds)
    {
        _out = w;
        Native.QueryPerformanceFrequency(out _freq);
        _screenW = Native.GetSystemMetrics(0);
        _screenH = Native.GetSystemMetrics(1);

        // A message-only window still receives WM_INPUT with RIDEV_INPUTSINK,
        // and keeps this off the screen and out of the way of the measurement.
        Visible = false;
        ShowInTaskbar = false;
        WindowState = FormWindowState.Minimized;

        var rid = new Native.RAWINPUTDEVICE[1];
        rid[0].usUsagePage = 0x01;   // generic desktop
        rid[0].usUsage = 0x02;       // mouse
        rid[0].dwFlags = Native.RIDEV_INPUTSINK;  // deliver even when unfocused
        rid[0].hwndTarget = Handle;

        if (!Native.RegisterRawInputDevices(rid, 1,
                (uint)Marshal.SizeOf(typeof(Native.RAWINPUTDEVICE))))
            throw new Exception("RegisterRawInputDevices failed: " +
                                Marshal.GetLastWin32Error());

        var timer = new Timer { Interval = seconds * 1000 };
        timer.Tick += (s, e) => { timer.Stop(); Close(); };
        timer.Start();
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == Native.WM_INPUT)
            Handle_WM_INPUT(m.LParam);
        base.WndProc(ref m);
    }

    void Handle_WM_INPUT(IntPtr hRawInput)
    {
        uint size = 0;
        uint headerSize = (uint)(Marshal.SizeOf(typeof(uint)) * 2 + IntPtr.Size * 2);

        if (Native.GetRawInputData(hRawInput, Native.RID_INPUT, IntPtr.Zero,
                                   ref size, headerSize) != 0 || size == 0)
            return;

        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try
        {
            if (Native.GetRawInputData(hRawInput, Native.RID_INPUT, buf,
                                       ref size, headerSize) != size)
                return;

            uint type = (uint)Marshal.ReadInt32(buf, 0);
            if (type != Native.RIM_TYPEMOUSE)
                return;

            long hDevice = IntPtr.Size == 8
                ? Marshal.ReadInt64(buf, 8)
                : Marshal.ReadInt32(buf, 8);

            // RAWMOUSE begins immediately after RAWINPUTHEADER. Within it:
            // usFlags(2) + pad(2) + ulButtons(4) + ulRawButtons(4) then lLastX,
            // lLastY. Read the two deltas at their offsets rather than
            // marshalling the union, which does not round-trip cleanly.
            int mouseOff = (int)headerSize;
            int lLastX = Marshal.ReadInt32(buf, mouseOff + 12);
            int lLastY = Marshal.ReadInt32(buf, mouseOff + 16);

            if (lLastX == 0 && lLastY == 0)
                return;

            Native.POINT p;
            if (!Native.GetCursorPos(out p))
                return;

            long t;
            Native.QueryPerformanceCounter(out t);
            if (_t0 == 0) _t0 = t;
            double us = (t - _t0) * 1000000.0 / _freq;

            // The cursor clamps at the screen edge, which would read as a
            // sudden gain collapse. Drop anything touching the boundary.
            bool atEdge = p.X <= 0 || p.Y <= 0 ||
                          p.X >= _screenW - 1 || p.Y >= _screenH - 1;

            if (_havePos && !atEdge)
            {
                _out.WriteLine(string.Format(CultureInfo.InvariantCulture,
                    "{0:F0},{1},{2},{3},{4},{5}",
                    us, lLastX, lLastY, p.X - _lastX, p.Y - _lastY, hDevice));
                Samples++;
            }

            _lastX = p.X; _lastY = p.Y; _havePos = true;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }
}

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        int seconds = 30;
        if (args.Length > 0) int.TryParse(args[0], out seconds);
        if (seconds <= 0) seconds = 30;
        string path = args.Length > 1 ? args[1] : "win-accel.csv";

        Native.SetProcessDPIAware();

        // Record the settings the curve is multiplied by. Without these the
        // measurement is not reproducible and cannot be compared to anything.
        int speed = 0;
        IntPtr pSpeed = Marshal.AllocHGlobal(4);
        Native.SystemParametersInfo(Native.SPI_GETMOUSESPEED, 0, pSpeed, 0);
        speed = Marshal.ReadInt32(pSpeed);
        Marshal.FreeHGlobal(pSpeed);

        int[] mouse = new int[3];
        IntPtr pMouse = Marshal.AllocHGlobal(12);
        Native.SystemParametersInfo(Native.SPI_GETMOUSE, 0, pMouse, 0);
        Marshal.Copy(pMouse, mouse, 0, 3);
        Marshal.FreeHGlobal(pMouse);

        using (var w = new StreamWriter(path, false))
        {
            w.WriteLine("# pointer_speed_slider={0} (1..20, 10=default)", speed);
            w.WriteLine("# enhance_pointer_precision={0}  thresholds={1},{2}",
                        mouse[2] != 0 ? "ON" : "OFF", mouse[0], mouse[1]);
            w.WriteLine("# screen={0}x{1}",
                        Native.GetSystemMetrics(0), Native.GetSystemMetrics(1));
            w.WriteLine("time_us,dx_raw,dy_raw,dx_cursor,dy_cursor,hdevice");

            Console.WriteLine("Pointer speed slider : {0} / 20   (10 = default)", speed);
            Console.WriteLine("Enhance ptr precision: {0}", mouse[2] != 0 ? "ON" : "OFF");
            Console.WriteLine();
            Console.WriteLine("Recording for {0} seconds to {1}.", seconds, path);
            Console.WriteLine();
            Console.WriteLine("Use ONLY the built-in touchpad. One finger, keep it");
            Console.WriteLine("moving the whole time, and cover the full range:");
            Console.WriteLine("slow precise drags, ordinary strokes, hard flicks.");
            Console.WriteLine("Stay away from the screen edges.");
            Console.WriteLine();

            using (var rec = new Recorder(w, seconds))
            {
                Application.Run(rec);
                Console.WriteLine("captured {0} samples", rec.Samples);
                if (rec.Samples < 500)
                    Console.WriteLine("That is thin -- re-run and keep moving.");
            }
        }

        Console.WriteLine();
        Console.WriteLine("Done. Copy {0} back to the Linux side.", path);
        return 0;
    }
}
