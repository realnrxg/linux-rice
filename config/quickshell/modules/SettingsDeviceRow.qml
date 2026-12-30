pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    required property string title
    required property string glyph
    property string detail: ""
    property string action: ""
    property bool selected: false
    property bool actionable: true
    signal activate()

    Layout.fillWidth: true
    implicitHeight: root.detail ? 48 : 38
    radius: 12
    color: Theme.panel
    border.width: 1
    border.color: Theme.raised

    RowLayout {
        anchors.fill: parent
        anchors.margins: 6
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 8

        Rectangle {
            Layout.preferredWidth: 26
            Layout.preferredHeight: width
            radius: width / 2
            color: root.selected ? Theme.accent : Theme.border

            MIcon {
                anchors.fill: parent
                name: root.glyph
                size: 15
                color: root.selected ? Theme.onAccent : Theme.text
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                font.family: "SF Pro Display"
                Layout.fillWidth: true
                text: root.title
                textFormat: Text.PlainText
                color: Theme.text
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            Text {
                font.family: "SF Pro"
                Layout.fillWidth: true
                visible: root.detail !== ""
                text: root.detail
                textFormat: Text.PlainText
                color: Theme.secondary
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }

        MIcon {
            visible: root.selected && root.action === ""
            name: "check"
            size: 17
            color: Theme.accent
        }

        Button {
            font.family: "SF Pro"
            id: rowButton

            visible: root.action !== ""
            enabled: root.actionable
            text: root.action
            horizontalPadding: 10
            verticalPadding: 0
            implicitHeight: 25
            Accessible.name: root.action + " " + root.title
            onClicked: root.activate()

            background: Rectangle {
                radius: height / 2
                color: rowButton.hovered || rowButton.visualFocus ? Theme.selected : Theme.panel
            }

            contentItem: Text {
                font.family: "SF Pro"
                text: rowButton.text
                color: rowButton.enabled ? Theme.accent : Theme.secondary
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    AbstractButton {
        id: selectButton

        anchors.fill: parent
        enabled: root.action === "" && root.actionable
        visible: enabled
        Accessible.name: "Select " + root.title
        onClicked: root.activate()

        background: Rectangle {
            radius: root.radius
            color: selectButton.hovered ? Theme.selected : "transparent"
            border.width: selectButton.visualFocus ? 1 : 0
            border.color: Theme.accent
        }
    }
}
