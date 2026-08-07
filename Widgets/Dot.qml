import QtQuick
import qs.Config

// The separator between two readouts inside one pill or one glance line: date · time,
// profile · vitals, hostname · uptime.
//
// A primitive rather than a Rectangle at each call site, because the three that drew one
// had already drifted -- two bar pills spelled a 2px box with `radius: 2` (which Qt clamps
// to width/2, so neither was saying what it meant, and at that size the shape was a
// rounded square rather than a circle), while the Hub's header line drew a 3px one at half
// strength. Same punctuation mark, three different marks on screen.
//
// DESIGN.md §2.3 gives anything round `height / 2`, and §10 says every number comes from
// Theme as a meaning; both are written once, here.
//
// Deliberately not a Surface: this carries no role. It is punctuation inside a surface
// that already has one, and giving it a role would put a sixth thing on the plane ladder
// for the sake of a 3px dot.
Rectangle {
    id: root

    // The colour of the text it separates, so the dot follows a pill's own content
    // colour into its `on` and `unavailable` states instead of staying put while the
    // digits either side of it move.
    property color tint: Theme.fg

    // No anchoring of its own: this lands in a Row in the bar and in a RowLayout in the
    // Hub, and a layout-managed item that also carries anchors is a warning per instance.
    // Centring stays at the call site, the same way every other small child in this shell
    // does it.
    width: Theme.dotSize
    height: Theme.dotSize
    radius: height / 2
    antialiasing: true

    color: Theme.alpha(root.tint, Theme.dotAlpha)
}
