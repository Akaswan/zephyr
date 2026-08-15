# Zephyr — feature spec

A standalone Quickshell shell for the ASUS ROG Zephyrus G14 (2024), replacing
DankMaterialShell entirely. No DMS process, no DMS config files, no reading
DMS's generated caches. Whatever DMS gave this machine (theming, launcher,
notifications, lock screen, OSD, idle/suspend policy) has to exist here now,
built to this machine's actual hardware instead of being generic.

This is the feature list, not the visual design — that's a separate pass with
another AI once this doc is settled. Where a design *constraint* falls out of
the hardware or the two-mode requirement, it's noted, because it'll shape
layout decisions the design pass needs to know about.

---

## 1. Hardware this shell is written for

Pulled from the machine itself, not the spec sheet, so this is what's
actually installed:

| | |
|---|---|
| Model | ASUS ROG Zephyrus G14 GA403UV (2024) |
| CPU | AMD Ryzen 9 8945HS (Zen4, 8C/16T) + Radeon 780M iGPU |
| dGPU | NVIDIA RTX 4060 Max-Q (AD107M), `nvidia` driver, Advanced Optimus |
| RAM | 16GB, soldered (no upgrade path) |
| Internal display | `eDP-1`, 2880×1800 OLED, 120Hz, scale 1.75 |
| Battery | `BAT1`, 73Wh design capacity |
| Backlight | `amdgpu_bl2` (panel is driven off the iGPU, not the dGPU) |
| Keyboard/lid lighting | Aura per-zone keyboard RGB + "Slash" lid light strip, via `asusd` D-Bus |
| Power profiles | `asusctl`: Quiet / Balanced / Performance |
| GPU mode | `supergfxctl`: **Hybrid**, permanently — see [[dgpu_power_hybrid_vs_integrated]]. Integrated mode is never used |
| Fingerprint reader | **None** — this SKU has no biometric hardware, lock screen is password/PIN only |
| Wired ethernet | None built in — USB-C dongle only, appears/disappears as a hotplug interface |
| Compositor | niri, run via `niri-session`, layout persisted by `niri-session-manager` |
| Login | `greetd` |
| Audio | PipeWire (pipewire-pulse), routinely swaps default sink to a Bluetooth headset |
| Bar reference | The one already built in the `ari` config's `Modules/G14/`, `Modules/Hub/`, `Services/` — behavior and hardware coverage carry over, visuals don't |

**External monitor**, when docked: an AOC Q27G41ZE, 2560×1440 up to 240Hz,
connected to the **dGPU** output (not the iGPU) — confirmed via
[[dgpu_clock_floor_external_monitor]]. This is why "monitor mode" and dGPU
wake are the same event, not two independent things to detect.

---

## 2. The two modes, and why they're the organizing idea

This is the actual point of the whole rewrite, not just a bullet in the
feature list: everything else in this document should be checked against
"does this make Laptop Mode noisier/hungrier, or does it make Desktop Mode
feel constrained" before it's added.

### Laptop Mode — on battery, no external display
Priorities: fan noise near-zero, battery life, thermals kept low so the
Quiet/Balanced fan curve never has to spin up. The dGPU should be asleep in
D3cold whenever nothing on-screen needs it — see the existing `GpuToggle`
free/restore flow, which this shell keeps.

### Desktop Mode — AC + external monitor connected
Priorities: none of the above. This is just a PC. Full Performance profile
available, dGPU awake and driving the external panel, keyboard/Slash lighting
at whatever the user set, no aggressive idle/suspend timers, no lid-close
suspend (lid will typically be closed in this mode — clamshell).

### What has to detect the transition
A single service (`Services/Mode.qml` or similar) combining:
- `G14.battery.on_ac` (already polled)
- whether an output other than `eDP-1` is currently connected (niri output
  events, or `G14.dgpu.driving_display`)

...into one `Mode.current: "laptop" | "desktop"` property everything else
subscribes to, rather than five different widgets each re-deriving it
slightly differently (the earlier build already shows this instinct: `G14`,
`GpuToggle`, and `SysInfo` each read overlapping state independently).

### What should — and should NOT — happen automatically
Carrying forward the existing design principle in `GpuToggle` ("offers,
never silently does"): mode detection drives *suggestions and defaults*, not
silent hardware changes that surprise the user mid-session.

- **Automatic, no prompt:** default `asusctl` power profile per mode (Quiet
  or Balanced on battery, Balanced or Performance on AC+monitor) — cheap to
  reverse, already exposed as a manual override in the G14 panel.
- **Automatic, no prompt:** idle timeouts, screen-off timing, suspend
  behavior, lid-switch action — these should just follow the mode, since
  getting them wrong costs nothing but a slightly-too-fast dim.
- **Prompt, never silent:** freeing/restoring the dGPU (existing behavior,
  keep it exactly).
- **User-set, mode-remembered, not auto-decided:** keyboard/Slash lighting
  brightness — the shell should remember "off/dim on battery" and "on, full
  effect on AC" as *learned per-mode state* the first time the user sets it
  that way, not a hardcoded rule.

---

## 3. Carried-over architecture (from the `ari` build)

These aren't up for redesign — they're why that build works, and rebuilding
without them would just reintroduce the problems they solved:

- **Singletons in `Services/`, nothing else touches hardware directly.**
  `G14`, a `Mode` service, `Niri`, `SysInfo`, `Colors`/theming, `Caffeine`,
  `NightLight`, `ClipHistory` all follow this.
- **Poll only what's on screen.** `SysInfo` already gates its poller on
  `HubState.open`; the new build should default every sensor poll to this
  pattern, not just the system stats. A shell built for a "be quiet on
  battery" laptop that itself burns wakeups polling hidden panels defeats its
  own purpose.
- **Two cheap helper scripts, not one that does everything.** `g14-sensors`
  (fast, unprivileged, sysfs-only) vs `g14-asusd` (slow, D-Bus/asusctl,
  polled far less often) stays — the split is a battery decision as much as
  a code-organization one.
- **Never wake the dGPU just to read it.** Temperature is reported only when
  the card is already active; this rule extends to any new dGPU-adjacent
  reading.
- **Everything asusd-side stays unprivileged, no polkit prompt, no root.**
  Whatever new hardware controls get added should be checked against this —
  it's a real usability property, not an accident.
- **niri is read via its event-stream socket, never polled.** Any new
  window/workspace-aware feature (a taskbar element, a workspace-scoped
  launcher scope) reads `Services/Niri.qml`, doesn't shell out to `niri msg`.
- **QML gotchas already paid for** — see the "Four QML rules that bite" in
  the old README (positioner anchors, `implicitHeight` circularity, `on`-
  prefixed property names, Nerd Font glyphs as literal characters). Worth
  keeping as an appendix so the next build doesn't rediscover them.

---

## 4. Feature inventory

### 4.1 Bar
Carries over almost as-is, feature-wise: workspaces (niri-driven, one accent
pill sliding between slots), a clock, a status/quick-settings pill, the G14
pill, media pill, tray, peripherals pill. New, since this replaces DMS:

- **Updates indicator** — was explicitly listed as a gap before (needs
  `pacman-contrib`'s `checkupdates`); worth including now since nothing else
  provides it once DMS is gone.
- **Mode indicator** — some small signal for which of the two modes is
  active and why (not just "on battery," but "on battery, dGPU asleep" vs
  "on battery, dGPU awake because you're still docked to power only"), since
  the whole shell now organizes around this distinction.
- **Now-playing in the center slot** — the old bar showed the focused window
  title where the reference showed media; with Mpris now a first-class
  citizen (§4.11) this can actually be built.

### 4.2 App launcher
Did not exist at all before (DMS supplied it). Scope is deliberately closer
to DMS's own "Spotlight" than to a bare app grid — one query box, several
sources, ranked together rather than switched between with a mode tab:
- **Apps** — `.desktop` entries, fuzzy search, usage-frecency ordering.
- **Calculator** — typed expressions evaluate inline, Enter (or a result
  click) copies/pastes the answer.
- **Clipboard search** — reads the same `ClipHistory` singleton the Hub's
  clipboard card already uses; one store, two entry points, not a duplicate
  history.
- Room to grow into more sources later (a file search, a window switcher over
  `Niri.windows`) without changing the interaction model — it's one ranked
  result list, not a tab bar.
- Opens/closes fast — this is the single most latency-sensitive surface in
  the whole shell; whatever else is true of the design, this can't feel
  like it's loading.

### 4.3 Notifications
Also entirely absent standalone right now — nothing on this machine
implements `org.freedesktop.Notifications` outside of DMS. Decided
architecture, rather than leaving it a Hub card:

- **A daemon** — Quickshell's own `Notifications` server registering that
  D-Bus name, no second process.
- **Popup toasts** — same overlay pattern as the existing `GpuToast`: appears
  unprompted, doesn't steal focus, doesn't swallow clicks meant for what's
  under it. Stacks when more than one is live.
- **Its own panel, not a Hub card.** The Hub is already a full two columns
  (DESIGN.md's own reasoning: a single column got tall enough to read as a
  page to scroll — a third card's worth of history list would push it right
  back there). This gets a third panel, `Modules/Notifications/`, opened from
  a bell icon in the bar, sharing the same `hubWidth`/`hubHeight` geometry
  convention the Hub and G14 panel already agree on — per DESIGN.md §8, a
  difference in panel size reads as broken, and that rule doesn't stop
  mattering just because there's now a third panel instead of two.
- **Do-not-disturb** — a fast toggle in the bar's status pill (not buried a
  panel-open away), plus real rules (per-app, per-urgency) in the
  notification panel itself. Tied into Mode: an external monitor connected is
  exactly the "might be presenting/screen-sharing" signal that should at
  least suggest DND, the same "suggest, don't silently act" pattern
  `GpuToggle` already established.
- Urgency levels feed timeout length and whether a notification can
  interrupt DND.

### 4.4 Control Center (the Hub)
Existing cards (`ConnectivityCard`/Wifi/Ethernet/Bluetooth, `AudioCard`,
`ClipboardCard`, `ScreenCard`, `SystemCard`) carry over as scope, redesigned
visually. One addition given what the machine actually has:

- **VPN status** — Tailscale is running on this machine; the connectivity
  card should surface it (connected/exit-node/tailnet name) rather than
  leaving it invisible.

Notification history and DND now live in their own surface — see §4.3 — not
here; a third card was the wrong place for something that already needs a
timeline, filtering, and per-app rules of its own.

### 4.5 G14 hardware hub
Existing cards (`MachineCard`, `ThermalCard`, `FanCard`, `BatteryCard`,
`LightingCard`) carry over as scope — this is the part the user already
likes feature-wise. Additions the two-mode requirement implies:

- **Per-mode profile memory** for power profile and keyboard/Slash lighting
  (§2), surfaced as an explicit "remembered for Laptop Mode / Desktop Mode"
  state on those controls, not hidden automation.
- **Charge limit** — already wired (`asusctl battery limit`), keep as-is;
  worth a "why" affordance (tooltip/note) since 73Wh batteries degrade
  fastest sitting at 100%.
- **dGPU free/restore prompt** — existing `GpuToggle` flow, unchanged.
- **Fan curve editing — decided in, not read-only.** The sensors script
  already reads the 8-point curves per fan (`g14-sensors: fan_curves()`) and
  `asusctl fan-curve --mod-profile` shows what's stored per profile
  (`g14-asusd: curves_for_profile()`); writing them needs root today, which
  this needs a polkit rule to fix, following the same "no prompt for a
  session-authorized write" bar the rest of `asusd` already clears —
  everything else in `G14.qml` writes unprivileged today, and fan curves are
  the one exception worth spending a polkit rule on rather than leaving
  read-only. A per-fan 8-point temp/pwm editor, scoped per power profile
  since asusd stores curves that way already.

### 4.6 On-screen display (OSD)
Absent standalone; DMS's `osd*Enabled` settings show the full scope it used
to cover. For this machine specifically:
- Volume (with the Bluetooth-sink caveat from [[dms_bluetooth_volume_bug]] —
  the OSD should reflect what PipeWire reports, not assume the slider always
  moves the speaker)
- Brightness — via `amdgpu_bl2`, since the panel is iGPU-driven
- Mic mute
- Caps lock
- Power profile change (already has a toast precedent: `GpuToast`)
- Same overlay mechanism as GPU toast and notification popups — one toast
  primitive, several triggers, not three separate implementations.

### 4.7 Lock screen
Absent standalone. No fingerprint hardware, so this is password/PIN only —
no biometric UI to build or maintain. Needs:
- Time/date, and enough glass/blur to match the rest of the shell's language.
- Media controls optional (nice if Mpris is already built for the bar).
- Should trigger *before* suspend in Laptop Mode (lock-before-sleep is a real
  security property, not decoration) and respect whatever lid-close policy
  Desktop Mode sets (a closed lid while docked should not lock+suspend, since
  that's clamshell operation).

### 4.8 Power / session menu
Absent standalone (asusctl/systemd calls exist under the hood already, e.g.
the `niri.service`/`niri-session-manager.service` restart sequence
`GpuToggle` uses). Needs: lock, log out, suspend, reboot, power off, and
probably a "restart shell" action for Zephyr's own development loop, mirroring
what `GpuToggle.restartShell()` already does manually.

### 4.9 Idle & power management
Absent standalone at the shell level (no `swayidle`/`hypridle` running, no
lid-switch config in `logind.conf` currently). This is the piece that most
directly implements §2, and it's a first-class Settings-configurable
service (§4.17), not a hardcoded policy:

- **Monitor sleep.** niri already implements this natively over
  `wlr-output-power-management` — `niri msg action power-off-monitors` /
  `power-on-monitors` — so the idle daemon's job is just to call it after a
  configurable timeout, and Settings exposes that timeout (plus a manual
  "sleep displays now" action) directly. No DPMS tool of our own to write.
- Lock timeout, separate from and shorter than screen-off.
- Suspend timeout in Laptop Mode; effectively disabled while docked.
- Lid-switch behavior: suspend in Laptop Mode, ignore (clamshell) in Desktop
  Mode.
- **Every one of the above is per-mode** (Laptop vs. Desktop get independent
  values, exactly like DMS's `acLockTimeout`/`batteryLockTimeout` split did)
  and lives in Settings → Power, not buried in a config file.

What's still genuinely open is *how idle is detected*, not what happens once
it fires — niri already owns monitor power, lock is our lock screen, suspend
is `systemctl suspend`. The missing piece is a source of "user has been idle
N seconds": either the Wayland `ext-idle-notify-v1` protocol (if Quickshell
binds it natively — worth checking before reaching for a helper), or a
managed `swayidle` subprocess whose generated config just shells out to the
actions above. Whichever it is, it should itself go idle/exit-cheaply — no
busy-polling wakeups on a battery-conscious shell.

### 4.10 Wallpaper
Absent standalone (no `swaybg`/`swww` currently running — niri isn't
painting one either). Needs at minimum a wallpaper-setting mechanism per
output, since the whole theme is meant to derive from it (§4.13). A picker
UI is a nice-to-have, not core.

### 4.11 Media (Mpris)
Not wired into the old bar (it showed the focused window instead). Brave is
the actual Mpris source on this machine day to day. Needs: play/pause/skip,
title/artist, position scrubbing optional, feeding both the bar's center
slot and the lock screen.

### 4.12 System tray
Existing (`Modules/Bar/Tray.qml`) — carries over as scope.

### 4.13 Theming / color engine
This is the one piece of the old build that structurally *depends* on DMS
(`Services/Colors.qml` reads DMS's generated matugen JSON, `Theme.qml` reads
niri's own config for gaps/radius/accent but color comes from that DMS
cache). Going standalone means replacing the source, not the shape — the
Material-role JSON shape (`colors.dark` / `colors.light` + `dank16`) stays,
so `Colors.qml` barely changes; what changes is who writes the file.

**Theme sources — a picker, not a single fixed pipeline:**

1. **Wallpaper-derived (default).** Generated by `~/.local/bin/palette-gen`,
   an existing standalone tool already on this machine — not matugen. It
   downsamples the wallpaper with ImageMagick, k-means clusters the pixels,
   picks primary/secondary/tertiary seeds by population × vividness, derives
   a neutral ramp, and stamps out the same dark+light Material role set DMS's
   matugen run used to, writing the same JSON shape. It already has multiple
   selectable algorithms/variants (`vivid`, `merged`, warm/cool nudges —
   see `--compare`/`--swatch`), which is exactly what a "wallpaper" theme
   option's settings UI should expose as choices, not hide behind one
   hardcoded variant.
   - There's a browser prototype of the *next* version of this algorithm
     (the "Palette Lab" artifact) with four deliberate improvements over the
     current CLI: the neutral ramp comes from the image's ambient tint
     instead of riding on the secondary hue, hue-merging keeps a group's best
     fragment instead of averaging it into mud, a low-saturation/khaki-band
     secondary gets synthesized from the primary instead of rendered as-is,
     and mud-band hues get a saturation taper. Worth porting those four fixes
     into `palette-gen` itself before this becomes the default engine, so the
     shell isn't shipping a known-worse version of an already-fixed
     algorithm.
2. **Manual/static accent** — pick a color, keep it regardless of wallpaper.
   For whenever the generated palette gets it wrong, or the wallpaper is
   about to change on a timer and the desktop shouldn't recolor with it (see
   `desktopClockStyle`/wallpaper-cycling-style settings DMS had — cycling
   wallpaper and cycling theme are separable, not synonymous).
3. **A saved palette** — pin the current generated result so switching
   wallpapers later doesn't recolor everything without asking.

**A theme change is not a shell-only event — this is the actual ask.** DMS's
matugen templates already prove out most of the target list; the same
templates directory this machine has installed
(`/usr/share/quickshell/dms/matugen/templates/`) covers kitty, alacritty,
foot, wezterm, ghostty, GTK3 (light+dark), Qt5/6ct, kcolorscheme, niri,
Hyprland, mangowc, VS Code (`vscode-color-theme-{dark,light,default}.json`),
Neovim (colors + lualine), Emacs, Zed, Discord (vesktop/vencord/equibop),
pywalfox, and Firefox/Zen (via generated `userChrome.css`). Re-running these
templates against `palette-gen`'s output — instead of matugen's own color
math — is most of the "changes everything" requirement for free, since the
template *rendering* step doesn't care which engine computed the input
colors.

**Brave is the one real gap, and it's deliberately deferred.** It is not in
that template list at all — this machine's only existing Brave customization
is DMS writing the GTK `font-name` key
([[brave_ui_font_size_gsettings]]), which is unrelated to color.
Brave/Chromium supports installable custom themes (a `theme` block in an
extension `manifest.json` — `colors.frame`, `colors.toolbar`,
`colors.tab_text`, etc.), so making Brave repaint means *generating and
loading* one of those from the current palette, not writing a config file an
existing template can drop into. **Decision: ship wallpaper theming
everywhere else first** (shell, GTK, kitty, nvim, VS Code, terminals, niri
accent) and build the Brave generator as a fast-follow — it's the one target
that needs new infrastructure instead of reusing an existing template, so it
shouldn't gate the rest of "changes everything" from landing.

- `light/dark` still tracks `gsettings … color-scheme`, unrelated to DMS.
- Geometry (gap/radius/border derived from niri's own config) stays exactly
  as designed — that part never depended on DMS.

### 4.14 Clipboard
Existing (`ClipHistory`, `wl-paste --watch`) — carries over unchanged, no DMS
dependency to remove.

### 4.15 Night light
Existing (`wlsunset`-based) — carries over unchanged.

### 4.16 Screenshot
niri has a native screenshot UI already configured (`screenshot-path`,
`screenshot-ui-open` animation) — no need for Zephyr to own capture itself.
Possible small addition: a toast/notification on capture completing ("Saved
to Pictures/Screenshots") using the same toast primitive as everything else,
and/or a "recent screenshots" strip somewhere in the Hub. Not core.

### 4.17 Settings
Absent as a concept — the old build's only "settings" were scattered
per-card controls. **Decided: its own standalone surface, not a Hub page** —
the scope below is too wide for the Hub's two columns, and it's not a glance
surface the way the Hub is; it's a destination you open, change something in,
and close.

Scope is much larger than "shell preferences" — this is effectively **a GUI
over the parts of the niri config that matter day to day**, since niri has
no settings app of its own and hand-editing `config.kdl` is the only
alternative today:

- **Displays** — per-output placement (arrange monitors spatially, the way
  every desktop's display settings page does), resolution/mode, refresh
  rate, scale, transform, enabled/disabled, and which output is primary.
  Maps onto niri's `output` blocks. This is also where "Desktop Mode"'s
  monitor arrangement gets set up once and remembered, rather than
  renegotiated every time the dock is plugged in.
- **Layout/geometry** — window gaps, border width, focus-ring width/color,
  corner radius. Maps onto niri's `layout` block — the same values
  `NiriConfig.qml`/`Theme.qml` already read live to derive the shell's own
  radius and spacing, so writing them from Settings closes a loop that's
  currently read-only: change it here, the whole shell (and niri itself)
  restyles together, not just niri.
- **Input** — mouse speed/accel profile, trackpad speed/accel, natural
  scrolling, tap-to-click, scroll method, click method. Maps onto niri's
  `input { mouse {} touchpad {} }` blocks.
- **Power & idle** (§4.9) — screen-off, lock, and suspend timeouts, lid-close
  behavior, all split per Mode (Laptop/Desktop), plus the "sleep displays
  now" action.
- **Notifications** (§4.3) — DND rules, per-app/per-urgency behavior,
  history retention.
- **Hardware defaults per mode** (§4.5) — the learned power-profile and
  keyboard/Slash-lighting state per Mode, editable directly rather than only
  ever "learned" implicitly.
- **Theming** (§4.13) — source (wallpaper/manual/pinned), algorithm variant,
  which targets get restyled.
- **Bar** — module visibility and ordering.
- **Keybinds** — editable. This was originally scoped as a read-only
  cheat-sheet view (which DMS also had — `keybindsFloatingWindow`), on the
  grounds that an editor would mean either re-emitting arbitrary hand-written
  KDL or moving every bind into a generated file. Both of those are still
  true and still unacceptable; the conclusion drawn from them was too narrow.
  A bind is **one line**, so it is addressable as (file, line index) and
  editable as one line — every comment, blank line and hand-tuned bit of
  spacing in the file survives because nothing else in it is ever rewritten.
  So the page edits `config.kdl` and whatever binds file it includes, in
  place, and neither file becomes Zephyr's. Two rules make that safe: a bind
  the parser does not recognise is never listed and therefore never touched,
  and nothing is written until `niri validate` has accepted the candidate
  line on its own in a throwaway config, so a bad edit never reaches the real
  file at all. `Services/Binds.qml` owns this; it is the one exception to the
  "one generated file" rule below, and it earns it by never rewriting a line
  it did not put there.

**How writing niri config actually works, without fighting the user's
hand-edited file:** `NiriConfig.qml` today only *reads* KDL, with a parser
explicitly scoped to "named blocks and `key <value>` pairs, counts braces"
per the old README — safely parsing arbitrary hand-written KDL, mutating
just the relevant node, and rewriting the file byte-for-byte (comments,
formatting, and all) is a much harder problem than this shell needs to take
on. The codebase already has the actual answer sitting in it twice:
`ari-gpu.kdl` (GpuToggle owns and rewrites this file completely, niri
includes it) and DMS's own `dms/*.kdl` files (later in include order, so
they override `config.kdl`). Settings should follow the identical pattern —
a single generated file, e.g. `zephyr.kdl`, that niri includes last, that
Settings freely regenerates in full on every change, and that the user's own
`config.kdl` never has to be touched or understood beyond "include this
file." Anything Settings doesn't manage stays exactly as the user wrote it.

---

## 5. Explicitly out of scope

- **AniMe Matrix** — this SKU doesn't have one; the Slash light bar is the
  only lid lighting hardware present.
- **Fingerprint / biometric login** — no reader on this machine.
- **Built-in ethernet UI assumptions** — the ethernet card should treat the
  interface as it actually behaves: absent until a USB-C dongle is plugged
  in, not a fixed always-there NIC.
- **Dock** (persistent app-icon dock) — DMS has one; nothing here has asked
  for it, and it doesn't obviously serve either mode. Leave it out unless
  requested.
- **Anything that requires Integrated GPU mode** — per
  [[dgpu_power_hybrid_vs_integrated]], this machine stays in Hybrid
  permanently; no feature should assume or offer switching to Integrated.

---

## 6. Decisions made

Resolved since the first draft — kept here so the design pass knows these
aren't still up for debate:

- **Settings is its own standalone surface**, not a Hub page — see §4.17 for
  the full scope (it's grown into a real niri-config GUI: displays, gaps,
  border radius, mouse/trackpad speed, per-mode power/idle timeouts,
  notification rules, theming source, bar modules).
- **Idle daemon owns monitor sleep**, exposed through Settings, built on
  niri's existing `power-off-monitors`/`power-on-monitors` actions rather
  than a DPMS tool of our own — see §4.9.
- **Notifications get their own panel**, not a Hub card — toasts plus a
  history/rules surface at the shared `hubWidth`/`hubHeight` geometry, DND
  as a fast bar toggle — see §4.3.
- **Fan curves are editable**, not read-only — needs the one polkit rule
  `G14.qml` doesn't currently need anywhere else — see §4.5.
- **Launcher is Spotlight-shaped** — one ranked result list over apps,
  calculator, and clipboard history, not a bare app grid — see §4.2.
- **Brave's theme generator is deferred** — ship wallpaper theming
  everywhere the existing matugen templates already reach first, build the
  Chromium custom-theme generator as a fast-follow — see §4.13.

Still genuinely open:

1. **Idle *detection* mechanism**: native Wayland `ext-idle-notify-v1` if
   Quickshell binds it, vs. a managed `swayidle` subprocess — doesn't affect
   what Settings exposes (§4.9 already answers that), only how the daemon is
   implemented.
2. **`palette-gen` vs. the Palette Lab prototype**: port the four algorithm
   fixes from the artifact into the CLI before wiring it up as the shell's
   theme source, or wire up the current CLI now and port the fixes later?
