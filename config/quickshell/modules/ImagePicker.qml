pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel

Item {
    id: root

    required property bool open
    required property string fontFamily
    required property string folderPath
    required property string placeholder
    required property string activeName
    property bool showBaseNames: false
    property bool reduceMotion: false
    property bool folderChooserOpen: false
    property bool canChooseFolder: false
    property bool showMediaToggle: false
    property bool liveMode: false
    property string folderError: ""
    property string applyError: ""
    property string applyStatus: ""
    property var activePaths: null

    signal closeRequested()
    signal applyRequested(string path, string name)
    signal chooseFolderRequested()

    readonly property real cardWidth: root.showBaseNames ? 116 : 168
    readonly property real cardHeight: 94
    readonly property real cardRadius: 13
    readonly property real slotWidth: root.cardWidth + 12
    readonly property color activeTextColor: Theme.accent
    readonly property var selectedEntry: root.matches[view.currentIndex] ?? null
    readonly property bool folderChoiceAvailable: root.canChooseFolder && root.folderFileCount === 0
        && folderModel.status !== FolderListModel.Loading

    property var bundledFiles: []
    property var files: []
    property var matches: []
    property int folderFileCount: 0
    property real wheelRemainder: 0

    visible: opacity > 0
    enabled: root.open
    opacity: root.open ? 1 : 0
    clip: true

    Behavior on opacity {
        NumberAnimation {
            duration: root.reduceMotion ? 90 : 160
            easing.type: Easing.OutCubic
        }
    }

    function refreshFiles() {
        const entries = [];
        const count = root.folderPath && folderModel.status === FolderListModel.Ready ? folderModel.count : 0;
        const directory = root.folderPath.replace(/\/+$/, "");
        for (let index = 0; index < count; index++) {
            const path = folderModel.get(index, "filePath");
            if (path.slice(0, path.lastIndexOf("/")) !== directory)
                continue;
            const fileName = folderModel.get(index, "fileName");
            entries.push({
                fileName: fileName,
                name: root.showBaseNames ? fileName.replace(/\.[^.]+$/, "") : fileName,
                path: path,
                url: folderModel.get(index, "fileUrl")
            });
        }
        const firstFolderResults = root.folderFileCount === 0 && entries.length > 0;
        root.folderFileCount = entries.length;
        if (!root.liveMode) {
            const folderPaths = new Set(entries.map(entry => entry.path));
            entries.push(...root.bundledFiles.filter(entry => !folderPaths.has(entry.path)));
        }
        root.files = entries;
        root.filterFiles(firstFolderResults);
    }

    function folderModelUrl() {
        if (!root.folderPath)
            return "";

        return "file://" + root.folderPath.split("/").map(encodeURIComponent).join("/");
    }

    function filterFiles(resetSelection) {
        root.cancelCarouselDrag();
        const previousPath = resetSelection ? "" : root.selectedEntry?.path;
        const query = search.text.trim().toLowerCase();
        root.matches = query ? root.files.filter(entry => (entry.fileName.toLowerCase().includes(query) || entry.name.toLowerCase().includes(query))) : root.files;

        const previousIndex = previousPath ? root.matches.findIndex(entry => entry.path === previousPath) : -1;
        view.currentIndex = root.matches.length ? Math.max(0, previousIndex) : -1;
        root.centerSelection();
    }

    function startSearch() {
        if (!root.open)
            return;

        search.clear();
        root.filterFiles(true);
        root.wheelRemainder = 0;
        search.forceActiveFocus();
    }

    function moveSelection(offset) {
        if (view.count === 0)
            return;

        root.cancelCarouselDrag();
        view.currentIndex = Math.max(0, Math.min(view.count - 1, view.currentIndex + offset));
        if (root.reduceMotion)
            root.centerSelection();
    }

    function cancelCarouselDrag() {
        if (view.draggingSelection) {
            view.draggingSelection = false;
            view.cancelFlick();
        }
    }

    function centerSelection() {
        if (view.currentIndex < 0 || view.draggingSelection)
            return;
        if (view.currentIndex === 0)
            view.contentX = view.originX;
        else if (view.currentIndex === view.count - 1)
            view.contentX = view.originX + Math.max(0, view.contentWidth - view.width);
        else
            view.positionViewAtIndex(view.currentIndex, ListView.Center);
    }

    function applySelection() {
        if (root.selectedEntry)
            root.applyRequested(root.selectedEntry.path, root.selectedEntry.name);
        else if (root.folderChoiceAvailable)
            root.chooseFolderRequested();
    }

    onOpenChanged: {
        if (root.open)
            Qt.callLater(root.startSearch);
    }

    onBundledFilesChanged: Qt.callLater(root.refreshFiles)
    onLiveModeChanged: Qt.callLater(root.refreshFiles)

    onReduceMotionChanged: {
        if (root.reduceMotion) {
            root.cancelCarouselDrag();
            root.centerSelection();
        }
    }

    Component.onCompleted: {
        if (root.open)
            Qt.callLater(root.startSearch);
    }

    FolderListModel {
        id: folderModel

        folder: root.folderModelUrl()
        nameFilters: root.liveMode ? ["*.[gG][iI][fF]"]
            : root.showMediaToggle ? ["*.jpg", "*.jpeg", "*.png", "*.webp"]
            : ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif"]
        showDirs: false
        sortField: FolderListModel.Name

        onCountChanged: Qt.callLater(root.refreshFiles)
        onDataChanged: Qt.callLater(root.refreshFiles)
        onStatusChanged: Qt.callLater(root.refreshFiles)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Layout.maximumHeight: 28
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 7

            MIcon {
                name: "search"
                size: 15
                color: Theme.muted
            }

            TextField {
                id: search

                Layout.fillWidth: true
                Layout.fillHeight: true
                padding: 0
                background: null
                font.family: root.fontFamily
                font.pixelSize: 12
                color: Theme.text
                placeholderText: root.placeholder
                placeholderTextColor: Theme.muted
                selectByMouse: true
                verticalAlignment: TextInput.AlignVCenter

                onTextChanged: root.filterFiles(true)
                onAccepted: root.applySelection()

                Keys.onLeftPressed: event => {
                    event.accepted = event.modifiers === Qt.NoModifier;
                    if (event.accepted)
                        root.moveSelection(-1);
                }
                Keys.onRightPressed: event => {
                    event.accepted = event.modifiers === Qt.NoModifier;
                    if (event.accepted)
                        root.moveSelection(1);
                }
                Keys.onEscapePressed: root.closeRequested()
            }

            Rectangle {
                visible: root.showMediaToggle
                Layout.preferredWidth: mediaModes.implicitWidth + 4
                Layout.preferredHeight: 24
                radius: 8
                color: Theme.panel

                Rectangle {
                    x: mediaModes.x + (root.liveMode ? mediaModes.segmentWidth + mediaModes.spacing : 0)
                    y: mediaModes.y
                    width: mediaModes.segmentWidth
                    height: mediaModes.segmentHeight
                    radius: 6
                    color: Qt.tint(Theme.panel, Qt.alpha(Theme.accent, 0.30))

                    Behavior on x {
                        enabled: root.open && !root.reduceMotion

                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Row {
                    id: mediaModes

                    readonly property int segmentWidth: 25
                    readonly property int segmentHeight: 20

                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [{ label: "Images", icon: "image", live: false },
                            { label: "Live wallpapers (GIFs)", icon: "movie", live: true }]

                        ToolButton {
                            id: mediaMode

                            required property var modelData
                            readonly property bool selected: root.liveMode === mediaMode.modelData.live

                            implicitWidth: mediaModes.segmentWidth
                            implicitHeight: mediaModes.segmentHeight
                            padding: 0
                            text: mediaMode.modelData.label
                            Accessible.role: Accessible.RadioButton
                            Accessible.checkable: true
                            Accessible.checked: mediaMode.selected
                            ToolTip.visible: mediaMode.hovered
                            ToolTip.delay: 500
                            ToolTip.text: mediaMode.text

                            onClicked: {
                                root.liveMode = mediaMode.modelData.live;
                                search.forceActiveFocus();
                            }
                            Keys.onEscapePressed: root.closeRequested()

                            background: Rectangle {
                                radius: 6
                                color: !mediaMode.selected && mediaMode.hovered ? Theme.raised : "transparent"
                                border.color: Theme.accent
                                border.width: mediaMode.visualFocus ? 1 : 0
                            }

                            contentItem: MIcon {
                                name: mediaMode.modelData.icon
                                size: 15
                                color: mediaMode.selected ? Theme.accent : Theme.muted
                            }
                        }
                    }
                }
            }

            CheckBox {
                id: chooseFolderButton

                text: "Choose folder…"
                Accessible.name: root.liveMode ? "Choose GIF wallpaper folder" : "Choose wallpaper folder"
                visible: root.folderChoiceAvailable
                checked: root.folderChooserOpen
                nextCheckState: () => checkState
                leftPadding: 2
                rightPadding: 2
                spacing: 6
                onClicked: root.chooseFolderRequested()
                Keys.onEscapePressed: root.closeRequested()

                indicator: Rectangle {
                    x: chooseFolderButton.leftPadding
                    y: (chooseFolderButton.height - height) / 2
                    implicitWidth: 14
                    implicitHeight: 14
                    radius: 4
                    border.color: chooseFolderButton.visualFocus || chooseFolderButton.hovered
                        || chooseFolderButton.checked ? Theme.accent : Theme.muted
                    color: chooseFolderButton.checked ? Theme.accent : "transparent"
                    MIcon {
                        anchors.centerIn: parent
                        visible: chooseFolderButton.checked
                        name: "check"
                        size: 11
                        color: Theme.panel
                    }
                }

                contentItem: Text {
                    leftPadding: chooseFolderButton.indicator.width + chooseFolderButton.spacing
                    text: chooseFolderButton.text
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    color: Theme.accent
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Text {
                Layout.maximumWidth: root.width / 3
                visible: root.activeName !== ""
                text: "In use: " + root.activeName
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                font.family: root.fontFamily
                font.pixelSize: 10
                color: root.activeTextColor
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.panel
        }

        ListView {
            id: view

            property bool draggingSelection: false

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.cardHeight
            Layout.maximumWidth: view.count > 0 ? view.count * root.slotWidth : root.width
            Layout.alignment: Qt.AlignHCenter
            orientation: ListView.Horizontal
            flickableDirection: Flickable.HorizontalFlick
            flickDeceleration: 3600
            maximumFlickVelocity: root.reduceMotion ? 0 : root.slotWidth * 7
            boundsBehavior: Flickable.StopAtBounds
            snapMode: view.draggingSelection ? ListView.SnapToItem : ListView.NoSnap
            clip: true
            reuseItems: true
            cacheBuffer: Math.ceil(root.slotWidth)
            model: root.matches
            keyNavigationEnabled: false
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: (width - root.slotWidth) / 2
            preferredHighlightEnd: preferredHighlightBegin + root.slotWidth
            highlightMoveDuration: root.reduceMotion ? 0 : 220
            highlightMoveVelocity: -1
            highlight: Item {}

            onWidthChanged: {
                if (root.open) {
                    Qt.callLater(root.centerSelection);
                }
            }

            onDragStarted: view.draggingSelection = true
            onMovementEnded: {
                if (!view.draggingSelection)
                    return;

                view.draggingSelection = false;
                const start = view.originX;
                const end = start + view.contentWidth - view.width;
                if (view.contentX <= start + 1)
                    view.currentIndex = 0;
                else if (view.contentX >= end - 1)
                    view.currentIndex = view.count - 1;
                else
                    view.currentIndex = Math.floor((view.contentX + view.width / 2 - start) / root.slotWidth);
            }

            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

                onWheel: event => {
                    const pixels = event.pixelDelta.x || event.pixelDelta.y;
                    const delta = pixels || event.angleDelta.x || event.angleDelta.y;
                    const stepSize = pixels ? 48 : 120;
                    if (!delta)
                        return;

                    if (Math.sign(delta) !== Math.sign(root.wheelRemainder))
                        root.wheelRemainder = 0;
                    root.wheelRemainder += delta;
                    const steps = Math.trunc(root.wheelRemainder / stepSize);
                    if (steps) {
                        root.wheelRemainder -= steps * stepSize;
                        root.moveSelection(-steps);
                    }
                }
            }

            delegate: Item {
                id: slot

                required property int index
                required property var modelData

                readonly property real distance: Math.abs(x - (view.highlightItem?.x ?? x)) / width
                readonly property bool selected: ListView.isCurrentItem
                readonly property bool applied: root.activePaths === null ? slot.modelData.name === root.activeName
                    : root.activePaths.includes(slot.modelData.path)

                width: root.slotWidth
                height: view.height

                Rectangle {
                    id: card

                    anchors.centerIn: parent
                    width: root.cardWidth
                    height: root.cardHeight
                    radius: root.cardRadius
                    color: Theme.panel
                    scale: root.reduceMotion
                        ? (slot.selected ? 1 : 0.76)
                        : Math.max(0.73, 1 - slot.distance * 0.16)
                    opacity: root.reduceMotion
                        ? (slot.selected ? 1 : (slot.applied ? 0.8 : 0.6))
                        : Math.max(slot.applied ? 0.8 : 0.42, 1 - slot.distance * (cardMouse.containsMouse ? 0.16 : 0.25))

                    MIcon {
                        anchors.centerIn: parent
                        visible: root.liveMode
                        name: "movie"
                        size: 28
                        color: Theme.muted
                    }

                    Canvas {
                        id: preview

                        readonly property url imageUrl: slot.modelData.url
                        property url loadingUrl
                        property bool thumbnailPainted: false

                        anchors.fill: parent
                        antialiasing: true
                        opacity: !root.showMediaToggle || preview.thumbnailPainted ? 1 : 0

                        Behavior on opacity {
                            id: thumbnailFade

                            enabled: root.showMediaToggle && root.open && !root.reduceMotion

                            NumberAnimation {
                                duration: thumbnailFade.targetValue > 0 ? 140 : 0
                                easing.type: Easing.OutCubic
                            }
                        }

                        function loadThumbnail() {
                            if (preview.loadingUrl.toString() === preview.imageUrl.toString())
                                return;

                            preview.thumbnailPainted = false;
                            if (preview.loadingUrl.toString())
                                preview.unloadImage(preview.loadingUrl);

                            preview.loadingUrl = preview.imageUrl;
                            if (preview.loadingUrl.toString())
                                preview.loadImage(preview.loadingUrl, Qt.size(root.cardWidth * 2, root.cardHeight * 2));
                            preview.requestPaint();
                        }

                        onImageUrlChanged: Qt.callLater(preview.loadThumbnail)
                        onImageLoaded: preview.requestPaint()

                        onPaint: {
                            const ctx = preview.getContext("2d");
                            ctx.clearRect(0, 0, preview.width, preview.height);
                            if (!preview.imageUrl.toString() || !preview.isImageLoaded(preview.imageUrl))
                                return;

                            const image = ctx.createImageData(preview.imageUrl.toString());
                            const sx = preview.width / image.width;
                            const sy = preview.height / image.height;
                            const ratio = root.showBaseNames ? Math.min(sx, sy) : Math.max(sx, sy);
                            const width = image.width * ratio;
                            const height = image.height * ratio;
                            ctx.save();
                            ctx.beginPath();
                            ctx.roundedRect(0, 0, preview.width, preview.height, root.cardRadius, root.cardRadius);
                            ctx.clip();
                            ctx.drawImage(image, (preview.width - width) / 2, (preview.height - height) / 2, width, height);
                            ctx.restore();
                            preview.thumbnailPainted = true;
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border.width: slot.applied || slot.selected ? 1 : 0
                        border.color: slot.applied ? Theme.accent : Theme.border
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 7
                        width: appliedLabel.implicitWidth + 12
                        height: 16
                        radius: height / 2
                        visible: slot.applied
                        color: Theme.selected

                        Text {
                            id: appliedLabel

                            anchors.centerIn: parent
                            text: "IN USE"
                            color: root.activeTextColor
                            font.family: root.fontFamily
                            font.pixelSize: 9
                        }
                    }

                    MouseArea {
                        id: cardMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.moveSelection(slot.index - view.currentIndex);
                            search.forceActiveFocus();
                        }
                        onDoubleClicked: root.applyRequested(slot.modelData.path, slot.modelData.name)
                    }
                }
            }
        }

        Column {
            parent: view
            anchors.centerIn: parent
            z: 1
            visible: view.count === 0
            spacing: 7

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (folderModel.status === FolderListModel.Loading ?
                    (root.liveMode ? "Loading GIFs…" : "Loading images…") : root.files.length > 0 ? "No matches"
                    : root.liveMode ? "No GIF wallpapers found" : root.canChooseFolder ? "No wallpapers found" : "No images")
                font.family: root.fontFamily
                font.pixelSize: 11
                color: Theme.muted
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            Layout.leftMargin: 7
            Layout.rightMargin: 7

            Text {
                Layout.fillWidth: true
                text: root.folderError || root.applyError || root.applyStatus || (root.selectedEntry?.name ?? "")
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                font.family: root.fontFamily
                font.pixelSize: 11
                color: root.applyError || root.folderError ? Theme.error : Theme.secondary
            }

            Text {
                text: view.count > 0 ? (view.currentIndex + 1) + " / " + view.count : "0 / 0"
                font.family: root.fontFamily
                font.pixelSize: 10
                color: Theme.muted
            }
        }
    }
}
