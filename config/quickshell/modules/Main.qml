import QtCore as Core
import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland

Scope {
    id: root

    Process {
        id: clipboardWatcher

        running: Quickshell.env("WAYLAND_DISPLAY") !== ""
        command: ["sh", "-c", "command -v cliphist >/dev/null && exec wl-paste --watch cliphist store"]
    }

    property string mode: "idle"
    property string title: "Ready"
    property string artist: ""
    property string artUrl: ""
    property bool playing: true
    property bool demoRunning: false
    property bool pointerInside: false
    property bool pinnedOpen: false
    property bool liveLinksEnabled: true
    property bool liveLinksPrimed: false
    property date currentDateTime: new Date()
    property string handleStyle: "bump"
    property var activePlayer: null
    property string lastTrackKey: ""
    property int demoStep: 0
    property bool launcherOpen: false
    property bool wallpaperOpen: false
    property bool fastfetchOpen: false
    property bool shelfOpen: false
    property bool themeOpen: false
    property bool screenshotOpen: false
    property string screenshotPath: ""
    property string screenshotSavedPath: ""
    property bool screenshotSaving: false
    property string screenshotError: ""
    property var captureUsers: ({})
    property int screenshotGeneration: 0
    property int screenshotMsTotal: 5000
    property int screenshotMsLeft: 0
    property bool quickMenuOpen: false
    property string quickMenuPage: "tray"
    readonly property var quickMenuPages: ["tray", "session", "settings"]
    property int quickMenuDirection: 1
    property bool sniMenuOpen: island.sniMenuOpen
    property int timerTotalSeconds: 0
    property real timerRemainingMs: 0
    property real timerDeadlineMs: 0
    property bool timerRunning: false

    readonly property bool timerActive: root.timerTotalSeconds > 0
    readonly property int timerRemaining: Math.ceil(root.timerRemainingMs / 1000)
    readonly property int timerTotal: Math.max(0, root.timerTotalSeconds)

    readonly property int launcherWidth: 380
    readonly property int wallpaperWidth: 900
    readonly property int fastfetchWidth: 620
    readonly property int imagePickerHeight: 184

    readonly property bool interactionOpen: !root.launcherOpen && root.mode === "idle" && (root.pointerInside || root.pinnedOpen || root.quickMenuOpen)
    readonly property string visualMode: root.screenshotOpen ? "screenshot" : root.shelfOpen ? "shelf" : (root.fastfetchOpen ? "fastfetch" : (root.wallpaperOpen ? "wallpaper" : (root.themeOpen ? "theme" : (root.launcherOpen ? "launcher" : (root.quickMenuOpen ? "tray" : (root.toastActive ? "toast" : root.mode))))))
    readonly property int idleTopMargin: 0
    readonly property int expandedTopMargin: 0
    readonly property int pillTopGap: 10
    readonly property int compactHeight: preferences.floatingPill
        ? (root.handleStyle === "strip" ? 10 : 30)
        : (root.handleStyle === "strip" ? root.stripHeight : root.bumpHeight)
    readonly property int reservedZone: preferences.floatingPill
        ? root.idleTopMargin + root.pillTopGap + root.compactHeight
        : (root.handleStyle === "strip" ? 0 : root.bumpHeight)
    readonly property int windowHeight: 136
    readonly property int bumpWidth: 120
    readonly property int bumpHeight: 25
    readonly property int stripWidth: 98
    readonly property int stripHeight: 4
    readonly property int mediaWidth: 376
    readonly property int mediaHeight: 100
    readonly property int toastWidth: 360
    readonly property int toastHeight: 82
    readonly property int toastHoldMs: 4500
    readonly property int screenshotWidth: 400
    readonly property bool toastActive: notifStore.currentToast !== null
    readonly property var timedToast: root.visualMode === "toast" && toastWindow.backingWindowVisible && notifStore.currentToast && !notifStore.currentToast.critical ? notifStore.currentToast : null
    readonly property string fontFamily: "SF Pro"
    readonly property bool mediaCanGoPrevious: root.activePlayer?.canGoPrevious ?? false
    readonly property bool mediaCanTogglePlaying: (root.activePlayer?.canTogglePlaying ?? false) || (root.activePlayer?.canPause ?? false) || (root.activePlayer?.canPlay ?? false)
    readonly property bool mediaCanGoNext: root.activePlayer?.canGoNext ?? false
    readonly property real mediaPosition: Math.max(0, root.activePlayer?.position ?? 0)
    readonly property real mediaLength: Math.max(0, root.activePlayer?.length ?? 0)
    readonly property string hoverTimeText: root.formatClockTime(root.currentDateTime)
    readonly property string hoverDateText: root.formatClockDate(root.currentDateTime)
    readonly property bool mediaAvailable: root.liveLinksEnabled && root.hasActiveMedia(root.activePlayer)

    Core.Settings {
        id: preferences

        location: "file://" + Quickshell.statePath("motion.ini")
        property bool reduceMotion: false
        property bool floatingPill: false
    }

    function targetWidth() {
        switch (root.visualMode) {
        case "fastfetch":
            return root.fastfetchWidth;
        case "wallpaper":
            return Math.min(root.wallpaperWidth, Math.max(1, islandWindow.width - 24));
        case "launcher":
        case "theme":
            return root.launcherWidth;
        case "shelf":
            return Math.min(root.launcherWidth, Math.max(1, islandWindow.width - 24));
        case "toast":
            return root.toastWidth;
        case "screenshot":
            return root.screenshotWidth;
        case "media":
            return root.mediaWidth;
        case "tray":
            return island.settingsWidth;
        default:
            if (root.interactionOpen)
                return root.mediaWidth;
            return root.handleStyle === "strip" ? root.stripWidth : root.bumpWidth;
        }
    }

    function targetHeight() {
        switch (root.visualMode) {
        case "fastfetch":
        case "wallpaper":
            return root.imagePickerHeight;
        case "launcher":
            return island.launcherHeight + 20;
        case "shelf":
            return 150;
        case "theme":
            return island.themePickerHeight + 20;
        case "toast":
            return root.toastHeight;
        case "screenshot":
            return island.screenshotHeight + 20;
        case "media":
            return root.mediaHeight;
        case "tray":
            if (root.quickMenuOpen && root.quickMenuPage === "tray")
                return island.trayHeight + 20;
            if (root.quickMenuOpen && root.quickMenuPage === "session")
                return island.sessionHeight + 20;
            if (root.quickMenuOpen && root.quickMenuPage === "settings")
                return island.settingsHeight + 20;
            if (root.quickMenuOpen && root.quickMenuPage === "timer")
                return island.timerHeight + 20;
            if (root.quickMenuOpen && root.quickMenuPage === "calendar")
                return island.calendarHeight + 20;
            if (root.quickMenuOpen && root.quickMenuPage === "weather")
                return island.weatherHeight + 20;
            return root.mediaHeight;
        default:
            if (root.interactionOpen)
                return root.mediaHeight;
            return root.compactHeight;
        }
    }

    function targetY() {
        return root.visualMode === "idle" && !root.interactionOpen ? root.idleTopMargin : root.expandedTopMargin;
    }

    function hold(milliseconds) {
        collapseTimer.interval = milliseconds;
        collapseTimer.restart();
    }

    function keepInteractionOpen(prepareMedia) {
        hoverLeaveTimer.stop();
        root.pointerInside = true;

        if (prepareMedia)
            root.prepareHoverMedia();
    }

    function scheduleInteractionClose() {
        hoverLeaveTimer.restart();
    }

    function boolFromIpc(value) {
        return value === true || value === "true" || value === "1" || value === "on" || value === "yes";
    }

    function pad2(value) {
        return value < 10 ? "0" + value : String(value);
    }

    function formatClockTime(value) {
        const date = new Date(value);
        const hours24 = date.getHours();
        const hours12 = hours24 % 12 || 12;
        const period = hours24 >= 12 ? "PM" : "AM";

        return hours12 + ":" + root.pad2(date.getMinutes()) + " " + period;
    }

    function formatClockDate(value) {
        const date = new Date(value);
        return Qt.formatDate(date, "dddd, MMMM d");
    }

    function showIdle() {
        collapseTimer.stop();
        root.mode = "idle";
        root.pinnedOpen = false;
        root.title = "Ready";

        if (root.liveLinksEnabled) {
            root.chooseActivePlayer(null);
            if (root.hasActiveMedia(root.activePlayer))
                root.syncMediaFields(root.activePlayer);
        }
    }

    function setHandleStyle(style) {
        if (style === "strip" || style === "bump")
            root.handleStyle = style;
    }

    function toggleHandleStyle() {
        root.handleStyle = root.handleStyle === "strip" ? "bump" : "strip";
    }

    function showMedia(trackTitle, trackArtist, isPlaying, trackArtUrl) {
        root.title = trackTitle || "Unknown track";
        root.artist = trackArtist || "Unknown artist";
        root.artUrl = trackArtUrl || "";
        root.playing = isPlaying;
        root.mode = "media";
        root.hold(6200);
    }

    function trackTitle(player) {
        return player?.trackTitle || "Unknown track";
    }

    function trackArtist(player) {
        return player?.trackArtist || player?.identity || "Unknown artist";
    }

    function trackArtUrl(player) {
        return player?.trackArtUrl || "";
    }

    function trackKey(player) {
        if (!player)
            return "";

        return [player.uniqueId || player.dbusName || "", root.trackTitle(player), root.trackArtist(player), player.isPlaying ? "playing" : "paused"].join("|");
    }

    function syncMediaFields(player) {
        if (!root.hasActiveMedia(player))
            return;

        root.title = root.trackTitle(player);
        root.artist = root.trackArtist(player);
        root.artUrl = root.trackArtUrl(player);
        root.playing = player.isPlaying;
    }

    function hasActiveMedia(player) {
        if (!player)
            return false;

        return player.isPlaying || player.playbackState === MprisPlaybackState.Paused || !!player.trackTitle;
    }

    function chooseActivePlayer(preferredPlayer) {
        const players = Mpris.players.values;

        if (preferredPlayer?.isPlaying) {
            root.activePlayer = preferredPlayer;
            return;
        }

        for (let i = 0; i < players.length; i += 1) {
            if (players[i].isPlaying) {
                root.activePlayer = players[i];
                return;
            }
        }

        if (players.includes(root.activePlayer) && root.hasActiveMedia(root.activePlayer))
            return;
        root.activePlayer = players.find(player => root.hasActiveMedia(player)) || null;
    }

    function prepareHoverMedia() {
        if (!root.liveLinksEnabled)
            return;

        root.chooseActivePlayer(null);
        root.syncMediaFields(root.activePlayer);
    }

    function mediaPrevious() {
        if (root.activePlayer?.canGoPrevious)
            root.activePlayer.previous();
    }

    function mediaTogglePlaying() {
        const player = root.activePlayer;

        if (!player)
            return;

        if (player.canTogglePlaying) {
            player.togglePlaying();
        } else if (player.isPlaying && player.canPause) {
            player.pause();
        } else if (!player.isPlaying && player.canPlay) {
            player.play();
        }
    }

    function mediaNext() {
        if (root.activePlayer?.canGoNext)
            root.activePlayer.next();
    }

    function maybeShowMediaFromPlayer(preferredPlayer, force) {
        if (!root.liveLinksEnabled)
            return;

        root.chooseActivePlayer(preferredPlayer);
        const player = root.activePlayer;
        const key = root.trackKey(player);

        if (!player || !key)
            return;

        const keepMediaFieldsFresh = root.mode === "idle";

        if (keepMediaFieldsFresh)
            root.syncMediaFields(player);

        if (!root.liveLinksPrimed) {
            root.lastTrackKey = key;
            return;
        }

        if (force || key !== root.lastTrackKey) {
            root.lastTrackKey = key;
            if (keepMediaFieldsFresh)
                root.syncMediaFields(player);
        }
    }

    function primeLiveLinks() {
        root.chooseActivePlayer(null);
        root.syncMediaFields(root.activePlayer);
        root.lastTrackKey = root.trackKey(root.activePlayer);
        root.liveLinksPrimed = true;
    }

    function demo() {
        const step = root.demoStep % 2;
        root.demoStep += 1;

        if (step === 0) {
            root.showMedia("Subzero Signal", "Glacier FM", true);
        } else {
            root.showIdle();
        }
    }

    function focusedScreen() {
        const focusedMonitor = Hyprland.focusedMonitor;

        if (focusedMonitor) {
            for (let i = 0; i < Quickshell.screens.length; i += 1) {
                if (Quickshell.screens[i].name === focusedMonitor.name)
                    return Quickshell.screens[i];
            }
        }

        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function setLauncher(open) {
        if (root.launcherOpen === open)
            return;

        root.launcherOpen = open;

        if (open) {
            root.shelfOpen = false;
            root.setQuickMenu(false);
            root.setThemePicker(false);
            root.setScreenshot(false);
            root.setWallpaper(false);
            root.setFastfetch(false);
            root.showIdle();
        }
    }

    function toggleLauncher() {
        root.setLauncher(!root.launcherOpen);
    }

    function openLauncherMenu(page) {
        if (page === "shelf") {
            root.setLauncher(false);
            root.shelfOpen = true;
        } else if (page === "wallpaper") {
            root.setWallpaper(true);
        } else if (page === "fastfetch") {
            root.setFastfetch(true);
        } else if (page === "theme") {
            root.setThemePicker(true);
        } else {
            root.setQuickMenuPage(page, 1);
            root.setQuickMenu(true);
        }
    }

    function setScreenshot(open) {
        if (root.screenshotOpen === open) {
            if (open)
                root.screenshotMsLeft = root.screenshotMsTotal;
            return;
        }

        root.screenshotOpen = open;
        if (open) {
            root.shelfOpen = false;
            root.setThemePicker(false);
            root.setQuickMenu(false);
            root.setLauncher(false);
            root.setWallpaper(false);
            root.setFastfetch(false);
            root.showIdle();
            root.screenshotSavedPath = "";
            root.screenshotMsLeft = root.screenshotMsTotal;
        } else {
            root.screenshotGeneration++;
            root.screenshotSaving = false;
            root.releaseCapture(root.screenshotPath);
            root.screenshotPath = "";
            root.screenshotSavedPath = "";
            root.screenshotError = "";
        }
    }

    function retainCapture(path) {
        if (root.captureUsers[path] > 0)
            root.captureUsers[path]++;
    }

    function releaseCapture(path) {
        if (!(root.captureUsers[path] > 0))
            return;
        if (--root.captureUsers[path] === 0) {
            delete root.captureUsers[path];
            Quickshell.execDetached(["rm", "-f", "--", path]);
        }
    }

    function screenshotShow(path) {
        const file = String(path || "");
        if (!file)
            return;
        root.retainCapture(file);
        root.releaseCapture(root.screenshotPath);
        root.screenshotGeneration++;
        root.screenshotSaving = false;
        root.screenshotError = "";
        root.screenshotPath = file;
        root.screenshotSavedPath = "";
        root.setScreenshot(true);
        root.screenshotMsLeft = root.screenshotMsTotal;
    }

    function screenshotRegion() {
        Quickshell.execDetached(["bash", Quickshell.shellPath("modules/capture_region.sh"), Quickshell.instanceId]);
    }

    function toggleScreenshot() {
        if (root.screenshotOpen)
            root.setScreenshot(false);
        else
            root.screenshotRegion();
    }

    function screenshotSaveDir() {
        return Quickshell.env("HOME") + "/Pictures/Screenshots";
    }

    function screenshotSave() {
        if (!root.screenshotOpen || !root.screenshotPath || root.screenshotSavedPath || root.screenshotSaving)
            return;

        root.screenshotSaving = true;
        root.screenshotError = "";
        const stamp = Qt.formatDateTime(new Date(), "yyyyMMdd_HHmmss");
        root.retainCapture(root.screenshotPath);
        const job = screenshotJob.createObject(root, {
            sourcePath: root.screenshotPath,
            owner: root,
            generation: root.screenshotGeneration,
            command: ["sh", Quickshell.shellPath("modules/save_screenshot.sh"),
                root.screenshotPath, root.screenshotSaveDir(), stamp],
            running: true
        });
        if (!job) {
            root.releaseCapture(root.screenshotPath);
            root.finishScreenshotSave(root.screenshotGeneration, "");
        }
    }

    function finishScreenshotSave(generation, dest) {
        if (!root.screenshotOpen || generation !== root.screenshotGeneration)
            return;

        root.screenshotSaving = false;
        root.screenshotMsLeft = root.screenshotMsTotal;
        if (!dest) {
            root.screenshotError = "Could not save screenshot";
            return;
        }

        root.screenshotSavedPath = dest;
        notifStore.enqueueToast({
            key: "screenshot-saved",
            appName: "Screenshot",
            appIcon: "",
            summary: "Saved to Screenshots",
            body: dest.split("/").pop(),
            image: "",
            critical: false,
            time: Date.now()
        });
    }

    function screenshotOpenFolder() {
        if (!folderOpener.running) {
            folderOpener.generation = root.screenshotGeneration;
            folderOpener.exec(["sh", "-c", 'mkdir -p -- "$1" && exec xdg-open "$1"', "screenshot-folder", root.screenshotSaveDir()]);
        }
    }

    Process {
        id: folderOpener
        property int generation
        onExited: code => {
            if (code !== 0 && root.screenshotOpen && generation === root.screenshotGeneration) {
                root.screenshotError = "Could not open Screenshots folder";
                root.screenshotMsLeft = root.screenshotMsTotal;
            }
        }
    }

    function screenshotCopyAgain() {
        const path = root.screenshotSavedPath || root.screenshotPath;
        if (!path)
            return;

        root.retainCapture(path);
        const job = screenshotJob.createObject(root, {
            owner: root, generation: -1, sourcePath: path,
            command: ["sh", "-c", '[ -f "$1" ] && wl-copy --type image/png < "$1"', "quickshell-copy-screenshot", path],
            running: true
        });
        if (!job)
            root.releaseCapture(path);
    }

    function screenshotDiscard() {
        root.setScreenshot(false);
    }

    Component {
        id: screenshotJob

        Process {
            id: job
            required property var owner
            required property string sourcePath
            required property int generation

            stdout: StdioCollector {
                id: savedFile
                waitForEnd: true
            }

            onExited: code => {
                job.owner.releaseCapture(job.sourcePath);
                if (job.generation >= 0)
                    job.owner.finishScreenshotSave(job.generation, code === 0 ? savedFile.text.trim() : "");
                job.destroy();
            }
        }
    }

    function setWallpaper(open) {
        if (root.wallpaperOpen === open)
            return;

        root.wallpaperOpen = open;

        if (open) {
            root.shelfOpen = false;
            root.setQuickMenu(false);
            root.setThemePicker(false);
            root.setScreenshot(false);
            root.setFastfetch(false);
            root.setLauncher(false);
            root.showIdle();
        }
    }

    function toggleWallpaperPicker() {
        root.setWallpaper(!root.wallpaperOpen);
    }

    function setFastfetch(open) {
        if (root.fastfetchOpen === open)
            return;

        root.fastfetchOpen = open;

        if (open) {
            root.shelfOpen = false;
            root.setQuickMenu(false);
            root.setThemePicker(false);
            root.setScreenshot(false);
            root.setWallpaper(false);
            root.setLauncher(false);
            root.showIdle();
        }
    }

    function toggleFastfetchPicker() {
        root.setFastfetch(!root.fastfetchOpen);
    }

    function setThemePicker(open) {
        if (root.themeOpen === open)
            return;

        root.themeOpen = open;
        if (open) {
            root.shelfOpen = false;
            root.setQuickMenu(false);
            root.setScreenshot(false);
            root.setWallpaper(false);
            root.setFastfetch(false);
            root.setLauncher(false);
            root.showIdle();
        }
    }

    function toggleThemePicker() {
        root.setThemePicker(!root.themeOpen);
    }

    function setQuickMenu(open) {
        if (root.quickMenuOpen === open)
            return;

        root.quickMenuOpen = open;
        if (open) {
            root.shelfOpen = false;
            root.setLauncher(false);
            root.setWallpaper(false);
            root.setFastfetch(false);
            root.setScreenshot(false);
            root.setThemePicker(false);
        } else {
            root.quickMenuPage = "tray";
            root.quickMenuDirection = 1;
        }
    }

    function toggleQuickMenu() {
        root.setQuickMenu(!root.quickMenuOpen);
    }

    function setQuickMenuPage(page, direction) {
        root.quickMenuDirection = direction;
        root.quickMenuPage = page;
        if (islandWindow.quickPageHasKeyboard)
            panelKeys.forceActiveFocus();
    }

    function cycleQuickMenu(dir) {
        const pages = root.quickMenuPages;
        let index = pages.indexOf(root.quickMenuPage);
        if (index < 0)
            index = 0;
        index = (index + dir + pages.length) % pages.length;
        root.setQuickMenuPage(pages[index], dir);
    }

    function navigateQuickMenu(direction) {
        const pages = root.quickMenuPages;
        if (!root.quickMenuOpen) {
            root.setQuickMenu(true);
            root.setQuickMenuPage(direction > 0 ? pages[0] : pages[pages.length - 1], direction);
            return;
        }

        if (root.quickMenuPage === "session" && island.moveSessionSelection(direction))
            return;

        const index = pages.indexOf(root.quickMenuPage);
        if ((index === 0 && direction < 0) || (index === pages.length - 1 && direction > 0)) {
            if (!root.pointerInside)
                root.pinnedOpen = true;
            root.setQuickMenu(false);
            panelKeys.forceActiveFocus();
            return;
        }

        root.cycleQuickMenu(direction);
    }

    function timerSet(totalSeconds) {
        if (root.timerRunning)
            return;

        const value = Math.round(Number(totalSeconds) || 0);
        root.timerTotalSeconds = Math.max(1, value);
        root.timerRemainingMs = root.timerTotalSeconds * 1000;
    }

    function timerAdjust(deltaSeconds) {
        if (root.timerRunning)
            return;

        root.timerTotalSeconds = Math.max(1, root.timerTotalSeconds + Math.round(Number(deltaSeconds) || 0));
        root.timerRemainingMs = root.timerTotalSeconds * 1000;
    }

    function timerStartPause() {
        if (root.timerTotalSeconds <= 0)
            return;

        if (root.timerRunning) {
            root.timerTick();
            root.timerRunning = false;
        } else {
            root.timerDeadlineMs = Date.now() + root.timerRemainingMs;
            root.timerRunning = true;
        }
    }

    function timerReset() {
        root.timerRunning = false;
        root.timerRemainingMs = root.timerTotalSeconds * 1000;
    }

    function timerTick() {
        if (!root.timerRunning)
            return;

        root.timerRemainingMs = Math.max(0, root.timerDeadlineMs - Date.now());
        if (root.timerRemainingMs === 0) {
            root.timerRunning = false;

            notifStore.enqueueToast({
                key: "timer-done",
                appName: "Timer",
                appIcon: "",
                summary: "Time's up!",
                body: "",
                image: "",
                critical: false,
                time: Date.now()
            });
            root.timerTotalSeconds = 0;
        }
    }

    Timer {
        id: collapseTimer
        repeat: false
        onTriggered: root.showIdle()
    }

    Timer {
        id: hoverLeaveTimer
        interval: 140
        repeat: false
        onTriggered: root.pointerInside = false
    }

    Timer {
        id: demoLoopTimer
        interval: 2600
        repeat: true
        running: root.demoRunning
        onTriggered: root.demo()
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.currentDateTime = new Date()
    }

    Timer {
        interval: 1000
        repeat: true
        running: (root.visualMode === "media" || (root.visualMode === "idle"
            && (root.interactionOpen || (root.handleStyle === "bump" && root.mediaAvailable))))
            && root.activePlayer?.isPlaying === true
        onTriggered: {
            if (root.activePlayer)
                root.activePlayer.positionChanged();
            root.syncMediaFields(root.activePlayer);
        }
    }

    Timer {
        id: timerTickTimer

        interval: 1000
        repeat: true
        running: root.timerRunning
        onTriggered: root.timerTick()
    }

    Timer {
        id: liveLinkPrimeTimer
        interval: 900
        repeat: false
        running: true
        onTriggered: root.primeLiveLinks()
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() {
            if (root.mode === "idle")
                Qt.callLater(root.prepareHoverMedia);
        }
    }

    Instantiator {
        model: Mpris.players

        Connections {
            required property MprisPlayer modelData
            target: modelData

            Component.onCompleted: {
                root.maybeShowMediaFromPlayer(modelData, false);
            }

            function onPlaybackStateChanged() {
                root.maybeShowMediaFromPlayer(modelData, false);
            }

            function onPostTrackChanged() {
                root.maybeShowMediaFromPlayer(modelData, true);
            }
        }
    }

    Notifications {
        id: notifStore
    }

    Timer {
        id: toastTimer

        interval: root.toastHoldMs
        repeat: false
        onTriggered: notifStore.ackToast()
    }

    Timer {
        id: screenshotTick

        interval: 100
        repeat: true
        running: root.screenshotOpen && !root.screenshotSaving
        onTriggered: {
            root.screenshotMsLeft -= 100;
            if (root.screenshotMsLeft <= 0) {
                root.screenshotMsLeft = 0;
                root.setScreenshot(false);
            }
        }
    }

    onTimedToastChanged: {
        if (root.timedToast)
            toastTimer.restart();
        else
            toastTimer.stop();
    }

    PanelWindow {
        id: toastWindow

        visible: root.visualMode === "toast"
        screen: islandWindow.screen
        anchors { top: true; left: true; right: true }
        implicitHeight: root.windowHeight
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "dynamic-island-toast"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: interactionMask }
    }

    PanelWindow {
        id: islandWindow

        readonly property bool quickPageHasKeyboard: (root.quickMenuOpen
            || (root.visualMode === "idle" && root.interactionOpen))
            && !island.photoChooserOpen && !root.sniMenuOpen
        WlrLayershell.keyboardFocus: root.shelfOpen || quickPageHasKeyboard
            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        screen: root.focusedScreen()
        color: "transparent"
        exclusiveZone: root.reservedZone
        exclusionMode: ExclusionMode.Normal
        readonly property int requiredHeight: Math.ceil(island.targetHeight * 1.1 + root.pillTopGap + 14)
        property int bufferHeight: root.windowHeight
        function fitBuffer() {
            if (requiredHeight >= bufferHeight) {
                shrinkDelay.stop();
                bufferHeight = requiredHeight;
            } else {
                shrinkDelay.restart();
            }
        }
        onRequiredHeightChanged: fitBuffer()
        Component.onCompleted: fitBuffer()
        Timer {
            id: shrinkDelay
            interval: 320
            onTriggered: islandWindow.bufferHeight = islandWindow.requiredHeight
        }
        implicitHeight: Math.min(bufferHeight, screen?.height || bufferHeight)
        visible: true

        WlrLayershell.namespace: "dynamic-island"
        WlrLayershell.layer: WlrLayer.Top

        anchors {
            top: true
            left: true
            right: true
        }

        mask: Region {
            item: root.visualMode === "toast" ? null : interactionMask
        }

        Item {
            id: panelKeys
            parent: root.visualMode === "toast" ? toastWindow.contentItem : islandWindow.contentItem
            anchors.fill: parent
            focus: true

            Connections {
                target: islandWindow
                function onQuickPageHasKeyboardChanged() {
                    if (islandWindow.quickPageHasKeyboard)
                        panelKeys.forceActiveFocus();
                }
            }

            Keys.onPressed: event => {
                if (root.shelfOpen || root.launcherOpen || root.wallpaperOpen || root.fastfetchOpen || root.themeOpen || root.screenshotOpen || root.sniMenuOpen)
                    return;

                if (event.key === Qt.Key_Escape && root.quickMenuOpen) {
                    if (!island.closeSettingsDetail())
                        root.setQuickMenu(false);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape && root.interactionOpen) {
                    root.pinnedOpen = false;
                    root.pointerInside = false;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                    root.navigateQuickMenu(event.key === Qt.Key_Left ? -1 : 1);
                    event.accepted = true;
                }
            }

            Item {
                id: interactionMask

                readonly property real maskPadding: 8
                x: Math.max(0, island.x - maskPadding)
                y: Math.max(0, island.y - maskPadding * (1 - island.pillProgress))
                width: Math.min(parent.width - x, island.width + 2 * maskPadding)
                height: Math.min(parent.height - y, island.y + island.height - y + maskPadding)
            }

            Surface {
                id: island

                anchors.horizontalCenter: parent.horizontalCenter
                targetY: root.targetY()
                pillTopGap: root.pillTopGap
                targetWidth: root.targetWidth()
                targetHeight: root.targetHeight()
                mode: root.visualMode
                handleStyle: root.handleStyle
                forceExpanded: root.interactionOpen
                quickMenuPage: root.quickMenuPage
                quickMenuDirection: root.quickMenuDirection
                reduceMotion: preferences.reduceMotion
                floatingPill: preferences.floatingPill
                notifStore: notifStore
                title: root.title
                artist: root.artist
                artUrl: root.artUrl
                playing: root.playing
                canGoPrevious: root.mediaCanGoPrevious
                canTogglePlaying: root.mediaCanTogglePlaying
                canGoNext: root.mediaCanGoNext
                mediaPosition: root.mediaPosition
                mediaLength: root.mediaLength
                mediaAvailable: root.mediaAvailable
                timerActive: root.timerActive
                timerRemaining: root.timerRemaining
                timerTotal: root.timerTotal
                timerRunning: root.timerRunning
                onSetTotalRequested: seconds => root.timerSet(seconds)
                onAdjustRequested: delta => root.timerAdjust(delta)
                onStartPauseRequested: root.timerStartPause()
                onStopRequested: {
                    root.timerTotalSeconds = 0;
                    root.timerDeadlineMs = 0;
                    root.timerReset();
                }
                onResetRequested: root.timerReset()
                fontFamily: root.fontFamily
                timeText: root.hoverTimeText
                dateText: root.hoverDateText
                calendarDate: root.currentDateTime
                onPreviousRequested: root.mediaPrevious()
                onPlayPauseRequested: root.mediaTogglePlaying()
                onNextRequested: root.mediaNext()

                onHandleStyleRequested: style => root.setHandleStyle(style)
                onReduceMotionRequested: value => preferences.reduceMotion = value
                onFloatingPillRequested: value => preferences.floatingPill = value
                onTrayCloseRequested: root.setQuickMenu(false)
                onLauncherCloseRequested: root.setLauncher(false)
                onLauncherMenuRequested: page => root.openLauncherMenu(page)
                onWallpaperCloseRequested: root.setWallpaper(false)
                onFastfetchCloseRequested: root.setFastfetch(false)
                onShelfCloseRequested: root.shelfOpen = false
                onThemePickerCloseRequested: root.setThemePicker(false)
                onScreenshotSaveRequested: root.screenshotSave()
                onScreenshotOpenFolderRequested: root.screenshotOpenFolder()
                onScreenshotCopyAgainRequested: root.screenshotCopyAgain()
                onScreenshotDiscardRequested: root.screenshotDiscard()
                screenshotPath: root.screenshotPath
                screenshotSavedPath: root.screenshotSavedPath
                screenshotSaving: root.screenshotSaving
                screenshotError: root.screenshotError
                screenshotMsLeft: root.screenshotMsLeft
                screenshotMsTotal: root.screenshotMsTotal
            }

            HyprlandFocusGrab {
                active: root.launcherOpen || root.themeOpen
                windows: [islandWindow]
                onCleared: {
                    if (root.themeOpen)
                        root.setThemePicker(false);
                    else
                        root.setLauncher(false);
                }
            }

            HyprlandFocusGrab {
                id: wallpaperFocusGrab

                active: root.wallpaperOpen && !island.wallpaperChooserOpen
                windows: [islandWindow]
                onCleared: {
                    if (!island.wallpaperChooserOpen)
                        root.setWallpaper(false);
                }
            }

            HyprlandFocusGrab {
                id: fastfetchFocusGrab

                active: root.fastfetchOpen
                windows: [islandWindow]
                onCleared: root.setFastfetch(false)
            }

            HyprlandFocusGrab {
                active: root.quickMenuOpen && !island.photoChooserOpen && !root.sniMenuOpen
                windows: [islandWindow]
                onCleared: {
                    if (!island.photoChooserOpen && !root.sniMenuOpen)
                        root.setQuickMenu(false);
                }
            }

            MouseArea {
                id: islandHitbox
                z: 20
                anchors.horizontalCenter: island.horizontalCenter
                y: island.y
                width: island.width
                height: island.height
                hoverEnabled: true
                enabled: root.visualMode !== "shelf" && root.visualMode !== "launcher" && root.visualMode !== "wallpaper" && root.visualMode !== "fastfetch" && root.visualMode !== "theme" && root.visualMode !== "screenshot"
                acceptedButtons: root.visualMode === "toast" ? Qt.LeftButton : (root.visualMode === "media" || root.interactionOpen ? Qt.NoButton : Qt.LeftButton)
                cursorShape: Qt.PointingHandCursor

                onEntered: root.keepInteractionOpen(true)
                onExited: {
                    root.scheduleInteractionClose()
                }
                onClicked: {
                    if (root.visualMode === "toast") {
                        notifStore.ackToast(true)
                    } else if (root.mode === "idle" && !root.launcherOpen) {
                        root.pinnedOpen = !root.pinnedOpen
                    } else {
                        root.showIdle()
                    }
                }


                property real scrollDistance: 0
                property bool scrollingPixels: false
                Timer {
                    id: scrollReset
                    interval: 200
                    onTriggered: islandHitbox.scrollDistance = 0
                }

                onWheel: function(wheel) {
                    const pageIndex = root.quickMenuPages.indexOf(root.quickMenuPage);
                    const inSettings = root.quickMenuOpen && root.quickMenuPage === "settings";
                    const pixels = wheel.pixelDelta.y !== 0;
                    const delta = pixels ? wheel.pixelDelta.y : wheel.angleDelta.y;
                    if (!delta || (inSettings && island.settingsHandlesWheel(Qt.point(wheel.x, wheel.y)))) {
                        islandHitbox.scrollDistance = 0;
                        wheel.accepted = false;
                        return;
                    }

                    if (pixels !== islandHitbox.scrollingPixels || Math.sign(islandHitbox.scrollDistance) !== Math.sign(delta))
                        islandHitbox.scrollDistance = 0;
                    islandHitbox.scrollingPixels = pixels;
                    islandHitbox.scrollDistance += delta;
                    scrollReset.restart();
                    if (Math.abs(islandHitbox.scrollDistance) < (pixels ? 48 : 120))
                        return;
                    islandHitbox.scrollDistance = 0;
                    if (delta > 0) {
                        if (root.mode === "idle" && !root.quickMenuOpen)
                            root.toggleQuickMenu();
                        else if (root.quickMenuOpen && pageIndex >= 0)
                            root.cycleQuickMenu(1);
                    } else if (root.quickMenuOpen) {
                        if (pageIndex > 0)
                            root.cycleQuickMenu(-1);
                        else
                            root.setQuickMenu(false);
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "island"

        function idle(): void {
            root.showIdle();
        }

        function handle(style: string): void {
            root.setHandleStyle(style);
        }

        function toggleHandle(): void {
            root.toggleHandleStyle();
        }

        function live(enabled: string): void {
            root.liveLinksEnabled = root.boolFromIpc(enabled);
        }

        function media(trackTitle: string, trackArtist: string, isPlaying: string, artUrl: string): void {
            root.showMedia(trackTitle, trackArtist, root.boolFromIpc(isPlaying) || isPlaying === "playing", artUrl);
        }

        function demo(): void {
            root.demo();
        }

        function demoLoop(): void {
            root.demoRunning = !root.demoRunning;
            if (root.demoRunning)
                root.demo();
        }

        function toggleLauncher(): void {
            root.toggleLauncher();
        }

        function toggleWallpaperPicker(): void {
            root.toggleWallpaperPicker();
        }

        function toggleFastfetchPicker(): void {
            root.toggleFastfetchPicker();
        }

        function toggleThemePicker(): void {
            root.toggleThemePicker();
        }

        function toggleQuickMenu(): void {
            root.toggleQuickMenu();
        }
    }

    IpcHandler {
        target: "dynamic-island"

        function toggleLauncher(): void {
            root.toggleLauncher();
        }

        function toggleWallpaperPicker(): void {
            root.toggleWallpaperPicker();
        }

        function toggleFastfetchPicker(): void {
            root.toggleFastfetchPicker();
        }

        function toggleThemePicker(): void {
            root.toggleThemePicker();
        }

        function toggleQuickMenu(): void {
            root.toggleQuickMenu();
        }

        function setTimerPage(): void {
            root.setQuickMenuPage("timer", 1);
            root.setQuickMenu(true);
        }

        function setCalendarPage(): void {
            root.setQuickMenuPage("calendar", 1);
            root.setQuickMenu(true);
        }

        function toggleWeather(): void {
            if (root.quickMenuOpen && root.quickMenuPage === "weather") {
                root.setQuickMenu(false);
            } else {
                root.setQuickMenuPage("weather", 1);
                root.setQuickMenu(true);
            }
        }

        function startTimer(minutes: string): void {
            root.timerRunning = false;
            root.timerSet((Number(minutes) || 1) * 60);
            root.timerStartPause();
        }

        function toggleTimer(): void {
            root.timerStartPause();
        }

        function showPrivateCapture(name: string): void {
            if (!/^qs-capture-[A-Za-z0-9]{10}\.png$/.test(name))
                return;
            const path = Quickshell.env("XDG_RUNTIME_DIR") + "/" + name;
            root.captureUsers[path] = (root.captureUsers[path] || 0) + 1;
            root.screenshotShow(path);
            root.releaseCapture(path);
        }

        function screenshotShow(path: string): void {
            root.screenshotShow(path);
        }

        function screenshotRegion(): void {
            root.screenshotRegion();
        }

        function toggleScreenshot(): void {
            root.toggleScreenshot();
        }

        function screenshotSave(): void {
            root.screenshotSave();
        }

        function screenshotDismiss(): void {
            root.setScreenshot(false);
        }
    }
}

