import QtQuick
import QtQuick.Controls

Slider {
    id: slider

    required property string icon
    required property color accentColor

    signal userChanged(real value)

    implicitHeight: 18
    padding: 0
    stepSize: 0.05
    wheelEnabled: true
    onMoved: userChanged(value)

    handle: Item {}

    background: Rectangle {
        radius: height / 2
        color: Theme.panel
        border.width: slider.visualFocus ? 1 : 0
        border.color: slider.accentColor

        Rectangle {
            width: parent.width * slider.visualPosition
            height: parent.height
            radius: Math.min(width, height) / 2
            color: slider.accentColor
            opacity: slider.enabled ? 1 : 0.45
        }

        MIcon {
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            name: slider.icon
            size: 13
            color: slider.visualPosition * parent.width >= 22 && slider.enabled ? Theme.onAccent : Theme.secondary
        }
    }
}
