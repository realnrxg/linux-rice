pragma ComponentBehavior: Bound

import QtQuick
import QtCore as Core
import Quickshell.Widgets
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string islandConfig: Quickshell.shellDir.replace(/\/[^/]+\/?$/, "/shell.qml")
    readonly property string motionPreferences: motionFile.text()
    readonly property bool reduceMotion: /^reduceMotion=true\s*$/m.test(motionPreferences)
    readonly property bool floatingPill: /^floatingPill=true\s*$/m.test(motionPreferences)

    Core.Settings {
        id: profile
        location: "file://" + Quickshell.statePath("../" + Qt.md5(root.islandConfig) + "/profile.ini")
        property url photo
    }

    FileView {
        id: motionFile
        path: Quickshell.statePath("../" + Qt.md5(root.islandConfig) + "/motion.ini")
        blockLoading: true
        printErrors: false
    }

    Timer {
        id: pamActionTimer
        interval: 50
        onTriggered: {
            if (!pam.start())
                lockUI.showRetry();
        }
    }

    Process {
        id: powerActionProc

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length > 0) console.log("[power] stdout:", text);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.length > 0) console.log("[power] stderr:", text);
            }
        }
        onExited: (exitCode, exitStatus) => {
            console.log("[power] '" + command.join(" ") + "' exited with code " + exitCode + " (status " + exitStatus + ")");
        }

        function run(cmd) {
            command = cmd;
            running = true;
        }
    }

    QtObject {
        id: lockUI
        property bool failed: false
        property bool retryRequired: false
        property bool answeredPrompt: false

        function showRetry() {
            authenticating = false;
            retryRequired = true;
            failed = true;
            statusText = "Authentication unavailable";
            promptText = "Press Enter to retry";
            promptRevision++;
        }

        function retry() {
            if (!retryRequired) return;
            retryRequired = false;
            failed = false;
            promptText = "Connecting…";
            pamActionTimer.start();
        }

        property bool unlocking: false
        property real departure: 0
        property bool authenticating: false
        property string statusText: "Locked"
        property string promptText: "Enter password"
        property int promptRevision: 0
        property bool powerMenuOpen: false
        property int armedPowerIndex: -1
        property double powerDeadline: 0
        function disarmPower() {
            armedPowerIndex = -1;
            powerDeadline = 0;
            powerTimeout.stop();
        }
    }

    Timer {
        id: powerTimeout
        interval: 2600
        onTriggered: lockUI.disarmPower()
    }

    PamContext {
        id: pam
        Component.onCompleted: pamActionTimer.start()

        onPamMessage: {
            const message = pam.message.trim();
            if (pam.responseRequired) {
                lockUI.promptText = message || "Enter response";
                lockUI.authenticating = false;
                lockUI.promptRevision++;
            } else if (lockUI.authenticating && message) {
                lockUI.statusText = message;
            }
        }

        onCompleted: (result) => {
            lockUI.authenticating = false;
            if (result === PamResult.Success) {
                lockUI.unlocking = true;
                unlockTransition.start();
            } else if (result === PamResult.Failed && lockUI.answeredPrompt) {
                lockUI.failed = true;
                lockUI.statusText = "Access Denied";
                pamActionTimer.start();
            } else {
                lockUI.showRetry();
            }
            lockUI.answeredPrompt = false;
        }
    }

    SequentialAnimation {
        id: unlockTransition
        NumberAnimation {
            target: lockUI
            property: "departure"
            to: 1
            duration: root.reduceMotion ? 0 : 280
            easing.type: Easing.InOutCubic
        }
        ScriptAction {
            script: {
                rootLock.locked = false;
                Qt.quit();
            }
        }
    }

    WlSessionLock {
        id: rootLock
        locked: true

        WlSessionLockSurface {
            Item {
                id: screenRoot
                anchors.fill: parent

                readonly property real sc: Math.max(0.5, Math.min(2.0, (screenRoot.width > 0 ? screenRoot.width : 1920) / 1920))
                readonly property string wallpaperPath: "file://" + (Quickshell.env("XDG_CONFIG_HOME")
                    || Quickshell.env("HOME") + "/.config") + "/hypr/current_wallpaper"
                readonly property real clockSize: Math.round(Math.max(70, Math.min(160, width * 0.079, height * 0.14)))
                property real arrival: 0
                readonly property real reveal: arrival * (1 - lockUI.departure)
                enabled: !lockUI.unlocking
                Connections {
                    target: lockUI
                    function onUnlockingChanged() {
                        if (lockUI.unlocking)
                            clockArrival.stop();
                    }
                }

                Component.onCompleted: {
                    if (root.reduceMotion)
                        arrival = 1;
                    else
                        clockArrival.start();
                }

                NumberAnimation {
                    id: clockArrival
                    target: screenRoot
                    property: "arrival"
                    to: 1
                    duration: 480
                    easing.type: Easing.OutCubic
                }
                readonly property color textColor: "#f2f2f2"
                readonly property color subTextColor: "#d3e2e6"
                readonly property color accent: "#0a84ff"
                readonly property color errorColor: "#f7768e"

                Rectangle {
                    anchors.fill: parent
                    color: "#101010"
                }

                Image {
                    id: bgWallpaper
                    anchors.fill: parent
                    source: screenRoot.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }

                Rectangle {
                    anchors.fill: parent
                    visible: bgWallpaper.status === Image.Ready
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#59101925" }
                        GradientStop { position: 0.45; color: "#25101925" }
                        GradientStop { position: 1; color: "#b0101925" }
                    }
                }

                Rectangle {
                    id: powerButton
                    opacity: Math.max(0, 1 - 3 * lockUI.departure)
                    readonly property real unit: Math.max(0.8, screenRoot.sc)
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.margins: 20 * unit
                    height: 46 * unit
                    width: height + (lockUI.powerMenuOpen ? actions.width + 5 * unit : 0)
                    radius: height / 2
                    color: "#e6191a20"
                    border.color: "#40ffffff"
                    clip: true
                    z: 10
                    Behavior on width {
                        NumberAnimation { duration: root.reduceMotion ? 0 : 180; easing.type: Easing.OutCubic }
                    }

                    Row {
                        id: actions
                        anchors.right: powerToggle.left
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: lockUI.powerMenuOpen
                        opacity: enabled ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 120 } }

                        Repeater {
                            model: [
                                { label: "Sleep", icon: "bedtime", cmd: ["systemctl", "suspend"] },
                                { label: "Restart", icon: "restart_alt", cmd: ["systemctl", "reboot"] },
                                { label: "Shutdown", icon: "power_settings_new", cmd: ["systemctl", "poweroff"] }
                            ]
                            delegate: Rectangle {
                                id: option
                                required property int index
                                required property var modelData
                                readonly property bool armed: lockUI.armedPowerIndex === index
                                width: 62 * powerButton.unit
                                height: 36 * powerButton.unit
                                radius: height / 2
                                color: armed ? Qt.tint("#282a30", Qt.alpha(screenRoot.accent, 0.25)) : hit.containsMouse ? "#383a40" : "transparent"
                                Column {
                                    anchors.centerIn: parent
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: option.armed ? "check" : option.modelData.icon
                                        font.family: "Material Symbols Rounded"
                                        font.pixelSize: 16 * powerButton.unit
                                        color: option.armed ? screenRoot.accent : screenRoot.textColor
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: option.armed ? "Confirm" : option.modelData.label
                                        font.family: "SF Pro"
                                        font.pixelSize: 10 * powerButton.unit
                                        color: screenRoot.textColor
                                    }
                                }
                                MouseArea {
                                    id: hit
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (option.armed && Date.now() < lockUI.powerDeadline) {
                                            lockUI.powerMenuOpen = false;
                                            lockUI.disarmPower();
                                            powerActionProc.run(option.modelData.cmd);
                                        } else {
                                            lockUI.armedPowerIndex = option.index;
                                            lockUI.powerDeadline = Date.now() + powerTimeout.interval;
                                            powerTimeout.restart();
                                        }
                                    }
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: powerToggle
                        anchors.right: parent.right
                        width: parent.height
                        height: width
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            lockUI.powerMenuOpen = !lockUI.powerMenuOpen;
                            lockUI.disarmPower();
                        }
                        Text {
                            anchors.centerIn: parent
                            text: lockUI.powerMenuOpen ? "close" : "power_settings_new"
                            color: screenRoot.textColor
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 21 * powerButton.unit
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        lockUI.failed = false;
                        lockUI.statusText = "Locked";
                        inputField.forceActiveFocus();
                        lockUI.powerMenuOpen = false;
                        lockUI.disarmPower();
                    }
                }

                SystemClock {
                    id: clock
                    precision: SystemClock.Minutes
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.floatingPill ? 10 : 0
                    width: 120
                    height: root.floatingPill ? 30 : 25
                    radius: root.floatingPill ? 15 : 8
                    topLeftRadius: root.floatingPill ? radius : 0
                    topRightRadius: topLeftRadius
                    color: "#000000"
                    opacity: Math.max(0, 1 - screenRoot.reveal * 2)
                }

                Item {
                    id: clockHeader

                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property real originCenter: root.floatingPill ? 25 : 12.5
                    readonly property real destinationCenter: Math.max(screenRoot.height * 0.205, 72)
                    readonly property real progress: screenRoot.reveal
                    readonly property real clockScale: (14 + (screenRoot.clockSize - 14) * progress) / screenRoot.clockSize
                    width: Math.max(120, lockTime.implicitWidth)
                    height: Math.max(lockTime.implicitHeight, root.floatingPill ? 30 : 25)
                    y: originCenter + (destinationCenter - originCenter) * progress - height / 2

                    Text {
                        id: lockTime
                        anchors.centerIn: parent
                        text: Qt.formatTime(clock.date, "h:mm AP")
                        color: screenRoot.textColor
                        font.family: "SF Pro Display"
                        font.pixelSize: screenRoot.clockSize
                        scale: clockHeader.clockScale
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height / 2 - (lockTime.height / 2 + implicitHeight + 2) * clockHeader.progress
                        text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
                        color: screenRoot.subTextColor
                        font.family: "SF Pro Display"
                        font.pixelSize: Math.max(16, Math.round(20 * screenRoot.sc))
                        opacity: Math.max(0, (clockHeader.progress - 0.65) / 0.35)
                    }
                }

                Column {
                    id: signIn
                    opacity: Math.max(0, 1 - 3 * lockUI.departure)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.max(32, parent.height * 0.075)
                    spacing: Math.max(8, 12 * screenRoot.sc)

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(54, 68 * screenRoot.sc)
                        height: width
                        radius: width / 2
                        color: "#307f99a9"
                        border.color: "#66ffffff"
                        opacity: 0.65 + 0.35 * screenRoot.reveal

                        ClippingRectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: width / 2
                            color: "transparent"
                            visible: avatar.status === Image.Ready
                            Image {
                                id: avatar
                                anchors.fill: parent
                                source: profile.photo
                                sourceSize: Qt.size(192, 192)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }

                        Item {
                            anchors.centerIn: parent
                            visible: avatar.status !== Image.Ready
                            width: parent.width * 0.44
                            height: width

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width * 0.39
                                height: width
                                radius: width / 2
                                color: screenRoot.textColor
                            }

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: parent.height * 0.48
                                radius: height / 2
                                color: screenRoot.textColor
                            }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Quickshell.env("USER") || Quickshell.env("LOGNAME")
                        color: screenRoot.textColor
                        font.family: "SF Pro"
                        font.pixelSize: Math.max(14, Math.round(17 * screenRoot.sc))
                    }

                    Rectangle {
                        id: pinPill
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(screenRoot.width - 32, Math.max(200, 252 * screenRoot.sc))
                        height: Math.max(36, 44 * screenRoot.sc)
                        radius: height / 2
                        clip: true

                        color: lockUI.failed
                        ? Qt.rgba(0.97, 0.47, 0.56, 0.20)
                        : Qt.rgba(1, 1, 1, 0.12)

                        border.width: Math.max(1, 1.5 * screenRoot.sc)
                        border.color: {
                            if (lockUI.failed) return screenRoot.errorColor;
                            if (lockUI.authenticating) return screenRoot.accent;
                            if (inputField.text.length > 0) return Qt.rgba(1, 1, 1, 0.7);
                            return Qt.rgba(1, 1, 1, 0.30);
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: 2 * screenRoot.sc
                            border.color: Qt.rgba(1, 1, 1, 0.05)
                        }

                        Behavior on color {
                            ColorAnimation { duration: root.reduceMotion ? 0 : 250; easing.type: Easing.OutExpo }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: root.reduceMotion ? 0 : 250; easing.type: Easing.OutExpo }
                        }

                        transform: Translate {
                            id: shakeTranslate
                            x: 0
                        }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation {
                                target: shakeTranslate
                                property: "x"
                                from: 0
                                to: -4 * screenRoot.sc
                                duration: 65
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                target: shakeTranslate
                                property: "x"
                                from: -4 * screenRoot.sc
                                to: 2 * screenRoot.sc
                                duration: 65
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                target: shakeTranslate
                                property: "x"
                                from: 2 * screenRoot.sc
                                to: 0
                                duration: 65
                                easing.type: Easing.InOutSine
                            }
                        }

                        Connections {
                            target: lockUI
                            function onFailedChanged() {
                                if (lockUI.failed && !root.reduceMotion) shakeAnim.restart();
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 60 * screenRoot.sc
                            visible: !inputField.text.length
                            text: lockUI.authenticating ? lockUI.statusText : lockUI.promptText
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            color: screenRoot.subTextColor
                            font.family: "SF Pro"
                            font.pixelSize: Math.max(13, 14 * screenRoot.sc)
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 10 * screenRoot.sc
                            anchors.verticalCenter: parent.verticalCenter
                            visible: lockUI.authenticating
                            text: "progress_activity"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: Math.max(16, 20 * screenRoot.sc)
                            color: screenRoot.accent
                            RotationAnimator on rotation {
                                running: lockUI.authenticating && !root.reduceMotion
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                            }
                        }

                        TextInput {
                            id: inputField
                            anchors.fill: parent
                            anchors.leftMargin: 28 * screenRoot.sc
                            anchors.rightMargin: 28 * screenRoot.sc
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            echoMode: pam.responseRequired && pam.responseVisible ? TextInput.Normal : TextInput.Password
                            readOnly: lockUI.authenticating || lockUI.retryRequired
                            passwordCharacter: "\u2022"
                            color: screenRoot.textColor
                            font.family: "SF Pro"
                            font.pixelSize: Math.max(16, 20 * screenRoot.sc)

                            Component.onCompleted: forceActiveFocus()

                            onActiveFocusChanged: {
                                if (!activeFocus) forceActiveFocus();
                            }

                            onAccepted: {
                                if (text.length > 0 && pam.responseRequired && !lockUI.authenticating) {
                                    lockUI.authenticating = true;
                                    lockUI.statusText = "Authenticating...";
                                    lockUI.failed = false;
                                    const response = text;
                                    text = "";
                                    lockUI.answeredPrompt = true;
                                    pam.respond(response);
                                }
                            }

                            onTextChanged: {
                                if (lockUI.authenticating) return;

                                if (text.length > 0) {
                                    lockUI.failed = false;
                                } else if (!lockUI.failed) {
                                    lockUI.statusText = "Locked";
                                }
                            }

                            Connections {
                                target: lockUI
                                function onPromptRevisionChanged() {
                                    inputField.clear();
                                }
                            }

                            Keys.onPressed: (event) => {
                                if (lockUI.retryRequired && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                    if (!event.isAutoRepeat)
                                        lockUI.retry();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    lockUI.powerMenuOpen = false;
                                    lockUI.disarmPower();
                                    text = "";
                                    lockUI.failed = false;
                                    lockUI.statusText = "Locked";
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                }

                Text {
                    anchors.horizontalCenter: signIn.horizontalCenter
                    anchors.top: signIn.bottom
                    anchors.topMargin: 5
                    visible: lockUI.failed
                    text: lockUI.statusText
                    textFormat: Text.PlainText
                    color: screenRoot.errorColor
                    font.family: "SF Pro"
                    font.pixelSize: Math.max(12, 13 * screenRoot.sc)
                }
            }
        }
    }
}
