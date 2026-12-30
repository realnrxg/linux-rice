pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Networking

SettingsPage {
    id: root

    title: "Wi-Fi"

    readonly property var devices: (Networking.devices.values ?? []).filter(device => device?.type === DeviceType.Wifi)
    readonly property var networks: {
        const entries = [];
        for (const device of root.devices) {
            for (const network of device.networks?.values ?? []) {
                if (network?.name)
                    entries.push(network);
            }
        }
        return entries.sort((left, right) => Number(right.connected) - Number(left.connected)
            || Number(right.known) - Number(left.known)
            || (right.signalStrength ?? 0) - (left.signalStrength ?? 0));
    }
    property var attemptedNetwork: null
    property bool enteringPassword: false
    property string errorText: ""
    readonly property bool active: root.visible && root.enabled

    function usesPassphrase(network) {
        const security = network.security;
        return security === WifiSecurityType.WpaPsk || security === WifiSecurityType.Wpa2Psk
            || security === WifiSecurityType.Sae;
    }

    function canConnect(network) {
        return network.connected || network.known || usesPassphrase(network)
            || network.security === WifiSecurityType.Open || network.security === WifiSecurityType.Owe;
    }

    function securityLabel(network) {
        switch (network.security) {
        case WifiSecurityType.Open: return "Open";
        case WifiSecurityType.Owe: return "Enhanced Open";
        case WifiSecurityType.Sae: return "WPA3";
        case WifiSecurityType.Wpa2Psk: return "WPA2";
        case WifiSecurityType.WpaPsk: return "WPA";
        default: return "Secured";
        }
    }

    function act(network) {
        root.errorText = "";
        password.clear();
        root.attemptedNetwork = network;
        root.enteringPassword = false;
        if (network.connected) {
            network.disconnect();
        } else if (network.known || !root.usesPassphrase(network)) {
            network.connect();
        } else {
            root.enteringPassword = true;
            password.forceActiveFocus();
        }
    }

    function submit() {
        if (root.attemptedNetwork && root.enteringPassword && password.length > 0) {
            root.attemptedNetwork.connectWithPsk(password.text);
            password.clear();
            root.enteringPassword = false;
        }
    }

    onActiveChanged: {
        if (!root.active) {
            password.clear();
            enteringPassword = false;
            attemptedNetwork = null;
            errorText = "";
        }
    }

    tools: Switch {
        checked: Networking.wifiEnabled
        enabled: Networking.wifiHardwareEnabled
        Accessible.name: "Wi-Fi"
        onToggled: Networking.wifiEnabled = checked
    }

    Repeater {
        model: root.devices

        delegate: Item {
            id: deviceEntry

            required property var modelData
            visible: false
            Binding {
                target: deviceEntry.modelData
                property: "scannerEnabled"
                value: true
                when: root.active && Networking.wifiEnabled
            }
        }
    }

    Connections {
        target: root.attemptedNetwork

        function onConnectionFailed(reason) {
            if (reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout) {
                root.errorText = "Authentication failed";
                root.enteringPassword = root.usesPassphrase(root.attemptedNetwork);
            } else {
                root.errorText = "Couldn’t connect to " + root.attemptedNetwork.name;
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: Networking.wifiEnabled && root.devices.length > 0

        Text {
            font.family: "SF Pro"
            Layout.fillWidth: true
            text: "Networks"
            color: Theme.secondary
            font.pixelSize: 11
        }

        Text {
            font.family: "SF Pro"
            text: "Scanning…"
            color: Theme.accent
            font.pixelSize: 10
        }
    }

    Text {
        font.family: "SF Pro"
        visible: !Networking.wifiEnabled || root.networks.length === 0
        text: !Networking.wifiHardwareEnabled ? "No Wi-Fi adapter"
            : !Networking.wifiEnabled ? "Wi-Fi is off" : "Looking for networks…"
        color: Theme.secondary
        font.pixelSize: 12
    }

    Text {
        font.family: "SF Pro"
        Layout.fillWidth: true
        visible: root.errorText !== "" && Networking.wifiEnabled
        text: root.errorText
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.error
        font.pixelSize: 11
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.enteringPassword && Networking.wifiEnabled && !!root.attemptedNetwork
        spacing: 6

        Text {
            font.family: "SF Pro"
            Layout.fillWidth: true
            text: "Password for " + (root.attemptedNetwork?.name ?? "")
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: 12
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true

            TextField {
                font.family: "SF Pro"
                id: password

                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: "Password"
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                Accessible.name: "Wi-Fi password"
                color: Theme.text
                placeholderTextColor: Theme.secondary
                background: Rectangle {
                    color: Theme.panel
                    radius: 6
                    border.color: password.activeFocus ? Theme.accent : Theme.border
                }
                onAccepted: root.submit()
            }

            Button {
                font.family: "SF Pro"
                text: "Join"
                Layout.preferredWidth: 68
                Layout.preferredHeight: password.implicitHeight
                enabled: password.length > 0
                highlighted: true
                onClicked: root.submit()
            }
        }
    }

    Repeater {
        model: Networking.wifiEnabled ? root.networks : []

        delegate: SettingsDeviceRow {
            required property var modelData
            readonly property bool supported: root.canConnect(modelData)

            title: modelData.name
            detail: (modelData.connected ? "Connected · " : modelData.known ? "Saved · " : "")
                + root.securityLabel(modelData) + " · " + Math.round((modelData.signalStrength ?? 0) * 100) + "%"
            glyph: "wifi"
            selected: modelData.connected
            actionable: supported && !modelData.stateChanging
            action: modelData.stateChanging ? "Connecting…" : modelData.connected ? "Disconnect"
                : !supported ? "Setup required" : modelData.known ? "Connect" : "Join"
            onActivate: root.act(modelData)
        }
    }
}
