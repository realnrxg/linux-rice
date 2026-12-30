pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire

SettingsPage {
    id: root

    title: "Sound"

    property var nodes: Pipewire.nodes.values ?? []
    readonly property var output: Pipewire.defaultAudioSink
    readonly property var input: Pipewire.defaultAudioSource

    readonly property var playbackStreams: nodes.filter(node => node?.type === PwNodeType.AudioOutStream)
    readonly property var appStreams: {
        const groups = new Map();
        for (const node of playbackStreams) {
            if (!node.ready) continue;
            const props = node.properties;
            const key = String(props["application.id"] || props["application.process.binary"]
                || props["application.name"] || node.name || node.id);
            if (!groups.has(key)) groups.set(key, []);
            groups.get(key).push(node);
        }
        return groups;
    }
    readonly property var appKeys: Array.from(appStreams.keys())

    PwObjectTracker {
        objects: root.visible && root.enabled ? [root.output, root.input].filter(Boolean).concat(root.playbackStreams) : []
    }

    component VolumeControls: RowLayout {
        id: controls

        required property var targets
        required property string label
        property bool microphone: false
        readonly property real level: targets.reduce((max, node) => Math.max(max, node?.audio?.volume ?? 0), 0)
        readonly property bool muted: targets.length > 0 && targets.every(node => node?.audio?.muted)

        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 7

        SliderTrack {
            Layout.fillWidth: true
            icon: controls.microphone ? "mic" : "volume_up"
            accentColor: controls.muted ? Theme.border : Theme.accent
            value: controls.level
            Accessible.name: controls.label + " volume"
            onUserChanged: level => {
                for (const node of controls.targets) {
                    if (!node?.audio) continue;
                    node.audio.volume = level;
                    node.audio.muted = false;
                }
            }
        }

        Text {
            font.family: "SF Pro"
            text: Math.round(controls.level * 100) + "%"
            color: Theme.secondary
            font.pixelSize: 10
        }

        Button {
            font.family: "SF Pro"
            id: muteButton

            Layout.preferredWidth: 25
            Layout.preferredHeight: 23
            Accessible.name: (controls.muted ? "Unmute " : "Mute ") + controls.label
            onClicked: {
                const mute = !controls.muted;
                for (const node of controls.targets) {
                    if (node?.audio) node.audio.muted = mute;
                }
            }
            background: Rectangle {
                radius: 6
                color: muteButton.hovered || muteButton.visualFocus ? Theme.selected : Theme.panel
            }
            contentItem: MIcon {
                name: !controls.microphone
                    ? (controls.muted ? "volume_off" : "volume_up")
                    : (controls.muted ? "mic_off" : "mic")
                size: 14
                color: Theme.accent
            }
        }
    }

    Repeater {
        model: [true, false]

        delegate: ColumnLayout {
            id: group

            required property bool modelData
            readonly property bool isOutput: modelData
            readonly property var selected: isOutput ? root.output : root.input
            readonly property var deviceAudio: selected?.audio ?? null
            readonly property var devices: root.nodes.filter(node =>
                node && !node.isStream && node.isSink === isOutput && node.audio
            )

            Layout.fillWidth: true
            spacing: 5

            Text {
                font.family: "SF Pro"
                text: group.isOutput ? "Output" : "Input"
                color: Theme.secondary
                font.pixelSize: 11
                Layout.topMargin: group.isOutput ? 0 : 8
            }

            Repeater {
                model: group.devices

                delegate: SettingsDeviceRow {
                    required property var modelData

                    title: modelData.description || modelData.nickname || modelData.name
                    glyph: group.isOutput ? "speaker" : "mic"
                    selected: group.selected === modelData
                    actionable: !selected
                    onActivate: {
                        if (group.isOutput)
                            Pipewire.preferredDefaultAudioSink = modelData;
                        else
                            Pipewire.preferredDefaultAudioSource = modelData;
                    }
                }
            }

            Text {
                font.family: "SF Pro"
                visible: group.devices.length === 0
                text: group.isOutput ? "No output devices" : "No input devices"
                color: Theme.secondary
                font.pixelSize: 11
            }

            VolumeControls {
                visible: !!group.deviceAudio
                targets: group.deviceAudio ? [group.selected] : []
                label: group.isOutput ? "Output" : "Input"
                microphone: !group.isOutput
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: group.isOutput
                spacing: 5

                Text {
                    Layout.topMargin: 8
                    text: "Playing now"
                    font.family: "SF Pro"
                    font.pixelSize: 11
                    color: Theme.secondary
                }

                Text {
                    visible: root.appKeys.length === 0
                    text: "No apps playing audio"
                    font.family: "SF Pro"
                    font.pixelSize: 11
                    color: Theme.secondary
                }

                Repeater {
                    model: group.isOutput ? root.appKeys : []
                    delegate: ColumnLayout {
                        id: app
                        required property string modelData
                        readonly property var streams: root.appStreams.get(modelData) ?? []
                        readonly property var first: streams[0]
                        readonly property string title: first?.properties?.["application.name"]
                            || first?.nickname || first?.description || first?.name || "Application"
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: app.title
                            font.family: "SF Pro"
                            font.pixelSize: 12
                            color: Theme.text
                            elide: Text.ElideRight
                        }

                        VolumeControls {
                            targets: app.streams
                            label: app.title
                        }
                    }
                }
            }
        }
    }
}
