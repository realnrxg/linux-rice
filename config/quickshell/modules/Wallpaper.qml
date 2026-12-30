import QtQuick
import QtCore as Core
import Quickshell
import Quickshell.Io

ImagePicker {
    id: root
    readonly property bool busy: wallpaperApply.running

    readonly property url picturesFolder: Core.StandardPaths.writableLocation(Core.StandardPaths.PicturesLocation)
    readonly property string wallpaperLink: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
        + "/hypr/current_wallpaper"
    folderChooserOpen: folderDialog.running
    property string storedFolder: ""
    property string storedLiveFolder: ""
    property string activeWallpaper: ""
    property bool activeLookupPending: false
    property int panelSession: 0

    showMediaToggle: true
    folderPath: root.liveMode ? (root.localPath(root.storedLiveFolder) || root.initialWallpaperFolder() + "/Live")
        : (root.localPath(root.storedFolder) || root.initialWallpaperFolder())
    bundledFiles: root.liveMode ? [] : Theme.options.map(option => ({
        fileName: option.id + ".png",
        name: option.name,
        path: Quickshell.shellPath("wallpapers/" + option.id + ".png"),
        url: Qt.resolvedUrl("../wallpapers/previews/" + option.id + ".jpg")
    }))
    placeholder: root.liveMode ? "Search live wallpapers..." : "Search wallpapers..."
    activeName: root.activeWallpaper
    activePaths: []
    applyStatus: wallpaperApply.running ? "Preparing wallpaper…" : ""
    canChooseFolder: true

    onApplyRequested: path => root.applyWallpaper(path)
    onChooseFolderRequested: {
        if (!folderDialog.running) {
            root.folderError = "";
            folderDialog.forLive = root.liveMode;
            folderDialog.exec(["python3", "-I", Quickshell.shellPath("modules/choose_profile_photo.py"),
                "--folder", root.folderPath]);
        }
    }

    onOpenChanged: {
        if (root.open) {
            ++root.panelSession;
            root.applyError = "";
            root.resolveActiveWallpaper();
        } else if (folderDialog.running)
            folderDialog.running = false;
    }

    onFilesChanged: {
        if (root.open)
            Qt.callLater(root.resolveActiveWallpaper);
    }

    onLiveModeChanged: {
        root.folderError = "";
        root.applyError = "";
        Qt.callLater(root.startSearch);
    }

    Component.onCompleted: {
        root.storedFolder = String(folderPreferences.value("folder", ""));
        root.storedLiveFolder = String(folderPreferences.value("liveFolder", ""));
    }

    Core.Settings {
        id: folderPreferences
        location: "file://" + Quickshell.statePath("wallpaper.ini")
    }

    Process {
        id: folderDialog
        property bool forLive: false
        stdout: StdioCollector {
            id: folderResult
            waitForEnd: true
        }

        onExited: code => {
            if (!root.open)
                return;

            const uri = folderResult.text.trim();
            if (code === 0 && root.localPath(uri)) {
                if (folderDialog.forLive)
                    root.storedLiveFolder = uri;
                else
                    root.storedFolder = uri;
                folderPreferences.setValue(folderDialog.forLive ? "liveFolder" : "folder", uri);
                folderPreferences.sync();
            } else if (code !== 0) {
                root.folderError = "Could not open folder chooser";
            }

            Qt.callLater(root.startSearch);
        }
    }

    function localPath(url) {
        const file = url.toString();
        if (!file.startsWith("file:///"))
            return "";
        try {
            return decodeURIComponent(file.slice("file://".length));
        } catch (error) {
            return "";
        }
    }

    function initialWallpaperFolder() {
        const pictures = root.localPath(root.picturesFolder);
        return pictures ? pictures + "/wallpapers" : "";
    }

    function resolveActiveWallpaper() {
        if (!root.open)
            return;
        if (linkReader.running) {
            root.activeLookupPending = true;
            return;
        }

        root.activeLookupPending = false;
        const script = `
            target=$(readlink -e -- "$1") || exit 0
            shift
            printf '%s\\0' "$target"
            for candidate do
                [ "$candidate" -ef "$target" ] || continue
                resolved=$(readlink -e -- "$candidate") || continue
                if [ "$resolved" = "$target" ]; then
                    printf '%s\\0' "$candidate"
                fi
            done
        `;
        linkReader.exec(["sh", "-c", script, "quickshell-wallpaper-link", root.wallpaperLink]
            .concat(root.files.map(entry => entry.path)));
    }

    function applyWallpaper(wall) {
        if (!wall || wallpaperApply.running)
            return;

        root.applyError = "";
        const script = `
            if [ -e "$2" ] && [ ! -L "$2" ]; then exit 42; fi
            if [ "$7" != live ]; then
                python3 -I "$6" image "$1" --mode dark --type scheme-tonal-spot --source-color-index 0 || true
            fi
            python3 -I "$3" "$1" "$4" "$5" || exit
            mkdir -p -- "$(dirname -- "$2")" && ln -sfnT -- "$1" "$2"
        `;
        wallpaperApply.forLive = root.liveMode;
        wallpaperApply.session = root.panelSession;
        wallpaperApply.exec(["sh", "-c", script, "quickshell-wallpaper", wall, root.wallpaperLink,
            Quickshell.shellPath("modules/wallfx/switch.py"), Quickshell.instanceId,
            root.reduceMotion ? "instant" : "animate",
            Quickshell.shellPath("modules/matugen_colors.py"), root.liveMode ? "live" : "image"]);
    }

    Process {
        id: wallpaperApply
        property int session: -1
        property bool forLive: false
        onExited: code => {
            if (code === 0) {
                if (root.open && root.liveMode === forLive && session === root.panelSession)
                    root.closeRequested();
                else if (root.open)
                    root.resolveActiveWallpaper();
            } else if (root.open && root.liveMode === forLive && session === root.panelSession)
                root.applyError = code === 42 ? "Move current_wallpaper aside to keep its contents." : "Could not apply wallpaper";
        }
    }

    Process {
        id: linkReader

        stdout: StdioCollector {
            id: linkCollector

            waitForEnd: true
        }

        onExited: code => {
            if (!root.open)
                return;

            if (root.activeLookupPending) {
                Qt.callLater(root.resolveActiveWallpaper);
            } else {
                const paths = code === 0 ? linkCollector.text.split("\0") : [];
                root.activeWallpaper = (paths.shift() ?? "").split("/").pop();
                root.activePaths = paths.filter(Boolean);
            }
        }
    }
}
