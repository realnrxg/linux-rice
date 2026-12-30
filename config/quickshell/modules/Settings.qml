pragma ComponentBehavior: Bound
import QtQuick
import QtCore as Core
import Quickshell.Io
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower


Item {
    id: root

    readonly property bool photoChooserOpen: photoDialog.running

    Core.Settings {
        id: profile
        location: "file://" + Quickshell.statePath("profile.ini")
        property url photo
    }

    Process {
        id: photoDialog
        command: ["python3", "-I", Quickshell.shellPath("modules/choose_profile_photo.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                const uri = text.trim();
                if (uri.startsWith("file://")) {
                    profile.photo = uri;
                    profile.sync();
                }
            }
        }
    }

    component PhotoButton: Button {
        id: button
        padding: 6
        font.family: "SF Pro"
        contentItem: Text {
            text: button.text
            font: button.font
            color: Theme.accent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: height / 2
            color: button.down ? Theme.selected : button.hovered ? Theme.selected : "transparent"
            border.width: button.visualFocus ? 1 : 0
            border.color: root.accent
        }
    }

    required property bool dnd
    required property bool reduceMotion
    required property var notifications

    signal dndToggleRequested(bool value)
    signal reduceMotionToggleRequested(bool value)
    signal closeRequested()

    readonly property color tileColor: Theme.panel
    readonly property color tileBorder: Theme.raised
    readonly property color accent: Theme.accent
    readonly property color textColor: Theme.text
    readonly property color detailColor: Theme.secondary

    required property var audioNode
    required property string audioIcon
    readonly property int audioPercent: Math.round((audioNode?.volume ?? 0) * 100)
    readonly property bool busy: photoDialog.running || displayPage.finishing

    readonly property var connectedWifi: {
        for (const device of Networking.devices.values ?? []) {
            if (device?.type === DeviceType.Wifi) {
                const connected = (device.networks?.values ?? []).find(network => network?.connected);
                if (connected)
                    return connected;
            }
        }
        return null;
    }
    readonly property var bluetoothAdapter: Bluetooth.defaultAdapter
    readonly property int btConnected: (bluetoothAdapter?.devices?.values ?? []).filter(device => device?.connected).length

    readonly property var battery: UPower.displayDevice
    readonly property bool batteryVisible: root.battery ? (root.battery.isPresent || false) : false


    readonly property var brightnessReading: brightnessService.reading(brightnessService.primary)
    readonly property bool brightnessVisible: !!root.brightnessReading
    readonly property int devicePercent: root.brightnessReading?.percent ?? 0

    required property var brightnessService
    readonly property string brightnessView: detailPage === "display" ? "display" : detailPage === "" ? "overview" : ""

    property string detailPage: ""
    property string shownPage: ""
    property var outgoingPage: null
    property real pageReveal: 1
    readonly property real pageOffset: root.reduceMotion ? 0 : (root.detailPage ? 8 : -8) * (1 - root.pageReveal)

    onDetailPageChanged: {
        const previous = root.shownPage;
        const reversing = root.outgoingPage === root.detailPage;
        root.shownPage = root.detailPage;
        pageEntry.stop();
        if (!root.enabled || !root.visible) {
            root.finishPageEntry();
            return;
        }

        root.outgoingPage = previous;
        root.pageReveal = reversing ? 1 - root.pageReveal : 0;
        pageEntry.from = root.pageReveal;
        pageEntry.start();
    }

    onReduceMotionChanged: {
        if (root.reduceMotion && pageEntry.running) {
            pageEntry.stop();
            root.finishPageEntry();
        }
    }

    function finishPageEntry() {
        root.pageReveal = 1;
        root.outgoingPage = null;
    }

    function pageVisible(page) {
        return root.detailPage === page || root.outgoingPage === page;
    }

    function pageOpacity(page) {
        return root.detailPage === page ? root.pageReveal : 1 - root.pageReveal;
    }

    function pagePosition(page) {
        if (root.detailPage === page)
            return root.pageOffset;
        return root.reduceMotion ? 0 : (root.detailPage ? -8 : 8) * root.pageReveal;
    }

    NumberAnimation {
        id: pageEntry
        target: root
        property: "pageReveal"
        from: 0
        to: 1
        duration: root.reduceMotion ? 70 : 160
        easing.type: Easing.OutCubic
        onFinished: root.finishPageEntry()
    }

    readonly property var detailView: {
        switch (detailPage) {
        case "sound": return soundPage.item;
        case "display": return displayPage.item;
        case "bluetooth": return bluetoothPage.item;
        case "wifi": return wifiPage.item;
        default: return null;
        }
    }

    implicitHeight: detailView ? detailView.implicitHeight : menu.implicitHeight
    implicitWidth: 380

    function hasScrollableControlAt(position) {
        if (root.detailView)
            return true;
        return [soundSlider, brightnessSlider, notificationHistory].some(control =>
            control.visible && control.enabled && control.contains(control.mapFromItem(root, position))
        );
    }

    function goBack() {
        if (!root.detailView)
            return false;
        root.detailPage = "";
        return true;
    }

    onEnabledChanged: {
        if (!enabled) {
            detailPage = "";
            pageEntry.stop();
            root.finishPageEntry();
        }
    }

    Keys.onEscapePressed: {
        if (!root.goBack())
            root.closeRequested();
    }

    function wifiIcon() {
        if (!Networking.wifiHardwareEnabled || !Networking.wifiEnabled)
            return "wifi_off";
        return "wifi";
    }

    function wifiDetail() {
        if (!Networking.wifiHardwareEnabled)
            return "No wifi device";
        if (!Networking.wifiEnabled)
            return "Off";
        return root.connectedWifi ? root.connectedWifi.name + " · " + Math.round(root.connectedWifi.signalStrength * 100) + "%" : "On";
    }

    function setWifiEnabled(value) {
        if (Networking.wifiHardwareEnabled)
            Networking.wifiEnabled = value;
    }

    function bluetoothIcon() {
        if (!root.bluetoothAdapter)
            return "bluetooth_disabled";
        if (root.bluetoothAdapter.enabled)
            return "bluetooth_connected";
        return "bluetooth";
    }

    function bluetoothDetail() {
        if (!root.bluetoothAdapter)
            return "No adapter";
        if (!bluetoothAdapter.enabled)
            return "Off";
        return root.btConnected > 0 ? "On \u00b7 " + root.btConnected + " connected" : "On";
    }

    function setBluetoothEnabled(value) {
        if (root.bluetoothAdapter)
            bluetoothAdapter.enabled = value;
    }

    function batteryStateText() {
        if (!root.battery)
            return "";
        switch (root.battery.state) {
        case UPowerDeviceState.Charging:
            return "Charging";
        case UPowerDeviceState.FullyCharged:
            return "Fully Charged";
        case UPowerDeviceState.Discharging:
            return "Discharging";
        default:
            return "Battery";
        }
    }

    component SettingTile: AbstractButton {
        id: tile

        required property string detail
        required property string glyph
        required property bool settingEnabled
        property bool detailAvailable: false
        signal switchRequested(bool value)
        signal detailRequested()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 50
        padding: 7
        Accessible.role: Accessible.CheckBox
        Accessible.checkable: true
        Accessible.checked: settingEnabled
        Accessible.description: detail
        onClicked: switchRequested(!settingEnabled)
        ToolTip.text: "Right-click for details"
        ToolTip.delay: 500
        ToolTip.visible: tile.detailAvailable && tile.hovered

        Keys.onPressed: event => {
            if (tile.detailAvailable && (event.key === Qt.Key_Menu
                || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)))) {
                tile.detailRequested();
                event.accepted = true;
            }
        }

        background: Rectangle {
            radius: height / 2
            color: tile.hovered ? Theme.raised : root.tileColor
            border.width: 1
            border.color: tile.visualFocus ? root.accent : root.tileBorder
        }

        contentItem: RowLayout {
            spacing: 9

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: width
                radius: width / 2
                color: tile.settingEnabled ? root.accent : Theme.raised

                MIcon {
                    anchors.fill: parent
                    name: tile.glyph
                    size: 17
                    color: tile.settingEnabled ? Theme.onAccent : Theme.text
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    font.family: "SF Pro"
                    Layout.fillWidth: true
                    text: tile.text
                    color: root.textColor
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                Text {
                    font.family: "SF Pro"
                    Layout.fillWidth: true
                    text: tile.detail
                    color: root.detailColor
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            enabled: tile.detailAvailable
            acceptedButtons: Qt.RightButton
            onTapped: tile.detailRequested()
        }
    }

    component Card: Rectangle {
        Layout.fillWidth: true
        radius: 16
        color: root.tileColor
        border.width: 1
        border.color: root.tileBorder
    }

    component CardLabel: Text {
        font.family: "SF Pro"
        color: root.textColor
        font.pixelSize: 11
    }

    component LevelLabel: CardLabel {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        color: root.detailColor
    }

    component DetailButton: Button {
        font.family: "SF Pro"
        id: detailButton

        Layout.preferredWidth: 24
        Layout.preferredHeight: 19
        padding: 0

        background: Rectangle {
            radius: height / 2
            color: detailButton.hovered || detailButton.visualFocus ? Theme.selected : Theme.raised
        }

        contentItem: MIcon {
            name: "chevron_right"
            size: 15
            color: detailButton.hovered || detailButton.visualFocus ? Theme.accent : root.detailColor
        }
    }

    ColumnLayout {
        id: menu

        width: parent.width
        x: root.pagePosition("")
        opacity: root.pageOpacity("")
        visible: root.pageVisible("")
        enabled: root.detailPage === ""
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            SettingTile {
                text: "Wi-Fi"
                detail: root.wifiDetail()
                glyph: root.wifiIcon()
                settingEnabled: Networking.wifiHardwareEnabled && Networking.wifiEnabled
                enabled: Networking.wifiHardwareEnabled
                detailAvailable: enabled
                onDetailRequested: root.detailPage = "wifi"
                onSwitchRequested: value => root.setWifiEnabled(value)
            }

            SettingTile {
                text: "Do Not Disturb"
                detail: root.dnd ? "On" : "Off"
                glyph: root.dnd ? "do_not_disturb_on" : "notifications_off"
                settingEnabled: root.dnd
                onSwitchRequested: value => root.dndToggleRequested(value)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            SettingTile {
                text: "Bluetooth"
                detail: root.bluetoothDetail()
                glyph: root.bluetoothIcon()
                settingEnabled: root.bluetoothAdapter?.enabled ?? false
                enabled: !!root.bluetoothAdapter
                detailAvailable: enabled
                onDetailRequested: root.detailPage = "bluetooth"
                onSwitchRequested: value => root.setBluetoothEnabled(value)
            }

            SettingTile {
                text: "Reduce motion"
                detail: root.reduceMotion ? "On" : "Off"
                glyph: "animation"
                settingEnabled: root.reduceMotion
                onSwitchRequested: value => root.reduceMotionToggleRequested(value)
            }
        }

        Card {
            Layout.preferredHeight: 52

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 7
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    CardLabel {
                        text: "Sound"
                    }

                    LevelLabel {
                        text: root.audioNode ? root.audioPercent + "%" : "No audio device"
                    }

                    AbstractButton {
                        id: muteButton

                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 15
                        enabled: !!root.audioNode
                        Accessible.name: root.audioNode?.muted ? "Unmute sound" : "Mute sound"
                        onClicked: root.audioNode.muted = !root.audioNode.muted
                        contentItem: MIcon {
                            name: root.audioIcon
                            size: 13
                            color: muteButton.hovered || muteButton.visualFocus ? root.accent : root.detailColor
                        }
                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }

                    DetailButton {
                        Accessible.name: "Sound details"
                        onClicked: root.detailPage = "sound"
                    }
                }

                SliderTrack {
                    id: soundSlider

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    icon: root.audioIcon
                    accentColor: root.audioNode?.muted ? Theme.border : root.accent
                    value: Number(root.audioNode?.volume) || 0
                    enabled: !!root.audioNode
                    Accessible.name: "Volume"
                    onUserChanged: newValue => {
                        if (root.audioNode) {
                            root.audioNode.volume = newValue;
                            root.audioNode.muted = false;
                        }
                    }
                }
            }
        }

        Card {
            Layout.preferredHeight: 52

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 7
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true

                    CardLabel {
                        text: "Display"
                    }

                    LevelLabel {
                        id: brightnessPct

                        visible: root.brightnessVisible
                        text: root.devicePercent + "%"
                    }

                    Item {
                        Layout.fillWidth: true
                        visible: !root.brightnessVisible
                    }

                    DetailButton {
                        Accessible.name: "Display details"
                        onClicked: root.detailPage = "display"
                    }
                }

                SliderTrack {
                    id: brightnessSlider

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.brightnessVisible
                    icon: "brightness_high"
                    accentColor: root.accent
                    value: root.devicePercent / 100
                    Accessible.name: "Brightness"
                    onUserChanged: newValue => brightnessService.setLevel(brightnessService.primary, newValue * 100)
                }
            }
        }

        Card {
            visible: root.batteryVisible
            Layout.preferredHeight: 37

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                MIcon {
                    name: root.battery?.state === UPowerDeviceState.Charging ? "battery_charging_full" : "battery_full"
                    size: 15
                    color: root.accent
                }

                CardLabel {
                    text: "Battery"
                }

                LevelLabel {
                    text: Math.round((root.battery?.percentage ?? 0) * 100) + "% · " + root.batteryStateText()
                }
            }
        }

        Card {
            Layout.preferredHeight: 40
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                MIcon { name: "account_circle"; size: 18; color: root.accent }
                CardLabel { Layout.fillWidth: true; text: "Lock screen photo" }
                PhotoButton {
                    text: profile.photo.toString() ? "Change…" : "Choose…"
                    onClicked: photoDialog.running = true
                }
                PhotoButton {
                    visible: profile.photo.toString() !== ""
                    text: "Reset"
                    onClicked: {
                        profile.photo = "";
                        profile.sync();
                    }
                }
            }
        }

        Card {
            Layout.preferredHeight: notificationHistory.implicitHeight

            NotificationList {
                id: notificationHistory

                anchors.fill: parent
                store: root.notifications
                accent: root.accent
                textColor: root.textColor
                detailColor: root.detailColor
                reduceMotion: root.reduceMotion
            }
        }
    }

    Loader {
        id: soundPage

        active: visible
        width: parent.width
        x: root.pagePosition("sound")
        opacity: root.pageOpacity("sound")
        visible: root.pageVisible("sound")
        enabled: root.detailPage === "sound"
        sourceComponent: SettingsSound {
            onBackRequested: root.goBack()
        }
    }

    Loader {
        id: displayPage

        property bool finishing: false
        active: visible || finishing
        width: parent.width
        x: root.pagePosition("display")
        opacity: root.pageOpacity("display")
        visible: root.pageVisible("display")
        enabled: root.detailPage === "display"
        sourceComponent: SettingsDisplay {
            onBusyChanged: displayPage.finishing = busy
            brightness: brightnessService
            reduceMotion: root.reduceMotion
            onBackRequested: root.goBack()
        }
    }

    Loader {
        id: bluetoothPage

        active: visible
        width: parent.width
        x: root.pagePosition("bluetooth")
        opacity: root.pageOpacity("bluetooth")
        visible: root.pageVisible("bluetooth")
        enabled: root.detailPage === "bluetooth"
        sourceComponent: SettingsBluetooth {
            onBackRequested: root.goBack()
        }
    }

    Loader {
        id: wifiPage

        active: visible
        width: parent.width
        x: root.pagePosition("wifi")
        opacity: root.pageOpacity("wifi")
        visible: root.pageVisible("wifi")
        enabled: root.detailPage === "wifi"
        sourceComponent: SettingsWifi {
            onBackRequested: root.goBack()
        }
    }
}
