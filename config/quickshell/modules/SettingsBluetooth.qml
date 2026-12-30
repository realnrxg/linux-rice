pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Bluetooth

SettingsPage {
    id: root

    title: "Bluetooth"

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: adapter?.devices?.values ?? []

    tools: Switch {
        checked: root.adapter?.enabled ?? false
        enabled: !!root.adapter
        Accessible.name: "Bluetooth"
        onToggled: {
            if (root.adapter)
                root.adapter.enabled = checked;
        }
    }

    Binding {
        target: root.adapter
        property: "discovering"
        value: true
        when: root.visible && root.enabled && (root.adapter?.enabled ?? false)
    }

    Text {
        font.family: "SF Pro"
        visible: !root.adapter || !root.adapter.enabled
        text: root.adapter ? "Bluetooth is off" : "No Bluetooth adapter"
        color: Theme.secondary
        font.pixelSize: 12
    }

    Repeater {
        model: root.adapter?.enabled ? [true, false] : []

        delegate: ColumnLayout {
            id: group

            required property bool modelData
            readonly property bool saved: modelData
            readonly property var entries: root.devices.filter(device =>
                device && !device.blocked && (group.saved === (device.paired || device.bonded || device.connected))
            )

            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: group.saved ? 0 : 8

                Text {
                    font.family: "SF Pro"
                    Layout.fillWidth: true
                    text: group.saved ? "Saved" : "Nearby"
                    color: Theme.secondary
                    font.pixelSize: 11
                }

                Text {
                    font.family: "SF Pro"
                    visible: !group.saved && (root.adapter?.discovering ?? false)
                    text: "Scanning…"
                    color: Theme.accent
                    font.pixelSize: 10
                }
            }

            Repeater {
                model: group.entries

                delegate: SettingsDeviceRow {
                    required property var modelData

                    readonly property bool busy: modelData.pairing
                        || modelData.state === BluetoothDeviceState.Connecting
                        || modelData.state === BluetoothDeviceState.Disconnecting

                    title: modelData.name || modelData.address
                    detail: modelData.connected
                        ? (modelData.batteryAvailable ? "Connected · " + Math.round(modelData.battery * 100) + "%" : "Connected")
                        : busy ? "Working…" : group.saved ? "Saved" : "Nearby"
                    glyph: "bluetooth"
                    selected: modelData.connected
                    actionable: !busy
                    action: modelData.connected ? "Disconnect" : group.saved ? "Connect" : "Pair"
                    onActivate: {
                        if (modelData.connected)
                            modelData.disconnect();
                        else if (group.saved)
                            modelData.connect();
                        else
                            modelData.pair();
                    }
                }
            }

            Text {
                font.family: "SF Pro"
                visible: group.entries.length === 0
                text: group.saved ? "No saved devices" : "Put a device in pairing mode"
                color: Theme.secondary
                font.pixelSize: 11
            }
        }
    }
}
