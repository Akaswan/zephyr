pragma Singleton

import Quickshell

Singleton {
    // Resolve a window's app_id to a themed icon path. Falls back to the raw
    // app_id, which covers apps whose .desktop file is named after the binary.
    function forApp(appId: string): string {
        if (!appId)
            return "";

        const entry = DesktopEntries.heuristicLookup(appId);
        if (entry?.icon) {
            const path = Quickshell.iconPath(entry.icon, true);
            if (path)
                return path;
        }

        return Quickshell.iconPath(appId.toLowerCase(), true);
    }
}
