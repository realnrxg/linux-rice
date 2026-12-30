import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

Item {
    id: root

    required property string fontFamily

    readonly property real headerHeight: 16
    readonly property real trayButtonSize: 34
    readonly property real traySpacing: 6

    property var trayItems: SystemTray.items.values.filter(item => item && item.icon)

    implicitHeight: trayLayout.implicitHeight

    readonly property int trayCount: root.trayItems.length
    readonly property bool sniMenuOpen: menuAnchor.visible

    function openAppMenu(item, itemDelegate) {
        if (!item || !item.hasMenu)
            return;

        menuAnchor.menu = item.menu;
        menuAnchor.anchor.item = itemDelegate;
        menuAnchor.open();
    }

    QsMenuAnchor {
        id: menuAnchor

        anchor.window: root.QsWindow.window
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.adjustment: PopupAdjustment.FlipY | PopupAdjustment.SlideX | PopupAdjustment.SlideY
    }

    ColumnLayout {
        id: trayLayout

        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.headerHeight
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: "System Tray"
                color: Theme.secondary
                font.family: "SF Pro Display"
                font.pixelSize: 11
                elide: Text.ElideRight
            }

            Text {
                text: String(root.trayCount)
                color: Theme.muted
                font.family: root.fontFamily
                font.pixelSize: 11
            }

            Text {
                text: "  \u2190 / \u2192"
                color: Theme.border
                font.family: root.fontFamily
                font.pixelSize: 10
            }
        }

        Item {
            visible: root.trayCount > 0
            Layout.fillWidth: true
            Layout.preferredHeight: trayFlow.implicitHeight
            Layout.topMargin: 6

            Flow {
                id: trayFlow

                anchors.fill: parent
                spacing: root.traySpacing
                layoutDirection: Qt.LeftToRight

                Repeater {
                    model: root.trayItems

                    delegate: Item {
                        id: trayItem

                        required property var modelData
                        required property int index

                        readonly property bool needsAttention: modelData.status === Status.NeedsAttention

                        width: root.trayButtonSize
                        height: root.trayButtonSize

                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: trayMouse.containsMouse ? Theme.panel : "transparent"
                            border.width: 1
                            border.color: trayMouse.containsMouse ? Theme.border : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 90
                                }
                            }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            asynchronous: true
                            implicitSize: 22
                            source: modelData.icon
                        }

                        Rectangle {
                            visible: parent.needsAttention
                            anchors.top: parent.top
                            anchors.topMargin: 4
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            width: 5
                            height: 5
                            radius: 2.5
                            color: Theme.text
                        }

                        MouseArea {
                            id: trayMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    if (modelData.hasMenu)
                                        root.openAppMenu(modelData, trayItem);
                                    else
                                        modelData.activate();
                                } else if (mouse.button === Qt.MiddleButton) {
                                    modelData.secondaryActivate();
                                } else if (modelData.hasMenu && modelData.onlyMenu) {
                                    root.openAppMenu(modelData, trayItem);
                                } else {
                                    modelData.activate();
                                }
                            }
                            onWheel: wheel => {
                                const delta = wheel.angleDelta.y > 0 ? 1 : -1;
                                modelData.scroll(delta, false);
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: root.trayCount === 0
            Layout.fillWidth: true
            Layout.preferredHeight: root.trayButtonSize
            Layout.topMargin: 6
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: root.fontFamily
            font.pixelSize: 12
            color: Theme.muted
            text: "No tray items"
        }

    }
}
