# NEEDS_CHANGING items 26–37 — what changed and why

One entry per task-queue item, in the order they appear in `NEEDS_CHANGING.md`. Each
one names the root cause, the files touched, and anything left undone. Written to be
handed to another assistant for troubleshooting, so it says what the fix *depends on*,
not just what it did.

Items 31 and 34 are the same complaint (ugly app dialogs) and share one entry.

Files outside this repo were also changed. They are listed in **Outside this repo** at
the bottom — start there if something desktop-wide looks different.

---

## 26 — The Theme page is disorganized

**File:** `Modules/Settings/ThemePage.qml`

The page was a flat column of eight labelled blocks all at one level, with no grouping:

- the read-only "In use" swatch row sat *between* two groups of controls, so it read as
  another thing to set rather than as the result;
- the fifteen "Repaint beyond the shell" targets were one undifferentiated `Flow`
  mixing terminals, editors, a browser and a chat client;
- Regenerate was at the far bottom, away from everything that needs it;
- light/dark — the largest single colour decision on the machine — was not on the
  colour page at all (only in the Hub's Screen card);
- the wallpaper picker contributed its own `Wallpaper` header while nothing else in the
  section had one.

Now four sections, each answering one question, in dependency order:

1. **Wallpaper** — which image (the picker supplies its own header)
2. **Colour** — palette source → algorithm → **accent** (new, item 27) → *In use*
3. **Appearance** — a Dark/Light `Segmented`, new on this page
4. **Beyond the shell** — targets grouped into Desktop / Terminals / Editors /
   Applications, then the status line and Regenerate as a footer

The target grouping is data-driven from `root.targetGroups`, intersected with
`Theming.availableTargets` (which the helper owns). A target id the helper knows about
and this list does not falls into an **Other** group rather than disappearing — adding a
target to `bin/zephyr-theme` must not require a QML change to make it reachable.

The Appearance segmented writes `Appearance.setDark()`, which is the same gsettings key
the Hub's Screen card writes. Two controls, one piece of state — not a copy.

---

## 27 — Offer several primary colours, and remember the choice per wallpaper

**Files:** `bin/zephyr-theme`, `Services/Theming.qml`, `Services/Settings.qml`,
`Modules/Settings/ThemePage.qml`

### The key insight

`palette-gen`'s `build_palette()` reads only the **hue** of each seed — every hue-tinted
role is rendered at a role-fixed saturation and lightness (see the `T(h, s, l)` calls in
that function). So "which colour is the accent" is fully described by a single number,
and the whole override is `--primary-hue`.

### Helper side (`bin/zephyr-theme`)

New command and flag:

```
zephyr-theme candidates --image IMG [--algo A] [--mode dark|light]
zephyr-theme palette|apply ... --primary-hue H
```

`cluster_candidates()` reproduces `extract_seeds()`' eligibility gate, and
`companion_seeds()` reproduces its secondary/tertiary rules — the same logic entered at
two different points ("which seeds were in the running", and "given this primary, what
are the other two"). They are in `zephyr-theme` rather than in `palette-gen` so that
file stays untouched.

Verified: with no `--primary-hue`, the code path is unchanged (`pg.build_result`), and
the top-scoring candidate's advertised primary `#e69b7e` is byte-identical to what the
shell already had — so the reimplemented selection provably matches palette-gen's own.

`nearest_candidate()` resolves a saved hue to the closest surviving cluster rather than
requiring an exact match. k-means here is deterministic (farthest-point seeding, no
randomness), so exact is the normal case; nearest is what makes a saved choice degrade
gracefully if the clustering ever changes.

Offered candidates are **deduplicated by hue** at `palette-gen`'s own
`MERGE_HUE_THRESH` (18°). Raw k-means with k=8 returns three shades of the same orange
and four of the same blue; on the current wallpaper that is 8 candidates collapsing to
3 genuinely different ones. The *full* list is still used for `companion_seeds()`,
because dropping a cluster from selection would change the secondary and tertiary that
come with a choice.

### Shell side

- `Settings.themePrimaryHue` — a hue in degrees, or `-1` for "let the algorithm pick"
  (the default, and still the default).
- `Settings.themeWallpaperChoices` — `wallpaper path -> { algo, primaryHue }`.
- `Theming.candidates` / `requestCandidates()` — same lifecycle as the existing
  algorithm previews, but keyed on the algorithm too, because the algorithm decides how
  the image is clustered and therefore which candidates exist.
- `Theming.recallChoice(path)` runs from `onWallpaperChanged` **before** `regenerate()`,
  so restoring a remembered choice is one palette run, not two.
- `Theming.rememberChoice()` is called by both `setAlgorithm` and `setPrimaryHue`.

Two deliberate asymmetries in recall:

- The **algorithm** is a standing preference and survives a wallpaper change.
- The **accent hue** does not. Carrying a hue onto an image with no colour anywhere near
  it is how you get the last wallpaper's accent on this one.
- Changing the algorithm **clears** the chosen hue rather than re-matching it: the new
  algorithm's own pick is a better default than the nearest cluster to a choice that was
  made about a different set of clusters.

UI is the "Accent" row on the Theme page: one swatch per candidate showing the *rendered
primary* (the colour the shell will be, not the raw pixel it came from), the first being
the algorithm's own pick, plus an "Auto" chip once a manual choice is in effect.

---

## 28 — Every Brave stream is called "Brave"

**Files:** `Services/Audio.qml`, `Modules/Hub/AudioRouting.qml`

`Audio.appLabel()` returned `application.name` first, and Chromium-family browsers set
the same `application.name` on every tab's stream — plus a constant, generic stream
name. So PipeWire alone cannot name the tab.

`Audio.streamDetail(node)` now resolves the distinguishing half in order:

1. `media.title`, then `media.name` — but only when it is not the application's own name
   and not one of the placeholder names in `Audio.genericStreamNames`
   (`playback`, `audio stream`, `capture`, …).
2. **MPRIS.** A browser registers one MPRIS player per media-playing tab and its
   metadata carries the real title. This is the source that works for Brave.

The MPRIS pairing is a heuristic and is treated as one: players are matched to an app by
identity/desktopEntry/dbusName, and a title is only used when the player count and the
stream count for that app agree (or when there is exactly one of each). A mismatch
returns `""` — no detail — rather than a confidently wrong title on the wrong slider.

`AudioRouting.qml` renders `app · detail` on one line, the app capped at 45% width so
the tab title is what survives when the row is tight, and the row collapses to just the
app name when `streamDetail` has nothing to say.

`Audio.appLabel()` is kept as a thin alias for callers that only ever wanted the app.

**If this still shows bare "Brave":** check `pw-dump` for the stream's `media.name` /
`media.title`, and check `busctl --user list | grep mpris` while audio is playing. If
Brave registers no MPRIS player for that tab, there is genuinely nothing to name it
with.

---

## 29 — A new stream in the same app inherits the old volume

**File (outside the repo):** `~/.config/wireplumber/wireplumber.conf.d/50-zephyr-stream-volume.conf`

Not a shell bug. WirePlumber's `node/state-stream.lua` remembers a stream's volume
against a key built from the first of `application.id`, `application.name`,
`media.name`, `node.name` the stream has (`formKey`, in
`/usr/share/wireplumber/scripts/node/state-stream.lua`). A browser sets the same
`application.id` on every tab, so all of them share one saved volume and each new one is
restored to whatever the last was left at.

```
wireplumber.settings = {
  node.stream.restore-props = false
  node.stream.restore-target = true
}
```

- `restore-props = false` — stop remembering stream volumes. Every new stream starts at
  `node.stream.default-playback-volume` (1.0) and the Hub's mixer is a live mixer.
- `restore-target = true` — deliberately left on. Remembering which *output* an app goes
  to has no cross-talk problem.

**Trade-off:** a single-stream app (a music player) no longer remembers its own level
either. If one particular app should, that is per-stream and not all-or-nothing: add a
`stream.rules` entry setting `state.restore-props = true` for it — the script checks that
per stream and it wins over the global setting.

Applied with `systemctl --user restart wireplumber`; confirmed with
`wpctl settings node.stream.restore-props` → `Value: false`.

---

## 30 — Thunar as the main file explorer, themed with everything else

**Files:** `Services/Settings.qml`, `Services/Launcher.qml`,
`Modules/Launcher/ResultRow.qml`, `~/.config/niri/zephyr-binds.kdl`,
`Assets/templates/gtk-apps.css`, `bin/zephyr-theme`, `~/.config/mimeapps.list`

Four parts:

1. **The desktop default.** `xdg-mime query default inode/directory` was
   `kitty-open.desktop` — every folder opened a terminal. Set to `thunar.desktop` for
   `inode/directory`, `x-directory/normal` and `application/x-gnome-saved-search`.
2. **The shell's own opinion.** `Settings.fileManager` (default `"thunar"`) is read by
   the launcher and by the `files` IPC call, so the keybind and the launcher cannot
   disagree. Launcher file results now carry `kind: "folder"` separately from
   `kind: "file"`; folders go to `Settings.fileManager` directly and files still go
   through `xdg-open`. `ResultRow` shows "browse" rather than "open" for a folder.
3. **A keybind.** `Mod+E` → `qs -c zephyr ipc call shell files`.
4. **Theming.** The GTK supplement (renamed `gtk-thunar.css` → `gtk-apps.css`, since it
   now covers more than Thunar) is appended after the base GTK template and gives
   Thunar's sidebar, file views and chrome an explicit wallpaper-derived palette — those
   nodes do not follow the standard named GTK roles under a third-party GTK3 theme.

**Live restyling:** GTK apps only re-read the user stylesheet when GtkSettings decides
something changed. The `gtk` target now has a `reload_touch` list and bumps the mtime of
`~/.config/gtk-{3,4}.0/settings.ini` after writing (contents untouched), so an
already-open Thunar picks up a theme change.

The templates also gained `{{radius}}`, substituted from niri's own
`geometry-corner-radius` (`Settings.cornerRadius`, passed as `--radius`), so GTK chrome
matches the corner radius of every window on screen.

---

## 31 / 34 — Ugly popups from VS Code and Brave

**Files:** `Assets/templates/gtk-apps.css`, `bin/zephyr-theme`,
`~/.config/Code/User/settings.json`

**Read this first:** these are the applications' own windows. A shell cannot redraw
another application's dialog — there is no protocol for it, and "replace them with ones
in the style of this shell" is not achievable literally. What *is* achievable is making
each app draw its own dialogs with this palette, and that is what was done.

1. **VS Code.** Its default `window.dialogStyle` on Linux is `native` — Electron draws a
   raw GTK message box with none of the editor's styling. That is the grey box from
   "save and commit". Set `"window.dialogStyle": "custom"` and
   `"window.titleBarStyle": "custom"` in `~/.config/Code/User/settings.json`, so VS Code
   renders those dialogs itself in the active colour theme.
2. **The VS Code theme was inert.** The `vscode` target was writing
   `~/.vscode/extensions/dank-theme/themes/dank-color-theme.json` into a directory with
   **no `package.json`** — VS Code only offers a theme some extension's manifest
   contributes, so the generated palette existed on disk and could not be selected. A
   `sidecar` manifest is now written once (never overwritten) contributing a theme named
   **"Zephyr"**.

   *Action for you:* the theme is now selectable but nothing switched to it —
   `workbench.colorTheme` is still your `"Slate Alpenglow"`. Pick "Zephyr" from the
   theme list if you want VS Code to follow the wallpaper.
3. **GTK dialogs everywhere.** `gtk-apps.css` gained rules for `dialog`,
   `messagedialog`, `.dialog-action-box`, `popover`, `menu`, `tooltip`, `progressbar`
   and check/radio marks — with `{{radius}}` corners, the palette's surfaces, accent on
   `.suggested-action` and the error colour on `.destructive-action`. This covers the
   portal file chooser, print dialogs, GTK message boxes and Chromium's native dialogs,
   which is most of what "popups from Brave" means.

---

## 32 — Notifications queue below an imaginary panel on the other monitor

**Files:** `Modules/Toast/ToastLayer.qml`, `Widgets/DropPanel.qml`, `Services/Panels.qml`

`ToastLayer` pushed the stack down by `Theme.panelHeight` whenever `Panels.anyOpen` was
true. Three things wrong with that, and only the third was ever checked:

- it did not care **which screen** the panel was on;
- it did not care **which edge** it was anchored to (the media panel is left-aligned and
  narrower);
- it used the maximum possible panel height, while the panels that size to their content
  (Hub, Calendar, Media) are usually much shorter — hence "an imaginary window".

`DropPanel` now publishes `Panels.openPanelHeight` / `openPanelWidth` / `openPanelAlign`
via `Binding { when: win.shouldShow }` — a `Binding` restores the previous value when it
deactivates, so closing puts the height back to zero with no second handler, and only one
of the five panels drives them at a time.

`ToastLayer.panelInTheWay` then does real overlap arithmetic: same screen, non-zero
height, and the panel's horizontal span intersecting the toast column's. The vertical
offset uses the reported height instead of the constant.

`Theme.barGap * 2 + Theme.barItemHeight` stays as the base, and that is not arbitrary:
`ToastLayer` sets `exclusionMode: Ignore` so its coordinates start at the output's top
edge, while `DropPanel` starts below the bar's exclusive zone — the extra term converts
between the two.

**Also fixed here:** the long-standing
`ToastLayer.qml: ReferenceError: NotificationUrgency is not defined` (documented as a
known warning in `CLAUDE.md`). The file was missing
`import Quickshell.Services.Notifications`, so *every* notification threw and every
critical one rendered as ordinary. Verified gone with `notify-send -u critical`.

---

## 33 — The Hub pill's internet icon doesn't reflect the internet state

**New file:** `Services/Net.qml`
**Files:** `Modules/Bar/StatusPill.qml`, `Modules/Hub/ConnectivityCard.qml`,
`Modules/Hub/WifiSection.qml`

The pill chose its **glyph** purely from `device.connected` — an association with an
access point — and only used `Networking.connectivity` to pick a *colour*. So a captive
portal, a limited route or a lease with no gateway all drew a confident, ordinary Wi-Fi
icon. The icon literally never changed with the internet state.

Three files each derived this themselves and disagreed. `Services/Net.qml` is now the
single answer, holding the two genuinely separate facts:

- `link` — which transport is associated (`"ethernet" | "wifi" | "none"`)
- `connectivity` — whether traffic over it reaches anything

and deriving `state` (`"online" | "limited" | "offline" | "unknown"`), `icon`, `status`,
plus the Wi-Fi accessors.

`NetworkConnectivity.Unknown` is treated as "no opinion" and the link state is trusted,
not as an outage — reporting offline on a working connection is the worse failure.
Nothing here turns NetworkManager's connectivity check on; that is a system-wide NM
setting and not the shell's to flip.

Glyphs: a **portal** overrides the transport (`captive_portal`) because it names an
action; everything else keeps its transport's identity — `signal_wifi_bad` for a faulted
Wi-Fi link, and `lan` for a faulted ethernet one since the font has no crossed-out `lan`.
Every name was checked against `Assets/fonts/MaterialSymbolsRounded.ttf` by dumping its
`post` table, per the CLAUDE.md warning that a missing ligature renders as literal text
with no warning.

The pill's colour follows CLAUDE.md's bar rule: a working link stays in the pill's own
`contentColor`, only a fault earns a hue.

Backend state was verified live with a throwaway Quickshell config: the
`Quickshell.Networking` backend takes about a second to populate after start, then
reports `connectivity=4 (Full)`, `devices=1`, `connected=true` correctly.

---

## 35 — The Wi-Fi picker: can't type the password, and Connect opened a DMS window

**Files:** `Modules/Hub/WifiSection.qml`, `Widgets/DropPanel.qml`

Three independent faults, all of which had to be fixed:

1. **The list would not hold still.** `networks` is a JS array and a `Repeater` rebuilds
   *every* delegate when the array instance changes. Signal-strength updates arrive
   constantly — continuously while scanning — so the password field was destroyed
   mid-word along with whatever had been typed. The list is now **frozen**
   (`root.frozen` / `displayed`) while a password row is open, and opening one also
   stops the scan.
2. **The surface never took the keyboard.** `DropPanel` asked for
   `WlrKeyboardFocus.OnDemand` while a field wanted typing, and niri gives an on-demand
   layer surface the keyboard when it **maps** — flipping an already-mapped surface to
   OnDemand leaves the keyboard where it was. It now asks for **Exclusive**, which is
   unconditional; the click that opened the field has already happened, so the usual
   cost of Exclusive on the way in is not paid. `pwField.input.forceActiveFocus()` is
   also called on show.
3. **The DMS window.** NetworkManager asks a *secret agent* for credentials when a
   connection has none, and DMS was running one. That is gone with item 36 — and with
   nothing else running one, a failure would have been silent, so the section now
   handles `connectionFailed` itself: `root.failures` records a reason per SSID, the row
   shows "Wrong password" / "Authentication timed out" / "Network went away" in its
   subtitle, and a `NoSecrets` failure reopens the password field.

---

## 36 — Remove all DMS integration

**Files:** `~/.config/niri/zephyr-binds.kdl` (new), `~/.config/niri/config.kdl`,
`~/.config/systemd/user/niri.service.d/dms.conf`, `Services/Player.qml` (new),
`Modules/Session/ShellIpc.qml`, `Services/Panels.qml`, `Modules/Hub/ClipboardCard.qml`,
`Modules/Settings/KeybindsPage.qml`

### What was still DMS

- `dms.service`, started because `~/.config/systemd/user/niri.service.d/dms.conf` had
  `Wants=dms.service` (the unit itself was already `disabled`). It ran a second
  Quickshell instance, `qs -p /usr/share/quickshell/dms`, which provided the volume and
  brightness OSDs, the NetworkManager secret agent behind item 35, and a wallpaper layer.
- `include "dms/binds.kdl"` in `config.kdl`.

### The binds migration

`dms/binds.kdl` was **not** only DMS keys. Most of it is plain niri actions —
`Mod+1..9`, every focus/move bind, the screenshots, `Mod+T`, `Mod+Q`. Dropping the
include without carrying those over would have removed them from the session.

`~/.config/niri/zephyr-binds.kdl` is a full migration: every niri action copied
verbatim, every `spawn "dms" "ipc" ...` repointed at
`qs -c zephyr ipc call shell ...`. `config.kdl` now includes it instead. The `dms/`
directory is untouched on disk, so swapping the two include lines back is a complete
revert. Validated with `niri validate` and applied with `niri msg action
load-config-file`.

This file is **not generated** — nothing rewrites it and it is yours to edit. Keybinds
are the one part of the niri config a shell has no business owning.

**Four DMS features have no Zephyr equivalent, so their keys are gone** (listed in a
comment at the bottom of that file too):

| key | was |
| --- | --- |
| `Mod+M`, `Ctrl+Alt+Delete` | process list / task manager |
| `Ctrl+Shift+R` | rename workspace |
| `Mod+Shift+N` | notepad |
| `Mod+Shift+W` | create window rule |

**New or moved keys:**

| key | does |
| --- | --- |
| `Mod+A` | toggle the Hub (new) |
| `Mod+G` | toggle the G14 panel (new) |
| `Mod+E` | file manager (new, item 30) |
| `Mod+V` | Hub, opened on clipboard history |
| `Mod+Y` | Settings → Theme (the wallpaper picker lives at its top) |

### New shell surface for the keys

- **`Services/Player.qml`** — media keys used to be `dms ipc call mpris …` and Zephyr
  had no answer of its own. It resolves "which player did you mean": the one that is
  playing, else the one that was last playing (held as a dbus name, since Mpris hands
  out fresh wrappers), else the first controllable one. Deliberately independent of
  `NowPlayingCard`, which lets the *reader* choose a player and must keep that choice.
- **`ShellIpc`** gained `player`, `playerVolume`, `clipboard` and `files`.
- **`Panels.hubIntent` / `showFor()`** — why the Hub was opened. `ClipboardCard` reads it
  at construction to start expanded; the panel's content is destroyed on close, so
  nothing has to reset it.

### Two bugs this exposed and fixed

- Every `ShellIpc` panel call passed `Quickshell.screens[0]`, whose identity never
  matches `Panels.screen` after a pill has re-anchored a panel — so a keybind could open
  a panel but never close it, and always on the first output. All of them now use
  `Panels.focusedScreen()`. This mattered little when pills were the main entry point;
  it matters a lot now that keys are.
- `settings` was open-only, so `Mod+Comma` could not put Settings away. It is now a
  toggle (naming a *different* page while open switches page instead of closing).
  Verified live by instrumenting the call: `open=false` → opens, `open=true` → closes.

### The Keybinds settings page

It read only `config.kdl`, so with the binds in an include it listed four keys and called
that the keymap. It now also reads whichever included file matches `binds.kdl` — resolved
through `NiriConfig.includes`, so it follows the include rather than hardcoding a name.
Its bind regex also allowed only `repeat=` between the key and the block, which silently
skipped every bind carrying a `hotkey-overlay-title=` — that is most of the interesting
ones. It now accepts any `name=value` attributes.

### The OSDs

Nothing to build: `Services/Osd.qml` and `Modules/Osd/OsdWindow.qml` already exist and
fire reactively from `Audio` and `Brightness` state changes. With DMS gone and the keys
routed through `shell volume` / `shell brightness`, Zephyr's own OSD is the one that
shows. Brightness only started working at all with item 37.

### Verified

`org.freedesktop.Notifications` was already owned by Zephyr (both units claim it and
Zephyr won the race), and still is after stopping DMS. `notify-send` works. No `dms`
processes remain; `dms.service` is stopped and its failed state reset.

---

## 37 — Can't change brightness from the Hub

**Files:** `Services/Brightness.qml`, `Modules/Hub/ScreenCard.qml`

`Brightness.device` was the hardcoded string `"amdgpu_bl2"`. The kernel on this machine
calls the panel's backlight **`amdgpu_bl1`**. Every read hit a non-existent path, `ready`
never went true, and the Hub's brightness groove sat permanently unavailable
(`available: Brightness.ready`) with nothing saying why.

The device is now **discovered**. One listing of `/sys/class/backlight/*` with each
entry's real path, ranked in QML:

| score | rule |
| --- | --- |
| 3 | path matches `/drm/cardN/cardN-eDP…` — the kernel tied it to a physical panel |
| 2 | anywhere under `/drm/` |
| 1 | anything else |
| 0 | `nvidia_*` |

`nvidia_0` is also a backlight class device here and drives nothing — writing to it
changes no pixels, which is worse than having no slider. A backlight node's index is
enumeration order, not identity, and moves with a kernel or firmware update; this is the
same class of hazard as `GpuToggle.renderNode`.

The read is started via `Qt.callLater` after setting `device`, because `read.command` is
bound to `device` and starting the process in the same statement would race the binding.

`ScreenCard` gained a "No usable backlight found" row for the case where discovery finds
nothing, matching the existing wlsunset row — an unavailable control should say why.

**Verified live:** `qs ipc call shell brightness down` → `/sys/class/backlight/amdgpu_bl1/brightness`
399000 → 379050, and back up again.

---

## Outside this repo

Everything changed outside `~/.config/quickshell/zephyr`:

| path | change | revert |
| --- | --- | --- |
| `~/.config/niri/zephyr-binds.kdl` | **new** — migrated keybinds | delete + restore the include |
| `~/.config/niri/config.kdl` | includes `zephyr-binds.kdl` instead of `dms/binds.kdl` | swap the two lines back |
| `~/.config/systemd/user/niri.service.d/dms.conf` | `Wants=dms.service` commented out | uncomment, `daemon-reload` |
| `~/.config/wireplumber/wireplumber.conf.d/50-zephyr-stream-volume.conf` | **new** — stop restoring stream volumes | delete, restart wireplumber |
| `~/.config/mimeapps.list` | Thunar for `inode/directory` et al. | `xdg-mime default <other>.desktop inode/directory` |
| `~/.config/Code/User/settings.json` | `window.dialogStyle` / `window.titleBarStyle` = `custom` | remove the two keys |
| `~/.vscode/extensions/dank-theme/package.json` | **new** — manifest contributing the "Zephyr" theme | delete |
| `~/.config/gtk-{3,4}.0/gtk.css` | regenerated (it is a generated file) | regenerate |

`~/.config/niri/dms/` is untouched and complete.

---

## Left undone / needs your call

- **VS Code is not using the generated theme.** The "Zephyr" theme is now selectable but
  `workbench.colorTheme` is still `"Slate Alpenglow"` — deliberately not changed, since
  you chose it. Switch it if you want VS Code to follow the wallpaper.
- **Two-monitor toast placement was not tested live** (only `eDP-1` was connected).
  The logic change is a screen-identity comparison plus overlap arithmetic; worth a look
  the next time `DP-1` is plugged in.
- **The Brave stream-naming path was not tested against a running Brave** (it was not
  open). The PipeWire branch is straightforward; the MPRIS pairing branch is the one to
  watch — see the troubleshooting note under item 28.
- **Clipboard history is a Hub card, not a window.** `Mod+V` opens the Hub with that card
  expanded, which is less than DMS's dedicated clipboard window. If you want a real
  clipboard surface, it is a new panel rather than a keybind change.
- **`niri` is now a declared no-op theme target.** It never had a template (NiriWrite
  emits the colours into `zephyr.kdl`), so every theme change printed
  `zephyr-theme: unknown target 'niri'` to stderr and the shell raised it as a warning
  toast. Declared explicitly with no template so it is silently skipped.
