pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

Item {
    id: root

    required property string title
    readonly property int maximumHeight: Math.max(140, Math.min(440, (Screen.height || 490) - 50))
    property alias tools: headerTools.data
    property alias banner: bannerSlot.data
    default property alias content: body.data
    signal backRequested()

    implicitHeight: Math.min(maximumHeight, header.height + bannerSlot.height + body.implicitHeight + 8)

    palette.window: Theme.background
    palette.windowText: Theme.text
    palette.dark: Theme.border
    palette.mid: Theme.border
    palette.midlight: Theme.border
    palette.button: Theme.selected
    palette.buttonText: Theme.accent
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.onAccent

    Button {
        font.family: "SF Pro"
        id: backButton

        width: 30
        height: 30
        anchors.left: parent.left
        anchors.top: parent.top
        Accessible.name: "Back to Settings"
        onClicked: root.backRequested()

        background: Rectangle {
            radius: width / 2
            color: backButton.hovered || backButton.visualFocus ? Theme.selected : Theme.panel
        }

        contentItem: MIcon {
            name: "chevron_left"
            size: 19
            color: Theme.text
        }
    }

    RowLayout {
        id: header

        anchors.left: backButton.right
        anchors.leftMargin: 9
        anchors.right: parent.right
        anchors.top: parent.top
        height: 34
        spacing: 8

        Text {
            font.family: "SF Pro Display"
            Layout.fillWidth: true
            text: root.title
            color: Theme.text
            font.pixelSize: 15
        }

        RowLayout {
            id: headerTools
        }
    }

    Item {
        id: bannerSlot

        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: childrenRect.height
    }

    Flickable {
        id: view

        anchors.top: bannerSlot.bottom
        anchors.topMargin: 5
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 4
        }

        ColumnLayout {
            id: body

            width: view.width - 6
            spacing: 6
        }
    }
}
