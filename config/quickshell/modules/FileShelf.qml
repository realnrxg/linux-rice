pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Controls
import QtQuick.Layouts

FocusScope {
    id: root
    required property bool open
    required property bool reduceMotion
    required property string fontFamily
    required property QtObject storage
    readonly property var files: storage.files
    readonly property int current: storage.current
    readonly property string uri: files[current] ?? ""
    signal closeRequested()

    function addFiles(urls) {
        const next = files.slice();
        for (const value of urls) {
            const url = value.toString();
            if (url.startsWith("file:///") && !next.includes(url))
                next.push(url);
        }
        if (next.length > files.length) {
            storage.files = next;
            storage.current = next.length - 1;
        }
    }

    function removeCurrent() {
        if (!uri)
            return;
        storage.files = files.filter((_, i) => i !== current);
        storage.current = Math.max(0, Math.min(current, files.length - 1));
    }

    function fileName(url) {
        const name = url.replace(/\/$/, "").split("/").pop();
        try { return decodeURIComponent(name) || "/"; }
        catch (error) { return name; }
    }

    enabled: open
    opacity: open ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 140 } }
    onOpenChanged: { if (open) Qt.callLater(() => { if (root.open) root.forceActiveFocus(); }); }
    Keys.onEscapePressed: root.closeRequested()
    Keys.onLeftPressed: storage.current = Math.max(0, current - 1)
    Keys.onRightPressed: storage.current = Math.max(0, Math.min(files.length - 1, current + 1))
    Keys.onDeletePressed: removeCurrent()

    component ShelfButton: ToolButton {
        required property string glyph
        required property string description
        implicitWidth: 26
        implicitHeight: 26
        Accessible.name: description
        ToolTip.visible: hovered
        ToolTip.text: description
        background: Rectangle {
            radius: width / 2
            color: parent.hovered || parent.visualFocus ? Theme.selected : Theme.panel
        }
        contentItem: MIcon { name: parent.glyph; size: 16 }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Shelf"; color: Theme.text; font.family: root.fontFamily; font.bold: true }
            Item { Layout.fillWidth: true }
            Text {
                visible: root.files.length > 0
                text: (root.current + 1) + " / " + root.files.length
                font.family: root.fontFamily
                color: Theme.secondary
            }
            ShelfButton { visible: !!root.uri; glyph: "remove"; description: "Remove from shelf"; onClicked: root.removeCurrent() }
            ShelfButton { glyph: "close"; description: "Close shelf"; onClicked: root.closeRequested() }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ShelfButton {
                visible: root.files.length > 1
                enabled: root.current > 0
                opacity: enabled ? 1 : 0.4
                glyph: "chevron_left"; description: "Previous file"; onClicked: root.storage.current--
            }
            Rectangle {
                id: card
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: drop.containsDrag ? Theme.selected : Theme.panel
                Behavior on color { ColorAnimation { duration: root.reduceMotion ? 0 : 100 } }

                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: drop.containsDrag ? Theme.accent : Theme.muted
                        strokeWidth: 1
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [3, 4]
                        PathRectangle { x: 1; y: 1; width: Math.max(0, card.width - 2); height: Math.max(0, card.height - 2); radius: 12 }
                    }
                }
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 20
                    spacing: 2
                    MIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: root.uri && !drop.containsDrag ? "draft" : "move_to_inbox"
                        color: Theme.accent
                        size: 21
                    }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle; textFormat: Text.PlainText
                        text: drop.containsDrag ? "Release to add" : root.uri ? root.fileName(root.uri) : "Drop files here"
                        color: Theme.text; font.family: root.fontFamily
                    }
                    Text {
                        visible: !!root.uri && !drop.containsDrag
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Drag out to copy"; color: Theme.secondary; font.family: root.fontFamily; font.pixelSize: 11
                    }
                }
                Drag.mimeData: ({ "text/uri-list": root.uri + "\r\n" })
                Drag.supportedActions: Qt.CopyAction
                Drag.dragType: Drag.Automatic
                Drag.active: fileDrag.active

                DragHandler {
                    id: fileDrag
                    target: null
                    enabled: !!root.uri
                }
                DropArea {
                    id: drop
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onEntered: event => {
                        event.accepted = event.source !== card && !!(event.supportedActions & Qt.CopyAction);
                        if (event.accepted) event.action = Qt.CopyAction;
                    }
                    onDropped: event => {
                        const urls = event.getDataAsString("text/uri-list").split(/\r?\n/);
                        if (event.source === card || !urls.some(url => url.startsWith("file:///"))) {
                            event.accepted = false;
                            return;
                        }
                        root.addFiles(urls);
                        event.accept(Qt.CopyAction);
                    }
                }
            }
            ShelfButton {
                visible: root.files.length > 1
                enabled: root.current < root.files.length - 1
                opacity: enabled ? 1 : 0.4
                glyph: "chevron_right"; description: "Next file"; onClicked: root.storage.current++
            }
        }
    }
}
