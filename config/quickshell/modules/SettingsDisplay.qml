pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

SettingsPage {
    id: root
    readonly property bool busy: modeTrial.running || nightWrite.running || nightDebounce.running

    title: "Display"

    required property var brightness
    required property bool reduceMotion

    readonly property var monitors: root.brightness.monitors
    readonly property bool active: root.visible && root.enabled

    property string modeMenu: ""
    property string errorText: ""
    readonly property bool nightAvailable: nightTemperatureAvailable && nightIdentityAvailable
    property bool nightTemperatureAvailable: false
    property bool nightIdentityAvailable: false
    property bool nightOn: false
    property int temperature: 4200
    property int secondsToConfirm: 0
    property double confirmationDeadline: 0
    readonly property bool confirming: secondsToConfirm > 0
    property real confirmationReveal: 0

    function animateConfirmation() {
        confirmationAnimation.stop();
        const target = root.confirming ? 1 : 0;
        if (root.reduceMotion) {
            root.confirmationReveal = target;
        } else {
            confirmationAnimation.from = root.confirmationReveal;
            confirmationAnimation.to = target;
            confirmationAnimation.start();
        }
    }

    onConfirmingChanged: root.animateConfirmation()
    onReduceMotionChanged: {
        if (root.reduceMotion)
            root.animateConfirmation();
    }

    NumberAnimation {
        id: confirmationAnimation

        target: root
        property: "confirmationReveal"
        duration: 190
        easing.type: Easing.OutCubic
    }

    function chooseMode(monitor, mode = "", scale = "") {
        if (modeTrial.running)
            return;
        root.errorText = "";
        root.modeMenu = "";
        modeTrial.command = ["python3", "-I", Quickshell.shellPath("modules/display_mode_trial.py"), monitor.name, mode, String(scale)];
        modeTrial.running = true;
    }

    function clearConfirmation() {
        root.confirmationDeadline = 0;
        root.secondsToConfirm = 0;
    }

    function finishMode(keep) {
        root.clearConfirmation();
        modeTrial.write(keep ? "K" : "R");
    }

    function readNight() {
        nightTemperatureQuery.running = true;
        nightIdentityQuery.running = true;
    }

    function toggleNight(value) {
        root.nightOn = value;
        nightDebounce.restart();
    }

    onActiveChanged: {
        if (root.active)
            root.readNight();
        else if (root.confirming)
            root.finishMode(false);
    }

    Process {
        id: modeTrial

        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (line !== "applied")
                    return;
                if (root.active) {
                    root.confirmationDeadline = Date.now() + 12000;
                    root.secondsToConfirm = 12;
                } else {
                    root.finishMode(false);
                }
                monitorRefresh.restart();
            }
        }
        onExited: exitCode => {
            root.clearConfirmation();
            if (exitCode === 2)
                root.errorText = "Hyprland couldn’t restore the previous display setting.";
            else if (exitCode === 3)
                root.errorText = "Another display change is awaiting confirmation.";
            else if (exitCode !== 0)
                root.errorText = "Hyprland couldn’t apply the display setting.";
            monitorRefresh.restart();
        }
    }

    Timer {
        id: monitorRefresh

        interval: 160
        onTriggered: root.brightness.refreshMonitors()
    }

    Timer {
        interval: 250
        repeat: true
        running: root.confirmationDeadline > 0
        onTriggered: root.secondsToConfirm = Math.max(0, Math.ceil((root.confirmationDeadline - Date.now()) / 1000))
    }

    Process {
        id: nightTemperatureQuery

        command: ["hyprctl", "hyprsunset", "temperature"]
        stdout: StdioCollector {
            onStreamFinished: {
                const kelvin = Number(text.trim());
                root.nightTemperatureAvailable = kelvin >= 1000 && kelvin <= 20000;
                if (root.nightTemperatureAvailable && !nightDebounce.running && !nightWrite.running)
                    root.temperature = kelvin;
            }
        }
    }

    Process {
        id: nightIdentityQuery

        command: ["hyprctl", "hyprsunset", "identity", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = text.trim().toLowerCase();
                root.nightIdentityAvailable = state === "true" || state === "false";
                if (root.nightIdentityAvailable && !nightDebounce.running && !nightWrite.running)
                    root.nightOn = state === "false";
            }
        }
    }

    Process {
        id: nightWrite

        stdout: StdioCollector { id: nightReply }
        onExited: exitCode => {
            if (exitCode !== 0 || nightReply.text.trim().toLowerCase() !== "ok")
                root.errorText = "Couldn’t change Night Light.";
            if (!nightDebounce.running)
                root.readNight();
        }
    }

    Timer {
        id: nightDebounce

        interval: 180
        onTriggered: {
            if (nightWrite.running) {
                restart();
                return;
            }
            nightWrite.command = root.nightOn
                ? ["hyprctl", "hyprsunset", "temperature", String(root.temperature)]
                : ["hyprctl", "hyprsunset", "identity"];
            nightWrite.running = true;
        }
    }

    Text {
        font.family: "SF Pro"
        Layout.fillWidth: true
        visible: text !== ""
        text: root.errorText || root.brightness.writeError
        wrapMode: Text.Wrap
        color: Theme.error
        font.pixelSize: 11
    }

    component ConfirmationButton: Button {
        font.family: "SF Pro"
        id: choice

        property bool primary: false

        horizontalPadding: 12
        verticalPadding: 0
        implicitHeight: 28
        implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding

        contentItem: Text {
            font.family: "SF Pro"
            text: choice.text
            color: choice.primary ? Theme.onAccent : Theme.secondary
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            radius: height / 2
            color: choice.primary ? (choice.hovered || choice.down ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
                : choice.hovered || choice.down ? Theme.selected : Theme.panel
            border.width: choice.visualFocus ? 2 : 0
            border.color: choice.primary ? Theme.text : Theme.accent

            Behavior on color {
                enabled: !root.reduceMotion
                ColorAnimation { duration: 100 }
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    banner: Item {
        width: parent.width - 6
        height: 62 * root.confirmationReveal
        opacity: root.confirmationReveal
        visible: root.confirmationReveal > 0
        enabled: root.confirming
        clip: true

        Rectangle {
            y: 4 - (1 - root.confirmationReveal) * 5
            width: parent.width
            height: 54
            radius: 14
            color: Theme.panel
            border.color: Theme.selected

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 7

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: height / 2
                    color: Theme.selected

                    MIcon {
                        anchors.fill: parent
                        name: "desktop_windows"
                        size: 16
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        font.family: "SF Pro"
                        Layout.fillWidth: true
                        text: "Keep display settings?"
                        color: Theme.text
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Text {
                        font.family: "SF Pro"
                        Layout.fillWidth: true
                        text: "Reverts in " + Math.max(1, root.secondsToConfirm) + " s"
                        color: Theme.secondary
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }

                ConfirmationButton {
                    text: "Revert"
                    onClicked: root.finishMode(false)
                }

                ConfirmationButton {
                    text: "Keep"
                    primary: true
                    onClicked: root.finishMode(true)
                }
            }
        }
    }

    Text {
        font.family: "SF Pro"
        visible: root.brightness.monitorQueryComplete && root.monitors.length === 0
        text: "No displays reported by Hyprland"
        color: Theme.secondary
        font.pixelSize: 12
    }

    Repeater {
        model: root.monitors

        delegate: Rectangle {
            id: card

            required property var modelData
            readonly property var monitor: modelData
            readonly property var device: root.brightness.forMonitor(monitor)
            readonly property var reading: root.brightness.reading(device)
            readonly property var modes: (monitor.availableModes ?? []).map(mode => mode.replace(/Hz$/i, ""))
                .filter(mode => /^\d+x\d+@\d+(\.\d+)?$/.test(mode))

            Layout.fillWidth: true
            implicitHeight: displayContents.implicitHeight + 16
            radius: 14
            color: Theme.panel
            border.color: Theme.raised

            ColumnLayout {
                id: displayContents

                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    MIcon {
                        name: "desktop_windows"
                        size: 19
                        color: card.monitor.focused ? Theme.accent : Theme.secondary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            font.family: "SF Pro"
                            Layout.fillWidth: true
                            text: card.monitor.name
                            color: Theme.text
                            font.pixelSize: 12
                        }

                        Text {
                            font.family: "SF Pro"
                            Layout.fillWidth: true
                            text: card.monitor.width + "×" + card.monitor.height + " · "
                                + Number(card.monitor.refreshRate).toFixed(2).replace(/\.00$/, "") + " Hz · " + card.monitor.scale + "×"
                            color: Theme.secondary
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        font.family: "SF Pro"
                        visible: !!card.monitor.focused
                        text: "Focused"
                        color: Theme.accent
                        font.pixelSize: 10
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: !!card.reading
                    spacing: 7

                    SliderTrack {
                        id: displayBrightness

                        Layout.fillWidth: true
                        icon: "brightness_high"
                        accentColor: Theme.accent
                        value: (card.reading?.percent ?? 0) / 100
                        Accessible.name: "Brightness for " + card.monitor.name
                        onUserChanged: level => root.brightness.setLevel(card.device, level * 100)
                    }

                    Text {
                        font.family: "SF Pro"
                        text: (card.reading?.percent ?? 0) + "%"
                        color: Theme.secondary
                        font.pixelSize: 10
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [1, 1.25, 1.5, 1.75, 2]

                        delegate: Button {
                            font.family: "SF Pro"
                            id: scaleButton

                            required property real modelData
                            readonly property bool selected: Math.abs(modelData - Number(card.monitor.scale)) < 0.015

                            text: modelData + "×"
                            enabled: !selected && !modeTrial.running
                            horizontalPadding: 9
                            verticalPadding: 0
                            implicitHeight: 24
                            Accessible.name: "Scale " + text + " for " + card.monitor.name
                            onClicked: root.chooseMode(card.monitor, "", modelData)

                            background: Rectangle {
                                radius: height / 2
                                color: scaleButton.selected ? Theme.accent : scaleButton.hovered || scaleButton.visualFocus ? Theme.selected : Theme.raised
                            }
                            contentItem: Text {
                                font.family: "SF Pro"
                                text: scaleButton.text
                                color: scaleButton.selected ? Theme.onAccent : Theme.text
                                font.pixelSize: 10
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                SettingsDeviceRow {
                    visible: card.modes.length > 0
                    title: "Resolution & refresh rate"
                    glyph: "display_settings"
                    action: root.modeMenu === card.monitor.name ? "Hide modes" : "Choose mode"
                    actionable: !modeTrial.running
                    onActivate: root.modeMenu = root.modeMenu === card.monitor.name ? "" : card.monitor.name
                }

                Repeater {
                    model: root.modeMenu === card.monitor.name ? card.modes : []

                    delegate: SettingsDeviceRow {
                        required property string modelData

                        title: modelData.replace("x", "×").replace("@", " @ ") + " Hz"
                        glyph: "desktop_windows"
                        selected: {
                            const dimensions = modelData.split("@");
                            return dimensions[0] === card.monitor.width + "x" + card.monitor.height
                                && Math.abs(Number(dimensions[1]) - Number(card.monitor.refreshRate)) < 0.05;
                        }
                        actionable: !selected && !modeTrial.running
                        onActivate: root.chooseMode(card.monitor, modelData)
                    }
                }
            }
        }
    }

    SettingsDeviceRow {
        visible: root.nightAvailable
        title: "Night Light"
        detail: root.nightOn ? root.temperature + " K" : "Off"
        glyph: "nightlight"
        selected: root.nightOn
        action: root.nightOn ? "Turn off" : "Turn on"
        onActivate: root.toggleNight(!root.nightOn)
    }

    SliderTrack {
        Layout.fillWidth: true
        visible: root.nightAvailable && root.nightOn
        icon: "nightlight"
        accentColor: Theme.accent
        value: (root.temperature - 1200) / 5300
        Accessible.name: "Night Light temperature"
        onUserChanged: level => {
            root.temperature = Math.round((1200 + level * 5300) / 100) * 100;
            nightDebounce.restart();
        }
    }
}
