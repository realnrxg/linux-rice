import Quickshell
import Quickshell.Io

ImagePicker {
    id: root
    readonly property bool busy: applyTheme.running

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/fastfetch"
    readonly property string fastfetchDir: root.configDir + "/icons"
    readonly property string fastfetchConfigsDir: root.configDir + "/configs"
    readonly property string fastfetchLink: root.configDir + "/config.jsonc"
    property string activeFastfetch: ""
    property int panelSession: 0

    folderPath: root.fastfetchDir
    placeholder: "Search fastfetch themes..."
    activeName: root.activeFastfetch
    showBaseNames: true

    onApplyRequested: (path, name) => root.applyFastfetch(name)
    onOpenChanged: {
        root.panelSession++;
        if (root.open) {
            root.applyError = "";
            root.resolveActiveFastfetch();
        }
    }

    function resolveActiveFastfetch() {
        linkReader.exec(["readlink", "-e", root.fastfetchLink]);
    }

    function applyFastfetch(base) {
        if (!base || applyTheme.running)
            return;

        root.applyError = "";
        applyTheme.session = root.panelSession;
        applyTheme.exec(["sh", Quickshell.shellPath("modules/apply_fastfetch.sh"),
            root.fastfetchConfigsDir + "/" + base + ".jsonc", root.fastfetchLink]);
    }

    Process {
        id: applyTheme
        property int session: 0

        onExited: code => {
            if (code === 0) {
                root.resolveActiveFastfetch();
                if (root.open && session === root.panelSession)
                    root.closeRequested();
            } else if (root.open && session === root.panelSession) {
                root.applyError = code === 2 ? "This theme has no Fastfetch configuration"
                    : code === 3 ? "Fastfetch configuration is not a file" : "Could not switch Fastfetch theme";
            }
        }
    }

    Process {
        id: linkReader

        stdout: StdioCollector {
            id: linkCollector

            waitForEnd: true
        }

        onExited: function(exitCode, exitStatus) {
            const target = exitCode === 0 ? linkCollector.text.trim() : "";
            root.activeFastfetch = target.split("/").pop().replace(/\.[^.]+$/, "");
        }
    }
}
