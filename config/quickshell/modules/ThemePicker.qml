pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root
    readonly property bool busy: applyTheme.running

    required property bool open
    required property string fontFamily
    property bool reduceMotion: false

    signal closeRequested()
    property int panelSession: 0
    property string applyError: ""

    Process {
        id: applyTheme
        property int session
        property string requestedId
        stdout: StdioCollector { id: result; waitForEnd: true }
        onExited: code => {
            if (code === 0) {
                Theme.rememberDesktopPreset(requestedId);
                if (root.open && session === root.panelSession)
                    root.closeRequested();
            } else {
                if (code === 2)
                    Theme.rememberDesktopPreset("");
                root.applyError = result.text.trim() || "Could not apply the desktop theme";
            }
        }
    }

    readonly property var matches: {
        const query = search.text.trim().toLowerCase().replace(/-/g, " ");
        return query ? Theme.options.filter(option => option.name.toLowerCase().includes(query)
            || option.id.replace(/-/g, " ").includes(query)) : Theme.options;
    }

    readonly property int rowHeight: 41
    readonly property int expandedHeight: 72
    readonly property int visibleRows: Math.min(7, matches.length)

    implicitHeight: 35 + (visibleRows ? (visibleRows - 1) * rowHeight + expandedHeight : rowHeight) + (status.visible ? status.implicitHeight + 6 : 0)
    opacity: root.open ? 1 : 0
    visible: opacity > 0
    enabled: root.open
    clip: true

    Behavior on opacity {
        NumberAnimation {
            duration: root.reduceMotion ? 90 : 160
            easing.type: Easing.OutCubic
        }
    }

    function focusPicker() {
        if (!root.open)
            return;
        search.clear();
        const active = Theme.options.findIndex(option => option.id === Theme.currentId);
        list.currentIndex = list.count ? Math.max(0, active) : -1;
        search.forceActiveFocus();
    }

    function apply(index) {
        const option = root.matches[index];
        if (!root.open || !option || applyTheme.running)
            return;
        list.currentIndex = index;
        root.applyError = "";
        applyTheme.session = root.panelSession;
        applyTheme.requestedId = option.id;
        applyTheme.exec(["python3", "-I", Quickshell.shellPath("modules/apply_desktop_theme.py"), JSON.stringify(option),
            Quickshell.instanceId, root.reduceMotion ? "instant" : "animate"]);
    }

    onOpenChanged: {
        root.panelSession++;
        if (root.open) {
            root.applyError = "";
            Qt.callLater(root.focusPicker);
        }
    }

    Component.onCompleted: {
        if (root.open)
            Qt.callLater(root.focusPicker);
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Layout.maximumHeight: 28
            Layout.leftMargin: 6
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
                placeholderText: "Search themes..."
                placeholderTextColor: Theme.muted
                Accessible.name: "Search themes"
                selectByMouse: true
                onAccepted: root.apply(list.currentIndex)
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onEscapePressed: root.closeRequested()
            }
        }

        Text {
            id: status
            Layout.fillWidth: true
            visible: text !== ""
            text: applyTheme.running ? "Applying system theme…" : root.applyError
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: root.applyError ? Theme.error : Theme.secondary
            font.family: root.fontFamily
            font.pixelSize: 12
        }

        ListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.matches
            onModelChanged: currentIndex = root.matches.length ? 0 : -1
            cacheBuffer: root.visibleRows * root.expandedHeight
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: root.open

            Accessible.name: "Themes"

            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onReturnPressed: root.apply(list.currentIndex)
            Keys.onEnterPressed: root.apply(list.currentIndex)
            Keys.onEscapePressed: root.closeRequested()

            onCurrentIndexChanged: {
                if (list.currentIndex >= 0)
                    list.positionViewAtIndex(list.currentIndex, ListView.Contain);
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "No matching themes"
                font.family: root.fontFamily
                font.pixelSize: 12
                color: Theme.muted
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            delegate: ItemDelegate {
                id: row

                required property var modelData
                required property int index

                readonly property bool activeTheme: row.modelData.id === Theme.currentId
                readonly property bool highlightedRow: ListView.isCurrentItem

                width: list.width - (list.contentHeight > list.height ? 9 : 0)
                property real reveal: highlightedRow ? 1 : 0
                Behavior on reveal {
                    NumberAnimation { duration: root.reduceMotion ? 0 : 170; easing.type: Easing.OutCubic }
                }
                height: root.rowHeight + (root.expandedHeight - root.rowHeight) * reveal
                padding: 9
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                text: row.modelData.name

                Accessible.name: row.text
                Accessible.description: row.activeTheme ? "Current theme" : ""
                onClicked: root.apply(row.index)

                background: ClippingRectangle {
                    anchors.fill: parent
                    anchors.topMargin: 1
                    anchors.bottomMargin: 1
                    radius: 9
                    color: row.hovered ? Theme.panel : Theme.background

                    Rectangle {
                        anchors.fill: parent
                        layer.enabled: true
                        opacity: row.reveal
                        color: Theme.raised

                        Image {
                            id: wallpaper
                            anchors.right: parent.right
                            width: parent.width * 0.55
                            height: parent.height
                            source: Qt.resolvedUrl("../wallpapers/previews/" + row.modelData.id + ".jpg")
                            sourceSize: Qt.size(448, 252)
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                        }
                        Rectangle {
                            anchors.fill: wallpaper
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Theme.raised }
                                GradientStop { position: 0.8; color: Qt.alpha(Theme.raised, 0) }
                            }
                        }
                    }
                }

                contentItem: Item {
                    id: body
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        radius: 6
                        opacity: 1 - row.reveal
                        color: row.modelData.panel
                        Rectangle {
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: row.modelData.accent
                        }
                    }
                    Text {
                        id: themeName
                        x: 28 * (1 - row.reveal)
                        y: (parent.height - height) / 2 - 9 * row.reveal
                        width: Math.max(0, parent.width * 0.55 - x - 20)
                        text: row.text
                        textFormat: Text.PlainText
                        color: Theme.text
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 13
                    }

                    Row {
                        id: dots
                        x: (parent.width - width) * (1 - row.reveal)
                        y: (parent.height - height) / 2 + 11 * row.reveal
                        spacing: 3
                        Repeater {
                            model: [row.modelData.background, row.modelData.panel, row.modelData.text, row.modelData.accent]

                            Rectangle {
                                required property string modelData

                                width: 8 + 2 * row.reveal
                                height: width
                                radius: width / 2
                                color: modelData
                                border.color: Theme.border
                            }
                        }
                    }

                    MIcon {
                        x: themeName.x + Math.min(themeName.contentWidth, themeName.width) + 4
                        anchors.verticalCenter: themeName.verticalCenter
                        visible: row.activeTheme
                        name: "check"
                        size: 17
                        color: Theme.accent
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "No matching themes"
                color: Theme.secondary
                font.family: root.fontFamily
                font.pixelSize: 12
            }
        }
    }
}
