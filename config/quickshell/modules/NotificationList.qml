pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    required property var store
    required property color accent
    required property color textColor
    required property color detailColor
    required property bool reduceMotion

    readonly property int count: root.store?.count ?? 0
    readonly property int rowHeight: 48
    readonly property int rowSpacing: 4
    readonly property int removalDuration: root.reduceMotion ? 70 : 150

    Timer {
        id: lastRemoval
        interval: root.removalDuration + 16
    }

    onCountChanged: {
        if (root.count === 0)
            lastRemoval.restart();
        else
            lastRemoval.stop();
    }

    implicitHeight: Math.max(101, 42 + Math.min(3, root.count) * (root.rowHeight + root.rowSpacing))

    SystemClock {
        id: ageClock
        enabled: root.visible && root.count > 0
        precision: SystemClock.Seconds
    }

    function relativeTime(timestamp) {
        const seconds = Math.floor((ageClock.date.getTime() - timestamp) / 1000);

        if (seconds < 10)
            return "now";
        if (seconds < 60)
            return seconds + "s";
        if (seconds < 3600)
            return Math.floor(seconds / 60) + "m";
        if (seconds < 86400)
            return Math.floor(seconds / 3600) + "h";
        return Math.floor(seconds / 86400) + "d";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 17
            spacing: 8

            Text {
                font.family: "SF Pro"
                Layout.fillWidth: true
                text: "Notifications"
                color: root.detailColor
                font.pixelSize: 11
            }

            AbstractButton {
                id: clearButton

                visible: root.count > 0
                text: "Clear all"
                horizontalPadding: 5
                verticalPadding: 1
                implicitWidth: implicitContentWidth + horizontalPadding * 2
                implicitHeight: 17
                onClicked: root.store.clearAll()

                background: Rectangle {
                    radius: 5
                    color: clearButton.hovered || clearButton.visualFocus ? Theme.selected : "transparent"
                }

                contentItem: Text {
                    font.family: "SF Pro"
                    text: clearButton.text
                    color: Theme.accent
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }

        Text {
            font.family: "SF Pro"
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.count === 0 && !lastRemoval.running
            text: "No notifications"
            color: root.detailColor
            font.pixelSize: 11
        }

        ListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.count > 0 || lastRemoval.running
            clip: true
            spacing: root.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            model: root.store?.historyModel ?? null

            add: Transition {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: root.reduceMotion ? 70 : 150
                    easing.type: Easing.OutCubic
                }
            }

            removeDisplaced: Transition {
                enabled: !root.reduceMotion
                NumberAnimation {
                    property: "y"
                    duration: 150
                    easing.type: Easing.OutCubic
                }
            }

            remove: Transition {
                NumberAnimation {
                    property: "opacity"
                    to: 0
                    duration: root.removalDuration
                    easing.type: Easing.OutCubic
                }
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: 5

                contentItem: Rectangle {
                    color: Theme.border
                    radius: 2
                }
                background: Item {}
            }

            delegate: Rectangle {
                id: card

                required property int index
                required property string appName
                required property string appIcon
                required property string summary
                required property string body
                required property bool critical
                required property double time

                width: ListView.view.width - 7
                height: root.rowHeight
                radius: 10
                color: Theme.panel
                border.width: card.critical ? 1 : 0
                border.color: Theme.selected

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 7
                    anchors.rightMargin: 7
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 29
                        Layout.preferredHeight: 29
                        radius: 8
                        color: card.critical ? Theme.selected : Theme.border

                        IconImage {
                            id: appImage

                            anchors.fill: parent
                            anchors.margins: 4
                            asynchronous: true
                            source: card.appIcon ? Quickshell.iconPath(card.appIcon, true) : ""
                            visible: card.appIcon !== ""
                        }

                        MIcon {
                            anchors.centerIn: parent
                            name: card.critical ? "error" : "notifications"
                            size: 15
                            color: card.critical ? Theme.warning : Theme.accent
                            visible: !appImage.visible
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            Text {
                                font.family: "SF Pro"
                                Layout.fillWidth: true
                                text: card.appName || "Notification"
                                textFormat: Text.PlainText
                                color: root.detailColor
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }

                            Text {
                                font.family: "SF Pro"
                                text: root.relativeTime(card.time)
                                color: root.detailColor
                                font.pixelSize: 9
                            }
                        }

                        Text {
                            font.family: "SF Pro"
                            Layout.fillWidth: true
                            text: card.summary
                            textFormat: Text.PlainText
                            color: root.textColor
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Text {
                            font.family: "SF Pro"
                            Layout.fillWidth: true
                            visible: card.body !== ""
                            text: card.body
                            textFormat: Text.PlainText
                            color: root.detailColor
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    AbstractButton {
                        id: dismissButton

                        Layout.preferredWidth: 23
                        Layout.preferredHeight: 23
                        Accessible.name: "Dismiss " + (card.summary || card.appName || "notification")
                        onClicked: root.store.dismissAt(card.index)

                        background: Rectangle {
                            radius: 7
                            color: dismissButton.hovered || dismissButton.visualFocus ? Theme.border : "transparent"
                            border.width: dismissButton.visualFocus ? 1 : 0
                            border.color: root.accent
                        }

                        contentItem: MIcon {
                            name: "close"
                            size: 13
                            color: root.detailColor
                        }

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }
        }
    }
}
