pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Item {
    id: root

    required property bool reduceMotion

    signal closeRequested()

    readonly property string sessionId: Quickshell.env("XDG_SESSION_ID") ?? ""
    readonly property var actions: [
        { label: "Sleep", icon: "bedtime", command: ["systemctl", "suspend"] },
        { label: "Log out", icon: "logout", command: root.sessionId
            ? ["loginctl", "terminate-session", root.sessionId]
            : ["hyprctl", "dispatch", Hyprland.usingLua ? "hl.dsp.exit()" : "exit"] },
        { label: "Lock", icon: "lock", command: ["qs", "-n", "-p", Quickshell.shellPath("lock/shell.qml")] },
        { label: "Restart", icon: "restart_alt", command: ["systemctl", "reboot"] },
        { label: "Shutdown", icon: "power_settings_new", command: ["systemctl", "poweroff"] }
    ]

    property string uptimeText: "Uptime unavailable"
    property int armedIndex: -1
    property double confirmationDeadline: 0
    property int hoveredIndex: -1
    property int focusedIndex: -1
    readonly property int selectedIndex: armedIndex >= 0 ? armedIndex
        : hoveredIndex >= 0 ? hoveredIndex : focusedIndex >= 0 ? focusedIndex : 2
    readonly property string labelText: root.armedIndex >= 0 ? "Confirm " + root.actions[root.armedIndex].label + "?"
        : root.actions[root.selectedIndex].label

    implicitHeight: content.implicitHeight

    function formatUptime(value) {
        const seconds = Number(value.trim().split(/\s+/)[0]);
        if (!value.trim() || !Number.isFinite(seconds) || seconds < 0)
            return "Uptime unavailable";

        const days = Math.floor(seconds / 86400);
        const hours = Math.floor(seconds / 3600) % 24;
        const minutes = Math.floor(seconds / 60) % 60;
        return "Up " + (days ? days + " d " : "") + (days || hours ? hours + " h " : "") + minutes + " min";
    }

    function clearConfirmation() {
        root.armedIndex = -1;
        root.confirmationDeadline = 0;
        confirmTimer.stop();
    }

    function moveSelection(direction) {
        const next = root.selectedIndex + direction;
        if (!root.enabled || next < 0 || next >= buttons.count)
            return false;

        root.clearConfirmation();
        root.hoveredIndex = -1;
        buttons.itemAt(next).forceActiveFocus(direction > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason);
        root.focusedIndex = next;
        return true;
    }

    function activate(index) {
        const action = root.actions[index];
        if (!root.enabled || !action)
            return;

        const now = Date.now();
        if (root.armedIndex === index && now < root.confirmationDeadline) {
            root.clearConfirmation();
            root.closeRequested();
            Quickshell.execDetached(action.command);
        } else {
            root.armedIndex = index;
            root.confirmationDeadline = now + confirmTimer.interval;
            confirmTimer.restart();
        }
    }

    onEnabledChanged: {
        if (!enabled) {
            root.clearConfirmation();
            root.hoveredIndex = -1;
            root.focusedIndex = -1;
        }
    }

    Timer {
        id: confirmTimer

        interval: 2600
        onTriggered: root.clearConfirmation()
    }

    Timer {
        interval: 60000
        repeat: true
        triggeredOnStart: true
        running: root.enabled
        onTriggered: uptimeQuery.running = true
    }

    Process {
        id: uptimeQuery

        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: root.uptimeText = root.formatUptime(text)
        }
    }

    ColumnLayout {
        id: content

        anchors.centerIn: parent
        spacing: 9

        Text {
            font.family: "SF Pro"
            Layout.alignment: Qt.AlignHCenter
            text: root.uptimeText
            color: Theme.secondary
            font.pixelSize: 11
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 13

            Repeater {
                id: buttons
                model: root.actions

                delegate: AbstractButton {
                    id: control

                    required property int index
                    required property var modelData
                    readonly property bool selected: root.selectedIndex === index
                    readonly property bool armed: root.armedIndex === index
                    property real pressScale: !root.reduceMotion && down ? 0.91 : 1

                    Behavior on pressScale {
                        NumberAnimation {
                            duration: root.reduceMotion ? 0 : 100
                            easing.type: Easing.OutCubic
                        }
                    }

                    implicitWidth: 43
                    implicitHeight: 43
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: armed ? "Confirm " + modelData.label : modelData.label
                    Accessible.description: "Activate twice to confirm"
                    onClicked: root.activate(index)

                    onHoveredChanged: {
                        if (hovered)
                            root.hoveredIndex = index;
                        else if (root.hoveredIndex === index)
                            root.hoveredIndex = -1;
                    }

                    onVisualFocusChanged: {
                        if (visualFocus)
                            root.focusedIndex = index;
                        else if (root.focusedIndex === index)
                            root.focusedIndex = -1;
                    }

                    Keys.onReturnPressed: event => {
                        if (!event.isAutoRepeat)
                            root.activate(index);
                    }
                    Keys.onEnterPressed: event => {
                        if (!event.isAutoRepeat)
                            root.activate(index);
                    }

                    background: Rectangle {
                        scale: control.pressScale
                        radius: height / 2
                        color: control.selected ? (control.down ? Qt.lighter(Theme.accent, 1.12) : Theme.accent) : Theme.panel
                        border.width: control.visualFocus ? 2 : 1
                        border.color: control.visualFocus ? Theme.text
                            : control.selected ? Theme.accent : Theme.raised

                        Behavior on color {
                            enabled: !root.reduceMotion
                            ColorAnimation { duration: 120 }
                        }
                    }

                    contentItem: MIcon {
                        scale: control.pressScale
                        name: control.armed ? "check" : control.modelData.icon
                        size: 17
                        color: control.selected ? Theme.onAccent : Theme.secondary
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        Item {
            id: label

            property string shownText: ""
            property string previousText: ""
            property real reveal: 1

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: Math.max(incoming.implicitWidth, outgoing.implicitWidth)
            implicitHeight: incoming.implicitHeight

            Component.onCompleted: label.shownText = root.labelText

            Connections {
                target: root

                function onLabelTextChanged() {
                    label.previousText = label.reveal < 0.5 ? label.previousText : label.shownText;
                    label.shownText = root.labelText;
                    if (root.enabled && root.visible && label.previousText !== label.shownText) {
                        labelFade.restart();
                    } else {
                        labelFade.stop();
                        label.reveal = 1;
                        label.previousText = "";
                    }
                }
            }

            NumberAnimation {
                id: labelFade
                target: label
                property: "reveal"
                from: 0
                to: 1
                duration: root.reduceMotion ? 70 : 135
                onFinished: label.previousText = ""
            }

            Text {
                id: outgoing
                anchors.centerIn: parent
                font.family: "SF Pro"
                font.pixelSize: 11
                text: label.previousText
                color: text.startsWith("Confirm ") ? Theme.accent : Theme.text
                opacity: 1 - label.reveal
            }

            Text {
                id: incoming
                anchors.centerIn: parent
                font.family: "SF Pro"
                font.pixelSize: 11
                text: label.shownText
                color: text.startsWith("Confirm ") ? Theme.accent : Theme.text
                opacity: label.reveal
            }
        }
    }
}
