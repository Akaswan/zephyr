import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Source, privacy and ranking controls for the launcher. File settings stay in
// this page because they determine what the launcher is allowed to search, not
// how the filesystem as a whole should behave.
Flickable {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: Math.min(contentHeight, Theme.settingsHeight - Theme.padPanel * 4)
    contentWidth: width
    contentHeight: layout.implicitHeight
    clip: true
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.LeftButton

    WheelBoost {
        flick: root
    }

    readonly property var sources: [
        {
            key: "apps",
            label: "Apps",
            sub: "Installed launchable applications",
            icon: "apps"
        },
        {
            key: "calculator",
            label: "Calculator",
            sub: "Evaluate and copy typed expressions",
            icon: "calculate"
        },
        {
            key: "clipboard",
            label: "Clipboard",
            sub: "Search copied text when you type",
            icon: "content_paste"
        },
        {
            key: "files",
            label: "Files",
            sub: "Search selected personal folders",
            icon: "description"
        },
        {
            key: "windows",
            label: "Open windows",
            sub: "Find a window by title or app and focus it",
            icon: "window"
        }
    ]

    readonly property var folders: [
        {
            key: "desktop",
            label: "Desktop",
            icon: "desktop_windows"
        },
        {
            key: "documents",
            label: "Documents",
            icon: "description"
        },
        {
            key: "downloads",
            label: "Downloads",
            icon: "download"
        },
        {
            key: "pictures",
            label: "Pictures",
            icon: "image"
        },
        {
            key: "videos",
            label: "Videos",
            icon: "movie"
        },
        {
            key: "music",
            label: "Music",
            icon: "music_note"
        }
    ]

    readonly property bool filesAvailable: Settings.launcherFilesEnabled

    function sourceEnabled(key: string): bool {
        switch (key) {
        case "apps":
            return Settings.launcherAppsEnabled;
        case "calculator":
            return Settings.launcherCalculatorEnabled;
        case "clipboard":
            return Settings.launcherClipboardEnabled;
        case "files":
            return Settings.launcherFilesEnabled;
        case "windows":
            return Settings.launcherWindowsEnabled;
        }
        return false;
    }

    function setSourceEnabled(key: string, enabled: bool) {
        const settingsKey = {
            apps: "launcherAppsEnabled",
            calculator: "launcherCalculatorEnabled",
            clipboard: "launcherClipboardEnabled",
            files: "launcherFilesEnabled",
            windows: "launcherWindowsEnabled"
        }[key];
        if (settingsKey)
            Settings.set(settingsKey, enabled);
    }

    function appSubtitle(entry): string {
        const id = entry.id ?? "";
        const description = entry.genericName || entry.comment || "";
        return description && description !== entry.name ? description + " · " + id : id;
    }

    // This page uses the same fuzzy score as the live launcher. A hidden app
    // remains in `allApps`, which is essential: Settings has to be able to find
    // an item in order to restore it.
    readonly property var matches: {
        const query = appSearch.text.trim();
        if (!query)
            return [];

        const found = [];
        for (const entry of Launcher.allApps) {
            const score = Math.max(Launcher.score(entry.name ?? "", query),
                                   Launcher.score(entry.genericName ?? "", query) - 60,
                                   Launcher.score(entry.keywords ?? "", query) - 120,
                                   Launcher.score(entry.id ?? "", query) - 100);
            if (score >= 0)
                found.push({
                    entry: entry,
                    score: score
                });
        }
        found.sort((a, b) => b.score - a.score
                                 || (a.entry.name ?? a.entry.id ?? "").localeCompare(b.entry.name ?? b.entry.id ?? ""));
        return found.slice(0, 50);
    }

    readonly property var hiddenApps: {
        const hidden = Launcher.allApps.filter(entry => Launcher.isBlacklisted(entry.id));
        hidden.sort((a, b) => (a.name ?? a.id ?? "").localeCompare(b.name ?? b.id ?? ""));
        return hidden;
    }

    readonly property var displayedApps: appSearch.text.trim() ? root.matches : root.hiddenApps

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        GroupLabel {
            text: "Search sources"
        }

        Repeater {
            model: root.sources

            delegate: ListRow {
                id: source

                required property var modelData
                required property int index

                readonly property bool enabled: root.sourceEnabled(source.modelData.key)

                icon: source.modelData.icon
                label: source.modelData.label
                sub: source.modelData.sub
                on: source.enabled
                filled: false
                last: source.index === root.sources.length - 1

                onClicked: root.setSourceEnabled(source.modelData.key, !source.enabled)

                trailing: [
                    Toggle {
                        checked: source.enabled
                        onToggled: root.setSourceEnabled(source.modelData.key, !source.enabled)
                    }
                ]
            }
        }

        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "File search"
        }

        Note {
            text: root.filesAvailable ? "Search begins after two characters and only reads the folders enabled below." : "Enable Files above to search personal folders from the launcher."
        }

        GroupLabel {
            Layout.topMargin: Theme.gapTight
            text: "Locations"
        }

        Repeater {
            model: root.folders

            delegate: ListRow {
                id: folder

                required property var modelData
                required property int index

                readonly property bool included: Settings.launcherFileFolders[folder.modelData.key] !== false

                icon: folder.modelData.icon
                label: folder.modelData.label
                sub: "Search this folder"
                available: root.filesAvailable
                on: folder.included
                filled: false
                last: folder.index === root.folders.length - 1

                onClicked: Settings.setIn("launcherFileFolders", folder.modelData.key, !folder.included)

                trailing: [
                    Toggle {
                        checked: folder.included
                        available: root.filesAvailable
                        onToggled: Settings.setIn("launcherFileFolders", folder.modelData.key, !folder.included)
                    }
                ]
            }
        }

        ListRow {
            icon: "folder_open"
            label: "Include folders in results"
            sub: "Open a matching folder in the file manager"
            available: root.filesAvailable
            on: Settings.launcherFileIncludeFolders
            filled: false
            onClicked: Settings.set("launcherFileIncludeFolders", !Settings.launcherFileIncludeFolders)

            trailing: [
                Toggle {
                    checked: Settings.launcherFileIncludeFolders
                    available: root.filesAvailable
                    onToggled: Settings.set("launcherFileIncludeFolders", !Settings.launcherFileIncludeFolders)
                }
            ]
        }

        ListRow {
            icon: "visibility"
            label: "Search hidden files"
            sub: "Off by default to keep private and cache paths out of results"
            available: root.filesAvailable
            on: Settings.launcherFileIncludeHidden
            filled: false
            onClicked: Settings.set("launcherFileIncludeHidden", !Settings.launcherFileIncludeHidden)

            trailing: [
                Toggle {
                    checked: Settings.launcherFileIncludeHidden
                    available: root.filesAvailable
                    onToggled: Settings.set("launcherFileIncludeHidden", !Settings.launcherFileIncludeHidden)
                }
            ]
        }

        ListRow {
            icon: "mop"
            label: "Exclude cache directories"
            sub: "Skip .cache and Cache folders"
            available: root.filesAvailable
            on: Settings.launcherFileExcludeCaches
            filled: false
            onClicked: Settings.set("launcherFileExcludeCaches", !Settings.launcherFileExcludeCaches)

            trailing: [
                Toggle {
                    checked: Settings.launcherFileExcludeCaches
                    available: root.filesAvailable
                    onToggled: Settings.set("launcherFileExcludeCaches", !Settings.launcherFileExcludeCaches)
                }
            ]
        }

        Field {
            id: excludedExtensions

            icon: "block"
            available: root.filesAvailable
            placeholder: "Exclude file types: iso, log, tmp"
            text: Settings.launcherFileExcludedExtensions

            onAccepted: Settings.set("launcherFileExcludedExtensions", excludedExtensions.text)
        }

        Note {
            visible: root.filesAvailable
            text: "Enter comma-separated extensions, then press Enter to apply them."
        }

        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Maximum file results"
        }

        Segmented {
            available: root.filesAvailable
            options: [
                {
                    label: "5",
                    value: 5
                },
                {
                    label: "12",
                    value: 12
                },
                {
                    label: "24",
                    value: 24
                },
                {
                    label: "50",
                    value: 50
                }
            ]
            current: Settings.launcherFileResultLimit
            onSelected: value => Settings.set("launcherFileResultLimit", value)
        }

        ListRow {
            icon: "history"
            label: "Prefer recently opened files"
            sub: "Break matching ties with files opened from the launcher"
            available: root.filesAvailable
            on: Settings.launcherFileRecentFirst
            filled: false
            onClicked: Settings.set("launcherFileRecentFirst", !Settings.launcherFileRecentFirst)

            trailing: [
                Toggle {
                    checked: Settings.launcherFileRecentFirst
                    available: root.filesAvailable
                    onToggled: Settings.set("launcherFileRecentFirst", !Settings.launcherFileRecentFirst)
                }
            ]
        }

        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Ranking"
        }

        ListRow {
            icon: "delete_sweep"
            label: "Reset launcher history"
            sub: "Forget app and file usage that influences result order"
            danger: true
            filled: false
            onClicked: Launcher.clearUsageHistory()

            trailing: [
                Chip {
                    icon: "restart_alt"
                    label: "Reset"
                    danger: true
                    onClicked: Launcher.clearUsageHistory()
                }
            ]
        }

        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Hide apps from the launcher"
        }

        Field {
            id: appSearch

            icon: "search"
            placeholder: "Search installed apps"
        }

        Note {
            text: "Turn on an app to hide it from launcher results. Search also finds apps that are already hidden so you can restore them."
        }

        GroupLabel {
            Layout.topMargin: Theme.gapTight
            text: appSearch.text.trim() ? "Matches" : "Hidden apps"
        }

        Repeater {
            model: root.displayedApps

            delegate: ListRow {
                id: app

                required property var modelData
                required property int index

                readonly property var entry: app.modelData.entry ?? app.modelData
                readonly property string desktopId: app.entry.id ?? ""
                readonly property bool hidden: Launcher.isBlacklisted(app.desktopId)

                icon: app.hidden ? "visibility_off" : "apps"
                label: app.entry.name || app.desktopId
                sub: root.appSubtitle(app.entry)
                on: app.hidden
                filled: false
                last: app.index === root.displayedApps.length - 1

                onClicked: Launcher.setBlacklisted(app.desktopId, !app.hidden)

                trailing: [
                    Toggle {
                        checked: app.hidden
                        onToggled: Launcher.setBlacklisted(app.desktopId, !app.hidden)
                    }
                ]
            }
        }

        Note {
            visible: appSearch.text.trim() && root.matches.length === 0
            centered: true
            text: "No installed app matches that search."
        }

        Note {
            visible: !appSearch.text.trim() && root.hiddenApps.length === 0
            centered: true
            text: "Nothing is hidden. Search for an app above to add it."
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
