pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Services.Pipewire

Item {
    id: root

    property string mode: "idle"
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property bool playing: false
    property bool canGoPrevious: false
    property bool canTogglePlaying: false
    property bool canGoNext: false
    property real mediaPosition: 0
    property real mediaLength: 0
    property bool forceExpanded: false
    required property real targetWidth
    required property real targetHeight
    required property real targetY
    property string quickMenuPage: "tray"
    property int quickMenuDirection: 1
    property bool reduceMotion: false
    property bool floatingPill: false
    property real pillTopGap: 10
    readonly property real pillProgress: pillMorph.value
    property var notifStore: null
    property bool mediaAvailable: false
    property bool timerActive: false
    property int timerRemaining: 0
    property int timerTotal: 0
    property bool timerRunning: false
    property date calendarDate: new Date()
    property string handleStyle: "bump"
    property string timeText: ""
    property string dateText: ""
    property string fontFamily: "SF Pro"
    property string screenshotPath: ""
    property string screenshotSavedPath: ""
    property bool screenshotSaving: false
    property string screenshotError: ""
    property int screenshotMsLeft: 0
    property int screenshotMsTotal: 5000
    readonly property bool expanded: mode !== "idle" || forceExpanded
    readonly property bool photoChooserOpen: settingsContent.item?.photoChooserOpen ?? false
    readonly property bool wallpaperChooserOpen: wallpaperPanel.item?.folderChooserOpen ?? false
    readonly property bool sniMenuOpen: trayContent.item?.sniMenuOpen ?? false
    readonly property real bottomRadius: Math.max(1, Math.min(height / 2, expanded ? Math.min(height * 0.28, 24) : Math.min(height * 0.42, 8)))
    readonly property real flareRadius: Math.max(1, root.expanded ? Math.min(root.height * 0.14, 16) : Math.min(root.height * 0.4, 10))
    readonly property color surfaceColor: !expanded && handleStyle === "strip" ? Theme.panel : Theme.background
    readonly property real bezierK: 0.55228475

    signal previousRequested
    signal playPauseRequested
    signal nextRequested
    signal handleStyleRequested(string style)
    signal floatingPillRequested(bool value)
    signal reduceMotionRequested(bool value)
    signal trayCloseRequested
    signal launcherCloseRequested
    signal launcherMenuRequested(string page)
    signal wallpaperCloseRequested
    signal fastfetchCloseRequested
    signal shelfCloseRequested
    signal themePickerCloseRequested
    signal screenshotSaveRequested
    signal screenshotOpenFolderRequested
    signal screenshotCopyAgainRequested
    signal screenshotDiscardRequested
    signal setTotalRequested(int seconds)
    signal adjustRequested(int deltaSeconds)
    signal startPauseRequested
    signal stopRequested
    signal resetRequested

    readonly property real launcherHeight: launcherPanel.item?.implicitHeight ?? 0
    readonly property real themePickerHeight: themePicker.item?.implicitHeight ?? 0
    readonly property real screenshotHeight: screenshotPanel.item?.implicitHeight ?? 0
    readonly property real trayHeight: trayContent.item?.implicitHeight ?? 0
    readonly property real sessionHeight: sessionContent.item?.implicitHeight ?? 0
    readonly property real settingsWidth: (settingsContent.item?.implicitWidth ?? 380) + 20
    readonly property real settingsHeight: settingsContent.item?.implicitHeight ?? 0
    readonly property real timerHeight: timerContent.item?.implicitHeight ?? 0
    readonly property real calendarHeight: calendarContent.item?.implicitHeight ?? 0
    readonly property real weatherHeight: weatherContent.item?.implicitHeight ?? 0

    function settingsHandlesWheel(position) {
        const page = settingsContent.item;
        return page ? page.hasScrollableControlAt(page.mapFromItem(root, position)) : false;
    }

    function moveSessionSelection(direction) {
        return sessionContent.item?.moveSelection(direction) ?? false;
    }

    function closeSettingsDetail() {
        return settingsContent.item?.enabled && settingsContent.item.goBack();
    }

    component PanelLoader: Loader {
        id: loader

        required property bool shown
        property bool finishing: false
        property bool mounted: false
        z: 10
        focus: shown
        active: shown || mounted
        onShownChanged: if (shown) mounted = true
        property Timer releaseTimer: Timer {
            interval: 200
            running: loader.mounted && !loader.shown && !loader.finishing
            onTriggered: loader.mounted = false
        }
    }

    SettingsBrightness {
        id: brightnessServiceController
        view: settingsContent.shown && settingsContent.item
            ? settingsContent.item.brightnessView : ""
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioNode: audioSink?.audio ?? null
    readonly property int audioPercent: Math.round((audioNode?.volume ?? 0) * 100)
    readonly property string audioIcon: !audioNode || audioNode.muted ? "volume_off"
        : audioPercent < 2 ? "volume_mute" : audioPercent < 50 ? "volume_down" : "volume_up"
    PwObjectTracker { objects: root.audioSink ? [root.audioSink] : [] }

    component PageSlide: Translate {
        id: pageSlide

        required property string page
        readonly property bool active: root.mode === "tray" && root.quickMenuPage === page
        readonly property bool reduceMotion: root.reduceMotion

        onActiveChanged: {
            if (pageSlide.reduceMotion)
                return;
            const interrupted = slide.running;
            slide.stop();
            if (pageSlide.active && !interrupted)
                pageSlide.x = root.quickMenuDirection * 8;
            slide.to = pageSlide.active ? 0 : -root.quickMenuDirection * 8;
            slide.start();
        }

        onReduceMotionChanged: {
            if (pageSlide.reduceMotion) {
                slide.stop();
                pageSlide.x = 0;
            }
        }

        property NumberAnimation motion: NumberAnimation {
            id: slide
            target: pageSlide
            property: "x"
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    component ResizeMotion: NumberAnimation {
        id: resize

        required property real destination
        property int morphDuration: 0
        property real value: 0
        property bool ready: false
        readonly property bool reduceMotion: root.reduceMotion

        target: resize
        property: "value"
        easing.overshoot: 0.4

        onDestinationChanged: {
            if (!resize.ready)
                return;

            resize.stop();
            if (resize.reduceMotion) {
                resize.value = resize.destination;
                return;
            }

            const expanding = resize.destination > resize.value;
            resize.from = resize.value;
            resize.to = resize.destination;
            resize.duration = resize.morphDuration || (expanding ? 280 : 180);
            resize.easing.type = resize.morphDuration ? Easing.InOutCubic : (expanding ? Easing.OutBack : Easing.OutCubic);
            resize.start();
        }

        onReduceMotionChanged: {
            if (resize.reduceMotion) {
                resize.stop();
                resize.value = resize.destination;
            }
        }

        Component.onCompleted: {
            resize.value = resize.destination;
            resize.ready = true;
        }
    }

    width: resizeWidth.value
    height: resizeHeight.value
    y: resizeY.value + root.pillTopGap * root.pillProgress
    transformOrigin: Item.Top



    Shape {
        id: islandSilhouette

        readonly property real floatingRadius: root.expanded
            ? Math.min(root.width / 2, root.height * 0.25, 24)
            : Math.min(root.width, root.height) / 2
        readonly property real topRadius: root.flareRadius + (floatingRadius - root.flareRadius) * root.pillProgress
        readonly property real lowerRadius: root.bottomRadius + (floatingRadius - root.bottomRadius) * root.pillProgress
        readonly property real topInset: -root.flareRadius + (floatingRadius + root.flareRadius) * root.pillProgress
        readonly property real leftSide: Math.max(0, -topInset)
        readonly property real rightSide: leftSide + root.width

        x: -leftSide
        width: root.width + leftSide * 2
        height: root.height
        antialiasing: true

        ShapePath {
            fillColor: root.surfaceColor
            strokeColor: "transparent"
            joinStyle: ShapePath.RoundJoin

            startX: islandSilhouette.leftSide + islandSilhouette.topInset
            startY: 0

            PathLine {
                x: islandSilhouette.rightSide - islandSilhouette.topInset
                y: 0
            }

            PathCubic {
                x: islandSilhouette.rightSide
                y: islandSilhouette.topRadius
                control1X: islandSilhouette.rightSide - islandSilhouette.topInset * (1 - root.bezierK)
                control1Y: 0
                control2X: islandSilhouette.rightSide
                control2Y: islandSilhouette.topRadius * (1 - root.bezierK)
            }

            PathLine {
                x: islandSilhouette.rightSide
                y: root.height - islandSilhouette.lowerRadius
            }

            PathCubic {
                x: islandSilhouette.rightSide - islandSilhouette.lowerRadius
                y: root.height
                control1X: islandSilhouette.rightSide
                control1Y: root.height - islandSilhouette.lowerRadius * (1 - root.bezierK)
                control2X: islandSilhouette.rightSide - islandSilhouette.lowerRadius * (1 - root.bezierK)
                control2Y: root.height
            }

            PathLine {
                x: islandSilhouette.leftSide + islandSilhouette.lowerRadius
                y: root.height
            }

            PathCubic {
                x: islandSilhouette.leftSide
                y: root.height - islandSilhouette.lowerRadius
                control1X: islandSilhouette.leftSide + islandSilhouette.lowerRadius * (1 - root.bezierK)
                control1Y: root.height
                control2X: islandSilhouette.leftSide
                control2Y: root.height - islandSilhouette.lowerRadius * (1 - root.bezierK)
            }

            PathLine {
                x: islandSilhouette.leftSide
                y: islandSilhouette.topRadius
            }

            PathCubic {
                x: islandSilhouette.leftSide + islandSilhouette.topInset
                y: 0
                control1X: islandSilhouette.leftSide
                control1Y: islandSilhouette.topRadius * (1 - root.bezierK)
                control2X: islandSilhouette.leftSide + islandSilhouette.topInset * (1 - root.bezierK)
                control2Y: 0
            }
        }
    }

    Item {
        id: bodyShape

        anchors.fill: parent
        clip: true

        Content {
            reduceMotion: root.reduceMotion
            z: 10
            anchors.fill: parent
            anchors.margins: root.expanded ? (root.mode === "media" ? 10 : 12) : 0
            opacity: root.mode === "shelf" || root.mode === "launcher" || root.mode === "wallpaper" || root.mode === "fastfetch" || root.mode === "theme" || root.mode === "screenshot" ? 0 : 1
            visible: opacity > 0
            mode: root.mode
            handleStyle: root.handleStyle
            forceExpanded: root.forceExpanded
            floatingPill: root.floatingPill
            pillProgress: root.pillProgress
            outputAudio: root.audioNode
            volumeIcon: root.audioIcon
                title: root.title
                artist: root.artist
                artUrl: root.artUrl
                playing: root.playing
                canGoPrevious: root.canGoPrevious
                canTogglePlaying: root.canTogglePlaying
                canGoNext: root.canGoNext
                mediaPosition: root.mediaPosition
                mediaLength: root.mediaLength
                mediaAvailable: root.mediaAvailable
                timerActive: root.timerActive
                timerRemaining: root.timerRemaining
                timerTotal: root.timerTotal
                fontFamily: root.fontFamily
                timeText: root.timeText
                dateText: root.dateText
                onPreviousRequested: root.previousRequested()
                onPlayPauseRequested: root.playPauseRequested()
                onNextRequested: root.nextRequested()
                onHandleStyleRequested: style => root.handleStyleRequested(style)
                onFloatingPillRequested: value => root.floatingPillRequested(value)
        }

        PanelLoader {
            id: trayContent
            shown: root.mode === "tray" && root.quickMenuPage === "tray"
            anchors.fill: parent
            anchors.margins: 10
            transform: PageSlide {
                id: traySlide
                page: "tray"
            }
            opacity: traySlide.active ? 1 : 0
            visible: opacity > 0
            enabled: traySlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: Tray {
                fontFamily: root.fontFamily
            }
        }

        PanelLoader {
            id: sessionContent
            shown: root.mode === "tray" && root.quickMenuPage === "session"
            anchors.fill: parent
            anchors.margins: 10
            transform: PageSlide {
                id: sessionSlide
                page: "session"
            }
            opacity: sessionSlide.active ? 1 : 0
            visible: opacity > 0
            enabled: sessionSlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: SessionMenu {
                reduceMotion: root.reduceMotion
                onCloseRequested: root.trayCloseRequested()
            }
        }

        PanelLoader {
            id: settingsContent
            shown: root.mode === "tray" && root.quickMenuPage === "settings"
            finishing: item?.busy ?? false
            width: item?.implicitWidth ?? 380
            height: item?.implicitHeight ?? 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 10
            transform: PageSlide {
                id: settingsSlide
                page: "settings"
            }
            opacity: settingsSlide.active ? 1 : 0
            visible: opacity > 0
            enabled: settingsSlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: Settings {
                brightnessService: brightnessServiceController
                notifications: root.notifStore
                dnd: root.notifStore ? root.notifStore.dnd : false
                reduceMotion: root.reduceMotion
                onReduceMotionToggleRequested: value => root.reduceMotionRequested(value)
                onCloseRequested: root.trayCloseRequested()
                onDndToggleRequested: function(v) {
                    if (root.notifStore)
                        root.notifStore.dnd = v;
                }
                audioNode: root.audioNode
                audioIcon: root.audioIcon
            }
        }

        PanelLoader {
            id: timerContent
            shown: root.mode === "tray" && root.quickMenuPage === "timer"
            anchors.fill: parent
            anchors.margins: 10
            transform: PageSlide {
                id: timerSlide
                page: "timer"
            }
            opacity: timerSlide.active ? 1 : 0
            visible: opacity > 0
            enabled: timerSlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: Countdown {
                fontFamily: root.fontFamily
                totalSeconds: root.timerTotal
                remainingSeconds: root.timerRemaining
                running: root.timerRunning
                onSetTotal: seconds => root.setTotalRequested(seconds)
                onAdjust: delta => root.adjustRequested(delta)
                onStartPause: root.startPauseRequested()
                onStopRequest: root.stopRequested()
                onResetRequest: root.resetRequested()
            }
        }

        PanelLoader {
            id: calendarContent
            shown: root.mode === "tray" && root.quickMenuPage === "calendar"
            anchors.fill: parent
            anchors.margins: 10
            transform: PageSlide {
                id: calendarSlide
                page: "calendar"
            }
            opacity: calendarSlide.active ? 1 : 0
            visible: opacity > 0
            enabled: calendarSlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: Calendar {
                fontFamily: root.fontFamily
                date: root.calendarDate
            }
        }

        PanelLoader {
            id: weatherContent
            property var location: null
            property var forecast: null
            shown: root.mode === "tray" && root.quickMenuPage === "weather"
            anchors.fill: parent
            anchors.margins: 10
            transform: PageSlide {
                id: weatherSlide
                page: "weather"
            }
            opacity: weatherSlide.active ? 1 : 0
            visible: opacity > 0
            enabled: weatherSlide.active
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 180
                }
            }
            sourceComponent: Weather {
                cache: weatherContent
                fontFamily: root.fontFamily
            }
        }

        PanelLoader {
            id: toastContent
            shown: root.mode === "toast"
            anchors.fill: parent
            anchors.margins: 10
            opacity: root.mode === "toast" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                NumberAnimation {
                    duration: root.reduceMotion ? 90 : 140
                }
            }
            sourceComponent: Toast {
                fontFamily: root.fontFamily
                store: root.notifStore
                open: toastContent.shown && toastContent.status === Loader.Ready
                reduceMotion: root.reduceMotion
                onDismissRequested: root.notifStore.ackToast(true)
            }
        }

        PanelLoader {
            id: launcherPanel
            shown: root.mode === "launcher"
            finishing: item?.busy ?? false
            property var exchangeRates: ({})
            property string exchangeDate: ""
            property double ratesFetchedAt: 0
            anchors.fill: parent
            anchors.margins: 10
            sourceComponent: Launcher {
                embedded: true
                open: launcherPanel.shown && launcherPanel.status === Loader.Ready
                reduceMotion: root.reduceMotion
                fontFamily: root.fontFamily
                onCloseRequested: root.launcherCloseRequested()
                onOpenMenuRequested: page => root.launcherMenuRequested(page)
                rateCache: launcherPanel
            }
        }

        PanelLoader {
            id: wallpaperPanel
            property bool lastLiveMode: false
            shown: root.mode === "wallpaper"
            finishing: item?.busy ?? false
            anchors.fill: parent
            anchors.margins: 10
            sourceComponent: Wallpaper {
                liveMode: wallpaperPanel.lastLiveMode
                onLiveModeChanged: wallpaperPanel.lastLiveMode = liveMode
                open: wallpaperPanel.shown && wallpaperPanel.status === Loader.Ready
                fontFamily: root.fontFamily
                reduceMotion: root.reduceMotion
                onCloseRequested: root.wallpaperCloseRequested()
            }
        }

        PanelLoader {
            id: fastfetchPanel
            shown: root.mode === "fastfetch"
            finishing: item?.busy ?? false
            anchors.fill: parent
            anchors.margins: 10
            sourceComponent: Fastfetch {
                open: fastfetchPanel.shown && fastfetchPanel.status === Loader.Ready
                fontFamily: root.fontFamily
                reduceMotion: root.reduceMotion
                onCloseRequested: root.fastfetchCloseRequested()
            }
        }

        PanelLoader {
            id: shelfPanel
            shown: root.mode === "shelf"
            property var files: []
            property int current: 0
            anchors.fill: parent
            anchors.margins: 12
            sourceComponent: FileShelf {
                open: shelfPanel.shown && shelfPanel.status === Loader.Ready
                reduceMotion: root.reduceMotion
                fontFamily: root.fontFamily
                onCloseRequested: root.shelfCloseRequested()
                storage: shelfPanel
            }
        }

        PanelLoader {
            id: themePicker
            shown: root.mode === "theme"
            finishing: item?.busy ?? false
            anchors.fill: parent
            anchors.margins: 10
            sourceComponent: ThemePicker {
                open: themePicker.shown && themePicker.status === Loader.Ready
                fontFamily: root.fontFamily
                reduceMotion: root.reduceMotion
                onCloseRequested: root.themePickerCloseRequested()
            }
        }

        PanelLoader {
            id: screenshotPanel
            shown: root.mode === "screenshot"
            anchors.fill: parent
            anchors.margins: 10
            sourceComponent: Screenshot {
                open: screenshotPanel.shown && screenshotPanel.status === Loader.Ready
                reduceMotion: root.reduceMotion
                fontFamily: root.fontFamily
                previewPath: root.screenshotPath
                savedPath: root.screenshotSavedPath
                saving: root.screenshotSaving
                saveError: root.screenshotError
                msLeft: root.screenshotMsLeft
                msTotal: root.screenshotMsTotal
                onSaveRequested: root.screenshotSaveRequested()
                onOpenFolderRequested: root.screenshotOpenFolderRequested()
                onCopyAgainRequested: root.screenshotCopyAgainRequested()
                onDiscardRequested: root.screenshotDiscardRequested()
            }
        }
    }


    ResizeMotion {
        id: resizeWidth
        destination: root.targetWidth
    }

    ResizeMotion {
        id: resizeHeight
        destination: root.targetHeight
    }

    ResizeMotion {
        id: resizeY
        destination: root.targetY
    }

    ResizeMotion {
        id: pillMorph
        destination: root.floatingPill ? 1 : 0
        morphDuration: 260
    }
}
