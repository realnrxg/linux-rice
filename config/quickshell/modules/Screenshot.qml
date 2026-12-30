import QtQuick
import QtQuick.Layouts

Item {
    id: root

    required property bool open
    required property string fontFamily

    property bool reduceMotion: false
    property string previewPath: ""
    property string savedPath: ""
    property bool saving: false
    property string saveError: ""
    property int msLeft: 5000
    property int msTotal: 5000

    signal saveRequested()
    signal openFolderRequested()
    signal copyAgainRequested()
    signal discardRequested()

    readonly property color accent: Theme.accent
    readonly property real previewHeight: 76
    readonly property real buttonHeight: 34
    readonly property real buttonSpacing: 6
    readonly property real countdownHeight: 3
    readonly property real contentHeight: root.previewHeight + 8 + root.buttonHeight * 2 + root.buttonSpacing + 8 + root.countdownHeight
    readonly property real frac: root.msTotal > 0 ? Math.max(0, Math.min(1, root.msLeft / root.msTotal)) : 0
    readonly property bool saved: root.savedPath !== ""
    readonly property string fileName: String(root.savedPath || root.previewPath).split("/").pop()

    implicitWidth: 400
    implicitHeight: root.open ? root.contentHeight : 0
    opacity: root.open ? 1 : 0
    visible: root.open || opacity > 0
    enabled: root.open
    layer.enabled: visible && !root.reduceMotion
    layer.live: root.open
    clip: true

    Behavior on opacity {
        NumberAnimation {
            duration: root.reduceMotion ? 0 : root.open ? 160 : 110
            easing.type: Easing.OutCubic
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.previewHeight
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 118
                Layout.fillHeight: true
                radius: 8
                color: Theme.panel
                border.width: 1
                border.color: Theme.border
                clip: true

                Image {
                    id: previewImage
                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.previewPath ? "file://" + root.previewPath.split("/").map(encodeURIComponent).join("/") : ""
                    cache: false
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                }


            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: root.saved ? "Screenshot saved" : root.saving ? "Saving screenshot…" : "Screenshot copied"
                    color: Theme.text
                    font.family: "SF Pro Display"
                    font.pixelSize: 17
                }

                Text {
                    Layout.fillWidth: true
                    text: root.saveError || (root.saved ? root.fileName : "Copied to clipboard")
                    color: root.saveError ? Theme.error : root.saved ? Theme.accent : Theme.secondary
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                }

                Text {
                    visible: previewImage.status === Image.Ready
                    text: previewImage.sourceSize.width + " × " + previewImage.sourceSize.height
                    color: Theme.muted
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 8
            columns: 2
            columnSpacing: root.buttonSpacing
            rowSpacing: root.buttonSpacing

            ScreenshotButton {
                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonHeight
                fontFamily: root.fontFamily
                iconName: "save"
                primary: true
                label: root.saved ? "Saved" : root.saving ? "Saving…" : "Save screenshot"
                enabled: !root.saved && !root.saving
                onClicked: root.saveRequested()
            }

            ScreenshotButton {
                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonHeight
                fontFamily: root.fontFamily
                iconName: "folder_open"
                label: "Open folder"
                onClicked: root.openFolderRequested()
            }

            ScreenshotButton {
                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonHeight
                fontFamily: root.fontFamily
                iconName: "content_copy"
                label: "Copy again"
                onClicked: root.copyAgainRequested()
            }

            ScreenshotButton {
                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonHeight
                fontFamily: root.fontFamily
                iconName: "close"
                label: "Dismiss"
                onClicked: root.discardRequested()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.countdownHeight
            Layout.topMargin: 8
            radius: height / 2
            color: Theme.panel

            Rectangle {
                width: parent.width * root.frac
                height: parent.height
                radius: parent.radius
                color: root.accent
            }
        }
    }

    component ScreenshotButton: Rectangle {
        id: btn

        property string fontFamily: "SF Pro"
        property string iconName: ""
        property bool primary: false
        property string label: ""

        signal clicked()

        radius: 8
        color: btn.primary ? (btnMouse.containsMouse ? Theme.selected : Theme.panel) : (btnMouse.containsMouse ? Theme.border : Theme.panel)
        border.width: 1
        border.color: btn.primary ? Theme.selected : Theme.border
        opacity: btn.enabled ? 1 : 0.55

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            MIcon {
                name: btn.iconName
                size: 16
                color: btn.primary ? Theme.accent : Theme.text
            }

            Text {
                Layout.fillWidth: true
                text: btn.label
                color: btn.enabled ? Theme.text : Theme.muted
                font.family: btn.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }

        }

        MouseArea {
            id: btnMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (btn.enabled)
                    btn.clicked();
            }
        }
    }
}
