pragma Singleton

import Quickshell

// Nerd Font codepoints, written as escapes rather than pasted glyphs.
//
// A literal Private Use Area character survives almost nothing: editors,
// clipboards, diffs and file writers drop it silently, and the widget then
// renders empty with no warning at all. Escapes are plain ASCII on disk.
//
// All of these are verified present in JetBrainsMono Nerd Font. Verify any new
// codepoint against the font's cmap before using it -- the font is the only
// authority, and a glyph the font lacks fails silently.
Singleton {
    // audio
    readonly property string volumeHigh: "\uf028"
    readonly property string volumeLow: "\uf027"
    readonly property string volumeMute: "\uf026"

    // battery, most to least full
    readonly property string battery100: "\uf240"
    readonly property string battery75: "\uf241"
    readonly property string battery50: "\uf242"
    readonly property string battery25: "\uf243"
    readonly property string battery0: "\uf244"
    readonly property string bolt: "\uf0e7"

    // misc
    readonly property string arch: "\uf303"
    readonly property string linux: "\uf17c"
}
