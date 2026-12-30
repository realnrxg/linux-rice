pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    property var scene: null
    property real progress: 0
    property bool committed: false
    readonly property bool loaded: {
        if (!scene || outputs.instances.length === 0 || outputs.instances.length !== Quickshell.screens.length)
            return false;
        for (const output of outputs.instances)
            if (!output.ready) return false;
        return true;
    }
    onLoadedChanged: if (loaded && scene && !animation.running && progress === 0) animation.start()

    function clear() {
        animation.stop();
        watchdog.stop();
        scene = null;
        progress = 0;
        committed = false;
    }

    IpcHandler {
        target: "wallpaperTransition"

        function prepare(description: string): string {
            const next = JSON.parse(description);
            root.clear();
            watchdog.restart();
            root.scene = next;
            return next.token;
        }
        function state(token: string): string {
            if (root.scene?.token !== token) return "expired";
            return root.loaded && root.progress >= 0.09 ? "covered" : "loading";
        }
        function finish(token: string, result: string): void {
            if (root.scene?.token !== token) return;
            if (result !== "applied" || root.progress === 1) root.clear();
            else root.committed = true;
        }
    }

    Timer { id: watchdog; interval: 8000; onTriggered: root.clear() }

    NumberAnimation {
        id: animation
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: 2000
        onFinished: if (root.committed) root.clear()
    }

    Variants {
        id: outputs
        model: root.scene ? Quickshell.screens : []
        PanelWindow {
            id: window
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "island-wallpaper-transition"

            readonly property bool ready: backingWindowVisible && width > 0 && height > 0
                && oldImage.status === Image.Ready && newImage.status === Image.Ready
                && field.status === Image.Ready && line.status === Image.Ready
                && effect.GraphicsInfo.api !== GraphicsInfo.Software && effect.status !== ShaderEffect.Error

            function crop(img) {
                const w = Math.max(img.implicitWidth, 1), h = Math.max(img.implicitHeight, 1);
                const scale = Math.max(width / w, height / h, 0.001);
                const u = width / (scale * w), v = height / (scale * h);
                return Qt.vector4d((1-u)/2, (1-v)/2, u, v);
            }

            Image {
                id: oldImage
                visible: false
                asynchronous: true
                cache: false
                sourceSize.width: Math.max(1, window.width)
                source: root.scene?.old[window.modelData.name] ?? ""
            }
            Image {
                id: newImage
                visible: false
                asynchronous: true
                cache: false
                sourceSize.width: Math.max(1, window.width)
                source: root.scene?.image ?? ""
            }
            Image {
                id: field
                visible: false
                asynchronous: true
                cache: false
                smooth: true
                source: root.scene?.field ?? ""
            }
            Image {
                id: line
                visible: false
                asynchronous: true
                cache: false
                source: root.scene?.line ?? ""
            }
            ShaderEffect {
                id: effect
                anchors.fill: parent
                opacity: root.loaded ? Math.min(1, root.progress / 0.065) : 0
                property var oldTex: oldImage
                property var newTex: newImage
                property var fieldTex: field
                property var lineTex: line
                property real t: root.progress
                property real sw: width
                property real fw: Math.max(1, field.implicitWidth)
                property real lw: Math.max(1, line.implicitWidth)
                property real lh: Math.max(1, line.implicitHeight)
                property real lineW: 1.5
                property real sdRange: 16
                property vector4d cropOld: window.crop(oldImage)
                property vector4d cropNew: window.crop(newImage)
                property color ink: "#f2f2f7"
                fragmentShader: Qt.resolvedUrl("wallfx/outline-285c61c55fa2.frag.qsb")
            }
        }
    }
}
