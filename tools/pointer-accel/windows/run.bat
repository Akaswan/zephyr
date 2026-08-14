@echo off
REM Compile and run WinAccelMeasure. Nothing to install: csc.exe ships with the
REM .NET Framework that is present on every Windows install.
REM
REM Usage:  run.bat [seconds] [output.csv]

setlocal

set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe
if not exist "%CSC%" (
    echo Could not find csc.exe under %WINDIR%\Microsoft.NET.
    echo Look for a v4.0.* folder there and set CSC by hand.
    pause
    exit /b 1
)

set SECS=%1
if "%SECS%"=="" set SECS=30
set OUT=%2
if "%OUT%"=="" set OUT=win-accel.csv

echo Compiling...
REM /target:exe, not winexe -- a console subsystem app can still pump a WinForms
REM message loop, and we want the instructions and sample count visible.
"%CSC%" /nologo /optimize+ /target:exe ^
    /reference:System.Windows.Forms.dll /reference:System.Drawing.dll ^
    /out:WinAccelMeasure.exe WinAccelMeasure.cs
if errorlevel 1 (
    echo Compile failed.
    pause
    exit /b 1
)

WinAccelMeasure.exe %SECS% "%OUT%"

echo.
echo Wrote %OUT%
dir /b "%OUT%"
pause
