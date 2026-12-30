import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    required property string fontFamily
    required property var store
    property bool open: false
    property bool reduceMotion: false

    readonly property var currentToast: root.store?.currentToast ?? null
    property var leavingToast: null
    readonly property var notification: root.currentToast ?? root.leavingToast
    onCurrentToastChanged: {
        if (root.currentToast)
            root.leavingToast = root.currentToast;
        else if (!root.visible)
            root.leavingToast = null;
    }
    onVisibleChanged: {
        if (!root.visible)
            root.leavingToast = null;
        else if (root.currentToast)
            root.leavingToast = root.currentToast;
    }
    readonly property bool critical: root.notification ? root.notification.critical === true : false
    readonly property int presentationId: root.open && root.currentToast ? root.currentToast.presentationId : 0

    signal dismissRequested()

    onPresentationIdChanged: {
        if (root.presentationId)
            entry.restart();
    }

    NumberAnimation {
        id: entry
        target: toastRow
        property: "opacity"
        from: 0
        to: 1
        duration: root.reduceMotion ? 90 : 140
        easing.type: Easing.OutCubic
    }

    RowLayout {
        id: toastRow

        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10
        visible: root.notification !== null
        transform: Translate {
            y: root.reduceMotion ? 0 : (1 - toastRow.opacity) * 4
        }

        Item {
            implicitWidth: 36
            implicitHeight: 36
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: Theme.panel
                border.width: 1
                border.color: root.critical ? Theme.selected : Theme.border
            }

            IconImage {
                id: toastIcon

                anchors.fill: parent
                anchors.margins: 5
                asynchronous: true
                source: root.notification && root.notification.image && !root.notification.image.startsWith("image://icon/")
                    ? root.notification.image
                    : (root.notification && root.notification.appIcon !== "" ? Quickshell.iconPath(root.notification.appIcon, true) : "")
                visible: source !== ""
            }

            MIcon {
                anchors.centerIn: parent
                name: root.critical ? "error" : "notifications"
                size: 16
                color: root.critical ? Theme.warning : Theme.secondary
                visible: !toastIcon.visible
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: root.notification ? root.notification.appName : ""
                color: Theme.muted
                font.family: root.fontFamily
                font.pixelSize: 10
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                text: root.notification ? root.notification.summary : ""
                textFormat: Text.PlainText
                color: Theme.text
                font.family: root.fontFamily
                font.pixelSize: 13
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                Layout.fillWidth: true
                visible: root.notification && root.notification.body !== ""
                text: root.notification ? root.notification.body : ""
                color: Theme.secondary
                font.family: root.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
            }
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: root.critical ? "!" : "\u2715"
            color: root.critical ? Theme.warning : Theme.muted
            font.family: root.fontFamily
            font.pixelSize: 12
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.open && root.currentToast !== null
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dismissRequested()
    }
}
