pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtCore as Core
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "Calculator.js" as Calculator
import "AppSearch.js" as AppSearch

Item {
    id: root

    required property bool open
    required property string fontFamily
    property bool embedded: false
    property bool reduceMotion: false
    property real resultReveal: 1
    property bool movingSelectionWithKeys: false

    onRunModeChanged: {
        if (root.open)
            modeReveal.restart();
    }

    NumberAnimation {
        id: modeReveal
        target: root
        property: "resultReveal"
        from: 0
        to: 1
        duration: root.reduceMotion ? 80 : 170
        easing.type: Easing.OutCubic
    }

    signal closeRequested()
    signal openMenuRequested(string page)

    readonly property real searchHeight: 28
    readonly property real rowHeight: 56
    readonly property int maxVisible: 8
    readonly property real maxListHeight: root.rowHeight * root.maxVisible
    readonly property real listHeight: list.count > 0 ? Math.min(root.maxListHeight, list.count * root.rowHeight) : 0
    readonly property real emptyHeight: list.count === 0 ? 44 : 0
    readonly property real cardHeight: root.searchHeight + 10 + root.listHeight + root.emptyHeight + 10

    readonly property var allApps: DesktopEntries.applications.values
    readonly property var appFamilies: AppSearch.buildFamilies(root.allApps)
    property string expandedAppFamily: ""
    property string requestedAppSelection: ""
    property var appLaunchCounts: ({})

    Core.Settings {
        id: usagePreferences
        location: "file://" + Quickshell.statePath("launcher.ini")
    }

    Component.onCompleted: {
        try {
            const counts = JSON.parse(usagePreferences.value("launchCounts", "{}"));
            root.appLaunchCounts = counts && typeof counts === "object" && !Array.isArray(counts) ? counts : {};
        } catch (error) {
            root.appLaunchCounts = {};
        }
    }
    readonly property bool runMode: search.text.startsWith(">")
    readonly property string runInput: root.runMode ? search.text.slice(1).replace(/^\s+/, "") : ""
    readonly property var clipboardQuery: root.runInput.match(/^clipboard(?:\s+(.*))?$/i)
    readonly property bool clipboardMode: root.clipboardQuery !== null
    readonly property var calculatorQuery: root.runInput.match(/^(?:calc|calculator)\s+(.*)$/i)
    readonly property bool calculatorMode: root.calculatorQuery !== null ||
        /^(?:(?:what is|convert)\s+|[0-9.+−(-])/i.test(root.runInput)
    readonly property string calculatorInput: root.calculatorQuery ? root.calculatorQuery[1].trim() : root.runInput.trim()

    readonly property var exchangeQuery: root.open && root.calculatorMode ? Calculator.currencyQuery(root.calculatorInput) : null
    required property QtObject rateCache
    readonly property bool busy: clipboardCopy.running || clipboardWipe.running || ratesProcess.running
    property bool ratesFailed: false

    onExchangeQueryChanged: {
        if (exchangeQuery && Date.now() - root.rateCache.ratesFetchedAt > 3600000 && !ratesProcess.running)
            rateDelay.restart();
    }

    Timer {
        id: rateDelay
        interval: 200
        onTriggered: {
            if (root.exchangeQuery) {
                root.ratesFailed = false;
                ratesProcess.running = true;
            }
        }
    }

    Process {
        id: ratesProcess
        command: ["curl", "--fail", "--silent", "--max-time", "8", "https://api.frankfurter.dev/v1/latest"]
        stdout: StdioCollector { id: rateOutput; waitForEnd: true }
        onExited: code => {
            try {
                const data = JSON.parse(rateOutput.text);
                if (code !== 0 || data.base !== "EUR" || !(data.rates.USD > 0) || !data.date)
                    throw Error("Invalid exchange rates");
                root.rateCache.exchangeRates = Object.assign({ EUR: 1 }, data.rates);
                root.rateCache.exchangeDate = data.date;
                root.rateCache.ratesFetchedAt = Date.now();
            } catch (error) {
                root.ratesFailed = true;
            }
        }
    }

    property var clipboardEntries: []
    property string clipboardMessage: "Clipboard history unavailable"
    property var clipboardThumbnails: []
    property int clipboardSession: 0

    readonly property var visibleClipboardRows: {
        if (!root.open || !root.clipboardMode || list.count === 0)
            return [];

        const top = Math.max(0, list.contentY - list.originY);
        const first = Math.floor(top / root.rowHeight);
        const end = Math.ceil((top + list.height) / root.rowHeight);
        return list.model.values.slice(first, end);
    }

    readonly property var runCommands: [
        { runAction: "clipboard", name: "Clipboard history", comment: "Search and copy recent items", icon: "content_paste" },
        { runAction: "calc", name: "Calculator", comment: "Try 10 km to miles or 20 USD to EUR", icon: "calculate" },
        { runAction: "wallpaper", name: "Wallpaper", comment: "Open the wallpaper picker", icon: "wallpaper" },
        { runAction: "shelf", name: "File Shelf", comment: "Drag and drop files", icon: "inbox" },
        { runAction: "fastfetch", name: "Fastfetch", comment: "Open the fastfetch picker", icon: "terminal" },
        { runAction: "theme", name: "Theme", comment: "Desktop theme switcher", icon: "palette" },
        { runAction: "tray", name: "System Tray", comment: "Open the system tray", icon: "dashboard" },
        { runAction: "settings", name: "Settings", comment: "Open settings", icon: "settings" },
        { runAction: "session", name: "Session", comment: "Open session controls", icon: "power_settings_new" },
        { runAction: "timer", name: "Timer", comment: "Open the timer", icon: "timer" },
        { runAction: "calendar", name: "Calendar", comment: "Open the calendar", icon: "calendar_month" },
        { runAction: "weather", name: "Weather", comment: "Open the weather", icon: "partly_cloudy_day" }
    ]

    Process {
        id: clipboardList

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            id: clipboardListOutput
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: clipboardListError
            waitForEnd: true
        }

        onExited: code => {
            if (!root.open || !root.clipboardMode)
                return;

            if (code === 0) {
                root.clipboardEntries = clipboardListOutput.text.split("\n")
                    .map(line => line.match(/^(\d+)\t(.*)$/))
                    .filter(parts => parts !== null)
                    .map(parts => ({
                        id: parts[1],
                        preview: parts[2],
                        imageFormat: parts[2].match(/^\[\[ binary data \S+ \S+ (png|jpeg|gif|webp|bmp|tiff) \d+x\d+ \]\]$/)?.[1] ?? ""
                    }));
                root.clipboardMessage = "No clipboard history yet";
            } else if (clipboardListError.text.includes("please store something first")) {
                root.clipboardMessage = "No clipboard history yet";
            }
        }
    }

    Process {
        id: clipboardWipe

        command: ["cliphist", "wipe"]
        onExited: code => {
            if (code === 0) {
                root.clipboardEntries = [];
                root.clearClipboardPreviews();
                root.clipboardMessage = "No clipboard history yet";
            } else {
                clearHistory.failed = true;
            }
        }
    }

    Process {
        id: clipboardCopy
        property int session: -1

        onExited: code => {
            if (!root.open || !root.clipboardMode || session !== root.clipboardSession)
                return;

            if (code === 0) {
                root.closeRequested();
            } else {
                root.clipboardEntries = [];
                root.clipboardMessage = "Could not copy clipboard entry";
            }
        }
    }

    Process {
        id: clipboardThumbnail

        property string entryId: ""
        property int session: 0

        stdout: StdioCollector {
            id: thumbnailOutput
            waitForEnd: true
        }

        onExited: code => {
            if (root.open && root.clipboardMode && clipboardThumbnail.session === root.clipboardSession) {
                const data = thumbnailOutput.text.trim();
                const source = code === 0 && data.length <= 32768 && /^iVBORw0KGgo[A-Za-z0-9+/]+={0,2}$/.test(data)
                    ? "data:image/png;base64," + data : "";
                root.clipboardThumbnails = root.clipboardThumbnails.slice(-31).concat({
                    id: clipboardThumbnail.entryId,
                    source: source
                });
            }
            Qt.callLater(root.loadNextThumbnail);
        }
    }

    function loadNextThumbnail() {
        if (!root.open || !root.clipboardMode || clipboardThumbnail.running)
            return;

        const entry = root.visibleClipboardRows.find(row => row.imageFormat &&
            !root.clipboardThumbnails.some(thumbnail => thumbnail.id === row.value));
        if (!entry)
            return;

        const script = `
            exec 2>/dev/null
            cliphist decode "$1" | timeout -k 1s 3s ffmpeg -nostdin -loglevel quiet -max_alloc 134217728 \
                -protocol_whitelist pipe -threads 1 -max_pixels 16777216 -f "$2" -i pipe:0 \
                -frames:v 1 -filter_threads 1 -vf scale=64:64:force_original_aspect_ratio=decrease \
                -pix_fmt rgba -threads 1 -f image2pipe -c:v png pipe:1 | base64 -w0
            status=("\${PIPESTATUS[@]}")
            (( (status[0] == 0 || status[0] == 141) && status[1] == 0 && status[2] == 0 ))
        `;
        clipboardThumbnail.entryId = entry.value;
        clipboardThumbnail.session = root.clipboardSession;
        clipboardThumbnail.exec(["bash", "-c", script, "quickshell-clipboard-thumbnail", entry.value, entry.imageFormat + "_pipe"]);
    }

    function clearClipboardPreviews() {
        root.clipboardSession++;
        root.clipboardThumbnails = [];
    }

    onVisibleClipboardRowsChanged: Qt.callLater(root.loadNextThumbnail)

    function refreshClipboard() {
        if (clipboardList.running)
            return;

        root.clipboardMessage = "Clipboard history unavailable";
        clipboardList.running = true;
    }

    function copyFromHistory(id) {
        if (clipboardCopy.running || !/^\d+$/.test(id))
            return;

        const script = `
            set -e
            file=$(mktemp)
            trap 'rm -f -- "$file"' EXIT
            cliphist decode "$1" > "$file"
            wl-copy < "$file"
        `;
        clipboardCopy.session = root.clipboardSession;
        clipboardCopy.exec(["bash", "-c", script, "quickshell-clipboard", id]);
    }

    onClipboardModeChanged: {
        if (root.open && root.clipboardMode)
            root.refreshClipboard();
        else {
            root.clipboardEntries = [];
            root.clearClipboardPreviews();
        }
    }

    function runResults() {
        if (root.clipboardMode) {
            const query = (root.clipboardQuery[1] ?? "").trim().toLowerCase();
            return root.clipboardEntries.filter(entry => entry.preview.toLowerCase().includes(query)).map(entry => ({
                runAction: "cliphist-copy",
                name: entry.preview,
                comment: "Enter to copy",
                icon: entry.imageFormat ? "image" : "content_paste",
                imageFormat: entry.imageFormat,
                value: entry.id
            }));
        }

        if (root.calculatorMode) {
            const result = root.exchangeQuery ? Calculator.currencyResult(root.exchangeQuery, root.rateCache.exchangeRates) : Calculator.calculate(root.calculatorInput);
            return result ? [{
                runAction: "copy",
                name: result,
                comment: "Enter to copy · " + (root.exchangeQuery ? "Rate from " + root.rateCache.exchangeDate : root.calculatorInput),
                icon: "calculate",
                value: result
            }] : [];
        }

        const query = root.runInput.trim().toLowerCase();
        return root.runCommands.filter(command => command.name.toLowerCase().includes(query) || command.runAction.includes(query));
    }

    function emptyMessage() {
        if (!root.runMode)
            return "No apps found";
        if (root.clipboardMode) {
            if (root.clipboardEntries.length)
                return "No matching clipboard entries";
            return clipboardList.running ? "Loading clipboard history…" : root.clipboardMessage;
        }
        if (root.exchangeQuery)
            return root.rateCache.exchangeDate ? "Currency not supported" : root.ratesFailed ? "Exchange rates unavailable" : "Loading exchange rates…";
        if (root.calculatorMode)
            return root.calculatorInput ? "No calculator result" : "Try 10 km to miles or (2 + 3) * 4";
        return "No matching commands";
    }

    function filteredApps() {
        return AppSearch.results(root.appFamilies, search.text, root.expandedAppFamily, root.appLaunchCounts);
    }

    function setFamilyExpanded(id, expanded) {
        if (!id || expanded === (id === root.expandedAppFamily))
            return false;
        root.requestedAppSelection = id;
        root.expandedAppFamily = expanded ? id : "";
        return true;
    }

    function setCurrentFamilyExpanded(expanded) {
        const row = list.model.values[list.currentIndex];
        if (root.runMode || !row || (expanded && !row.variantCount))
            return false;
        return root.setFamilyExpanded(row.familyId, expanded);
    }

    function launch(entry) {
        if (!entry)
            return;

        if (entry.runAction) {
            switch (entry.runAction) {
            case "clipboard":
            case "calc":
                search.text = "> " + entry.runAction + " ";
                search.cursorPosition = search.text.length;
                search.forceActiveFocus();
                break;
            case "copy":
                Quickshell.clipboardText = entry.value;
                root.closeRequested();
                break;
            case "cliphist-copy":
                root.copyFromHistory(entry.value);
                break;
            default:
                root.openMenuRequested(entry.runAction);
            }
            return;
        }

        const app = entry.desktopEntry ?? entry;
        if (app.runInTerminal) {
            Quickshell.execDetached({
                command: ["sh", Quickshell.shellPath("modules/launch_terminal.sh")].concat(app.command),
                workingDirectory: app.workingDirectory
            });
        } else {
            app.execute();
        }

        if (app.id) {
            const count = AppSearch.usageCount(app, root.appLaunchCounts);
            const counts = Object.assign(Object.create(null), root.appLaunchCounts);
            counts[app.id] = Math.min(count + 1, Number.MAX_SAFE_INTEGER);
            root.appLaunchCounts = counts;
            usagePreferences.setValue("launchCounts", JSON.stringify(root.appLaunchCounts));
            usagePreferences.sync();
        }
        root.closeRequested();
    }

    function launchCurrent() {
        const values = list.model.values;

        if (values.length === 0)
            return;

        const index = Math.max(0, Math.min(list.currentIndex, values.length - 1));
        root.launch(values[index]);
    }

    function moveSelectionWithKeys(offset) {
        root.movingSelectionWithKeys = true;
        if (offset < 0)
            list.decrementCurrentIndex();
        else
            list.incrementCurrentIndex();
        root.movingSelectionWithKeys = false;
    }

    function positionMarker(animate) {
        markerMove.stop();
        const target = list.originY + Math.max(0, list.currentIndex) * root.rowHeight
            + (root.rowHeight - selectionMarker.height) / 2;
        if (animate && !root.reduceMotion) {
            markerMove.to = target;
            markerMove.start();
        } else {
            selectionMarker.y = target;
        }
    }

    onReduceMotionChanged: root.positionMarker(false)

    implicitWidth: 380
    implicitHeight: root.open ? root.cardHeight : 0
    opacity: root.open ? 1 : 0
    visible: root.open || opacity > 0
    enabled: root.open
    layer.enabled: visible && !root.reduceMotion
    layer.live: root.open
    clip: true

    Behavior on opacity {
        NumberAnimation {
            duration: root.reduceMotion ? 0 : root.open ? 160 : 110
            easing.type: Easing.OutCubic
        }
    }

    onOpenChanged: {
        if (root.open) {
            root.expandedAppFamily = "";
            search.text = "";
            list.currentIndex = 0;
            Qt.callLater(() => {
                if (root.open)
                    search.forceActiveFocus();
            });
        } else {
            root.clipboardEntries = [];
            root.clearClipboardPreviews();
        }
    }

    Rectangle {
        id: panelBackground

        anchors.fill: parent
        radius: 12
        color: Theme.background
        border.color: Theme.panel
        border.width: 1
        visible: !root.embedded
    }

    MIcon {
        id: searchIcon

        x: 6
        anchors.verticalCenter: search.verticalCenter
        name: "search"
        size: 15
        color: Theme.muted
    }

    TextField {
        id: search

        x: searchIcon.x + searchIcon.width + 7
        width: Math.max(0, (clearHistory.visible ? clearHistory.x - 7 : root.width - 6) - x)
        height: root.searchHeight
        padding: 0
        background: null
        font.family: root.fontFamily
        font.pixelSize: 12
        color: Theme.text
        placeholderText: "Search apps or type > for commands"
        placeholderTextColor: Theme.muted
        selectByMouse: true
        verticalAlignment: TextInput.AlignVCenter

        onTextChanged: {
            root.expandedAppFamily = "";
            root.positionMarker(false);
        }
        Keys.onUpPressed: root.moveSelectionWithKeys(-1)
        Keys.onDownPressed: root.moveSelectionWithKeys(1)
        Keys.onRightPressed: event => event.accepted = event.modifiers === Qt.NoModifier && search.cursorPosition === search.length
            && !search.selectedText && root.setCurrentFamilyExpanded(true)
        Keys.onLeftPressed: event => event.accepted = event.modifiers === Qt.NoModifier && search.cursorPosition === search.length
            && !search.selectedText && root.setCurrentFamilyExpanded(false)
        Keys.onEscapePressed: root.closeRequested()
        onAccepted: root.launchCurrent()
    }

    Rectangle {
        anchors.top: search.bottom
        width: parent.width
        height: 1
        color: Theme.panel
    }

    Button {
        id: clearHistory

        property bool failed: false
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: search.verticalCenter
        width: 84
        height: 28
        visible: root.open && root.clipboardMode && root.clipboardEntries.length > 0
        enabled: !clipboardWipe.running && !clipboardCopy.running && !clipboardList.running
        onVisibleChanged: failed = false
        text: failed ? "Retry clear" : "Clear history"
        Accessible.name: "Clear all clipboard history"
        onClicked: {
            failed = false;
            clipboardWipe.running = true;
            search.forceActiveFocus();
        }

        background: Rectangle {
            radius: 8
            color: clearHistory.hovered ? Theme.selected : Theme.panel
            border.color: clearHistory.visualFocus ? Theme.accent : Theme.selected
        }

        contentItem: Text {
            text: clearHistory.text
            color: Theme.accent
            font.family: root.fontFamily
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    ListView {
        id: list

        x: 10
        opacity: root.resultReveal
        y: search.y + search.height + 10 + (root.reduceMotion ? 0 : (root.runMode ? 6 : -6) * (1 - root.resultReveal))
        width: root.width - 20
        height: root.listHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            id: resultModel

            values: root.runMode ? root.runResults() : root.filteredApps()

            onValuesChanged: {
                const id = root.requestedAppSelection;
                root.requestedAppSelection = "";
                list.currentIndex = id ? Math.max(0, resultModel.values.findIndex(row => row.appId === id)) : 0;
                root.positionMarker(false);
            }
        }
        delegate: appDelegate
        currentIndex: 0

        Keys.onUpPressed: root.moveSelectionWithKeys(-1)
        Keys.onDownPressed: root.moveSelectionWithKeys(1)
        Keys.onRightPressed: event => event.accepted = event.modifiers === Qt.NoModifier && root.setCurrentFamilyExpanded(true)
        Keys.onLeftPressed: event => event.accepted = event.modifiers === Qt.NoModifier && root.setCurrentFamilyExpanded(false)
        Keys.onReturnPressed: root.launchCurrent()
        Keys.onEscapePressed: root.closeRequested()

        onCurrentIndexChanged: {
            if (list.currentIndex >= 0)
                list.positionViewAtIndex(list.currentIndex, ListView.Contain);
            root.positionMarker(root.movingSelectionWithKeys);
        }

        onOriginYChanged: root.positionMarker(false)

        Rectangle {
            id: selectionMarker
            parent: list.contentItem
            z: 2
            x: 2
            width: 2
            height: 16
            radius: 1
            color: Theme.accent
            visible: list.count > 0 && list.currentIndex >= 0

            NumberAnimation {
                id: markerMove
                target: selectionMarker
                property: "y"
                duration: 125
                easing.type: Easing.OutCubic
            }
        }
    }

    Text {
        id: empty

        x: 10
        opacity: root.resultReveal
        y: search.y + search.height + 10 + (root.reduceMotion ? 0 : (root.runMode ? 6 : -6) * (1 - root.resultReveal))
        width: root.width - 20
        height: root.emptyHeight
        visible: list.count === 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.family: root.fontFamily
        font.pixelSize: 12
        color: Theme.muted
        text: root.emptyMessage()
    }

    Component {
        id: appDelegate

        Item {
            id: row

            required property var modelData
            required property int index

            readonly property bool current: list.currentIndex === index
            readonly property bool runResult: !!modelData?.runAction
            readonly property bool imageEntry: modelData?.runAction === "cliphist-copy" && !!modelData.imageFormat

            width: list.width
            height: root.rowHeight

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 2
                anchors.bottomMargin: 2
                radius: 8
                color: Theme.panel
                opacity: row.current ? 1 : 0

                Behavior on opacity {
                    NumberAnimation { duration: root.reduceMotion ? 0 : 90 }
                }

            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                onEntered: list.currentIndex = row.index
                onClicked: root.launch(row.modelData)
            }

            Item {
                id: icon

                x: row.modelData?.variant ? 24 : 8
                anchors.verticalCenter: parent.verticalCenter
                width: row.imageEntry ? 40 : 24
                height: row.imageEntry ? 36 : 24

                IconImage {
                    anchors.fill: parent
                    asynchronous: true
                    visible: !row.runResult
                    source: visible ? Quickshell.iconPath(row.modelData?.icon, "image-missing") : ""
                }

                MIcon {
                    anchors.centerIn: parent
                    visible: row.runResult && thumbnail.status !== Image.Ready
                    name: visible ? (row.modelData?.icon ?? "") : ""
                    size: 21
                    color: Theme.accent
                }

                Image {
                    id: thumbnail

                    anchors.fill: parent
                    source: row.imageEntry ? root.clipboardThumbnails.find(item => item.id === row.modelData.value)?.source ?? "" : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }
            }

            ToolButton {
                id: familyToggle

                anchors.right: parent.right
                anchors.rightMargin: 5
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 30
                visible: (row.modelData?.variantCount ?? 0) > 0
                padding: 0
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: (row.modelData.expanded ? "Collapse " : "Expand ") + row.modelData.name + " variants"
                ToolTip.visible: familyToggle.hovered
                ToolTip.text: row.modelData.expanded ? "Hide variants (Left)" : "Show variants (Right)"

                onClicked: {
                    root.setFamilyExpanded(row.modelData.familyId, !row.modelData.expanded);
                    search.forceActiveFocus();
                }

                background: Rectangle {
                    color: familyToggle.hovered || familyToggle.visualFocus ? Theme.selected : "transparent"
                    radius: 6
                }

                contentItem: MIcon {
                    name: row.modelData.expanded ? "expand_less" : "expand_more"
                    size: 18
                    color: Theme.accent
                }
            }

            Item {
                anchors.left: icon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: familyToggle.visible ? familyToggle.width + 8 : 8
                anchors.top: parent.top
                anchors.topMargin: 6
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6

                Text {
                    id: nameText

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    color: Theme.text
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: row.modelData?.name ?? ""
                }

                Text {
                    id: subText

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: nameText.bottom
                    anchors.bottom: parent.bottom
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    color: Theme.muted
                    elide: Text.ElideRight
                    textFormat: Text.PlainText

                    maximumLineCount: 1
                    text: {
                        const description = row.modelData?.genericName || row.modelData?.comment || "";
                        const count = row.modelData?.variantCount ?? 0;
                        if (!count)
                            return description;
                        const variants = count + (count === 1 ? " variant" : " variants");
                        return description ? description + " · " + variants : variants;
                    }
                }
            }
        }
    }
}
