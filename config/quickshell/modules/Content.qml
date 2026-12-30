pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Hyprland

Item {
    id: root

    property string mode: "idle"
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property bool reduceMotion: false
    property bool playing: false
    property bool canGoPrevious: false
    property bool canTogglePlaying: false
    property bool canGoNext: false
    property real mediaPosition: 0
    property real mediaLength: 0
    property var outputAudio: null
    property string volumeIcon: "volume_up"
    readonly property int volumePercent: outputAudio && !outputAudio.muted ? Math.round(outputAudio.volume * 100) : 0
    property bool forceExpanded: false
    property bool mediaAvailable: false
    property bool timerActive: false
    property int timerRemaining: 0
    property int timerTotal: 0
    property string handleStyle: "bump"
    property bool floatingPill: false
    property real pillProgress: 0
    property string timeText: ""
    property string dateText: ""
    property string fontFamily: "SF Pro"
    readonly property color primaryText: Theme.text
    readonly property color secondaryText: Theme.muted
    readonly property color accent: Theme.text
    readonly property real mediaProgress: mediaLength > 0 ? Math.max(0, Math.min(1, mediaPosition / mediaLength)) : 0

    signal previousRequested
    signal playPauseRequested
    signal nextRequested
    signal handleStyleRequested(string style)
    signal floatingPillRequested(bool value)

    function timerText() {
        const s = Math.max(0, root.timerRemaining);
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = s % 60;

        if (h > 0)
            return String(h) + ":" + (m < 10 ? "0" + m : String(m)) + ":" + (sec < 10 ? "0" + sec : String(sec));
        return String(m) + ":" + (sec < 10 ? "0" + sec : String(sec));
    }

    readonly property real timerFrac: root.timerTotal > 0 ? Math.max(0, Math.min(1, root.timerRemaining / root.timerTotal)) : 1

    Item {
        id: collapsedBumpMedia

        anchors.fill: parent
        opacity: root.mode === "idle" && !root.forceExpanded && root.handleStyle === "bump" ? 1 : 0
        visible: opacity > 0

        Timer {
            id: volumeHold
            interval: 1600
            function showLevel() {
                if (root.mode === "idle" && !root.forceExpanded && root.handleStyle === "bump")
                    restart();
            }
        }

        Connections {
            target: root.outputAudio
            function onVolumesChanged() { volumeHold.showLevel(); }
            function onMutedChanged() { volumeHold.showLevel(); }
        }

        Row {
            anchors.centerIn: parent
            spacing: 5
            opacity: volumeHold.running && root.outputAudio ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 110 } }

            MIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.volumeIcon
                size: 14
                color: root.primaryText
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 38
                height: 3
                radius: 1.5
                color: Theme.border
                Rectangle {
                    width: parent.width * Math.min(100, Math.max(0, root.volumePercent)) / 100
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent

                    Behavior on width {
                        NumberAnimation { duration: root.reduceMotion ? 0 : 80; easing.type: Easing.OutQuad }
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.volumePercent + "%"
                color: root.primaryText
                font.family: root.fontFamily
                font.pixelSize: 12
            }
        }

        Row {
            id: bumpClock

            anchors.centerIn: parent
            spacing: 6
            opacity: volumeHold.running && root.outputAudio ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 110 } }

            Text {
                text: root.timeText
                color: root.primaryText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.family: "SF Pro Display"
                font.pixelSize: 14
            }

            Canvas {
                id: timerBumpCanvas

                width: root.timerActive ? 16 : 0
                height: 16
                visible: root.timerActive
                anchors.verticalCenter: parent.verticalCenter

                onPaint: {
                    const ctx = timerBumpCanvas.getContext("2d");
                    const w = timerBumpCanvas.width;
                    const h = timerBumpCanvas.height;
                    ctx.clearRect(0, 0, w, h);

                    if (!root.timerActive || root.timerTotal <= 0 || w <= 0 || h <= 0)
                        return;

                    const cx = w / 2;
                    const cy = h / 2;
                    const r = Math.max(0, w / 2 - 2);
                    const lw = 2;

                    ctx.lineWidth = lw;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Theme.border;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, 2 * Math.PI);
                    ctx.stroke();

                    if (root.timerFrac > 0.002 && root.timerTotal > 0) {
                        const start = -Math.PI / 2;
                        const end = start + 2 * Math.PI * root.timerFrac;
                        ctx.strokeStyle = Theme.accent;
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, start, end);
                        ctx.stroke();
                    }
                }

                Connections {
                    target: root

                    function onTimerFracChanged() {
                        timerBumpCanvas.requestPaint();
                    }
                }
            }
        }

        Rectangle {
            y: parent.height - 2 - 2 * root.pillProgress
            x: 4 + 10 * root.pillProgress
            width: parent.width - x * 2
            height: 2
            radius: 1
            color: Theme.panel
            opacity: root.mediaAvailable && root.playing ? bumpClock.opacity : 0
            visible: opacity > 0

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * root.mediaProgress
                height: parent.height
                radius: parent.radius
                color: Theme.text

                Behavior on width {
                    NumberAnimation {
                        duration: root.reduceMotion ? 0 : 260
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: root.reduceMotion ? 0 : 160
                easing.type: Easing.OutCubic
            }
        }
    }

    component PillSwitch: Switch {
        id: pillSwitch

        Layout.preferredHeight: 24
        text: qsTr("Pill")
        padding: 0
        checked: root.floatingPill
        Accessible.name: qsTr("Floating pill")
        onToggled: root.floatingPillRequested(checked)

        contentItem: Text {
            rightPadding: 36
            text: pillSwitch.text
            color: pillSwitch.checked ? root.primaryText : Theme.secondary
            font.family: root.fontFamily
            font.pixelSize: 10
            verticalAlignment: Text.AlignVCenter
        }

        indicator: Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 16
            radius: height / 2
            color: pillSwitch.checked ? Theme.text : Theme.raised
            border.width: 1
            border.color: pillSwitch.visualFocus ? Theme.muted : color

            Rectangle {
                x: (parent.width - width - 4) * pillSwitch.visualPosition + 2
                y: 2
                width: 12
                height: width
                radius: width / 2
                color: pillSwitch.checked ? Theme.panel : Theme.secondary
            }
        }
    }

    component TrackCard: RowLayout {
        id: card

        property string trackTitle: ""
        property string trackArtist: ""
        property string trackArt: ""
        readonly property bool matchesTrack: trackTitle === root.title && trackArtist === root.artist && trackArt === root.artUrl
        readonly property bool artworkSettled: !trackArt || cover.status === Image.Ready || cover.status === Image.Error

        spacing: 6
        visible: opacity > 0
        layer.enabled: opacity > 0 && opacity < 1

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Repeater {
                model: [card.trackTitle, card.trackArtist]
                Text {
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    color: index === 0 ? root.primaryText : Theme.secondary
                    font.family: root.fontFamily
                    font.pixelSize: index === 0 ? 13 : 11
                }
            }
        }
        Rectangle {
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            radius: 6
            color: Theme.panel
            Image {
                id: cover
                anchors.fill: parent
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 120 } }
                source: card.trackArt
                sourceSize: Qt.size(64, 64)
                layer.enabled: status === Image.Ready
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: coverMask
                    autoPaddingEnabled: false
                }
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
            }
            Rectangle {
                id: coverMask
                anchors.fill: parent
                radius: parent.radius
                visible: false
                layer.enabled: true
            }
            MIcon { anchors.centerIn: parent; visible: cover.status !== Image.Ready; name: "music_note"; size: 17 }
        }
    }

    Loader {
        anchors.fill: parent
        readonly property bool expanded: root.mode === "media" || (root.mode === "idle" && root.forceExpanded)
        active: expanded || opacity > 0
        opacity: expanded ? 1 : 0
        visible: opacity > 0
        enabled: expanded && opacity === 1
        Behavior on opacity { NumberAnimation { duration: root.reduceMotion ? 0 : 150 } }
        sourceComponent: ExpandedPage {}
    }

    component ExpandedPage: Item {
        ColumnLayout {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: 3
            spacing: 1
            Text {
                text: root.timeText
                color: root.primaryText
                font.family: "SF Pro Display"
                font.pixelSize: 25
                font.weight: Font.DemiBold
            }
            Text {
                text: root.dateText
                color: Theme.secondary
                font.family: root.fontFamily
                font.pixelSize: 11
            }

            PillSwitch { Layout.topMargin: 2 }
        }

        ColumnLayout {
            id: mediaBlock
            readonly property bool available: root.mediaAvailable || root.mode === "media"
            opacity: available ? 1 : 0
            visible: opacity > 0
            enabled: available
            layer.enabled: opacity > 0 && opacity < 1
            Behavior on opacity {
                NumberAnimation { duration: root.reduceMotion ? 0 : 150; easing.type: Easing.OutQuad }
            }
            transform: Translate { id: mediaOffset }
            NumberAnimation {
                id: mediaRise
                target: mediaOffset
                property: "y"
                from: 3
                to: 0
                duration: 150
                easing.type: Easing.OutCubic
            }
            onAvailableChanged: {
                if (available && !root.reduceMotion)
                    mediaRise.restart();
                else
                    mediaRise.stop();
            }
            Connections {
                target: root
                function onReduceMotionChanged() {
                    if (root.reduceMotion) {
                        mediaRise.stop();
                        mediaOffset.y = 0;
                        if (trackFade.running) {
                            trackFade.stop();
                            trackDetails.finishTransition();
                        }
                    }
                }
            }
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 3
            width: Math.min(176, parent.width * 0.47)
            spacing: 1
            Item {
                id: trackDetails

                property TrackCard currentCard: firstCard
                readonly property TrackCard pendingCard: currentCard === firstCard ? secondCard : firstCard
                property bool staging: false
                property real blend: 0

                Layout.fillWidth: true
                Layout.preferredHeight: 32

                function stageTrack() {
                    if (trackFade.running || currentCard.matchesTrack)
                        return;

                    staging = false;
                    pendingCard.trackTitle = root.title;
                    pendingCard.trackArtist = root.artist;
                    pendingCard.trackArt = root.artUrl;
                    staging = true;
                    artGrace.restart();
                    showPendingTrack();
                }

                function showPendingTrack(expired = false) {
                    if (!staging || !pendingCard.matchesTrack || (!expired && !pendingCard.artworkSettled))
                        return;

                    artGrace.stop();
                    staging = false;
                    if (root.reduceMotion || !visible || (!currentCard.trackTitle && !currentCard.trackArtist && !currentCard.trackArt)) {
                        finishTransition();
                    } else {
                        trackFade.start();
                    }
                }

                function finishTransition() {
                    currentCard = pendingCard;
                    blend = 0;
                    Qt.callLater(stageTrack);
                }

                Timer {
                    id: artGrace
                    interval: 300
                    onTriggered: trackDetails.showPendingTrack(true)
                }

                Component.onCompleted: Qt.callLater(stageTrack)

                Connections {
                    target: root
                    function onTitleChanged() { Qt.callLater(trackDetails.stageTrack); }
                    function onArtistChanged() { Qt.callLater(trackDetails.stageTrack); }
                    function onArtUrlChanged() { Qt.callLater(trackDetails.stageTrack); }
                }

                NumberAnimation {
                    id: trackFade
                    target: trackDetails
                    property: "blend"
                    from: 0
                    to: 1
                    duration: 140
                    onFinished: trackDetails.finishTransition()
                }

                TrackCard {
                    id: firstCard
                    anchors.fill: trackDetails
                    opacity: trackDetails.currentCard === firstCard ? 1 - trackDetails.blend : trackDetails.blend
                    onArtworkSettledChanged: trackDetails.showPendingTrack()
                }

                TrackCard {
                    id: secondCard
                    anchors.fill: trackDetails
                    opacity: trackDetails.currentCard === secondCard ? 1 - trackDetails.blend : trackDetails.blend
                    onArtworkSettledChanged: trackDetails.showPendingTrack()
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 18
                Accessible.role: Accessible.ProgressBar
                Accessible.name: "Track position"
                Accessible.description: Math.round(root.mediaProgress * 100) + "%"

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 6
                    width: Math.max(0, parent.width - 12)
                    height: 2
                    color: Theme.border
                    Rectangle {
                        width: parent.width * root.mediaProgress
                        height: parent.height
                        color: Theme.accent
                    }
                }
            }

        }

        ListView {
            id: spaces
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            readonly property int activeId: Hyprland.focusedWorkspace?.id ?? 0
            model: Math.max(6, activeId, ...Hyprland.workspaces.values.map(w => w.id))
            currentIndex: activeId > 0 ? activeId - 1 : -1
            readonly property int slotWidth: 14
            width: 6 * slotWidth
            height: 16
            orientation: ListView.Horizontal
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            highlightMoveDuration: root.reduceMotion ? 0 : 170
            highlightMoveVelocity: -1
            highlight: Item {
                width: spaces.slotWidth
                height: 16
                z: 2
                Rectangle {
                    anchors.centerIn: parent
                    id: activeMark
                    width: 12
                    height: 5
                    Connections {
                        target: spaces
                        function onCurrentIndexChanged() {
                            if (!root.reduceMotion && spaces.visible)
                                stretch.restart();
                        }
                    }
                    SequentialAnimation {
                        id: stretch
                        NumberAnimation { target: activeMark; property: "width"; to: 16; duration: 60; easing.type: Easing.OutQuad }
                        NumberAnimation { target: activeMark; property: "width"; to: 12; duration: 110; easing.type: Easing.OutCubic }
                    }
                    radius: 3
                    color: Theme.accent
                }
            }
            delegate: Item {
                id: desktopSlot
                required property int index
                width: spaces.slotWidth
                height: 16
                Rectangle {
                    anchors.centerIn: parent
                    width: 5
                    height: 5
                    radius: 3
                    color: Theme.border
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const desktop = desktopSlot.index + 1;
                        if (desktop !== spaces.activeId)
                            Hyprland.dispatch(Hyprland.usingLua
                                ? "hl.dsp.focus({ workspace = " + desktop + " })"
                                : "workspace " + desktop);
                    }
                }
            }
        }
    }
}
