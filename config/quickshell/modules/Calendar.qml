import QtQuick
import QtQuick.Controls
import QtQuick.Layouts


Item {
    id: root

    required property string fontFamily

    property date date: new Date()
    property int monthOffset: 0
    readonly property int currentMonth: date.getFullYear() * 12 + date.getMonth()
    readonly property int today: date.getDate()
    readonly property date month: new Date(Math.floor(currentMonth / 12), currentMonth % 12 + monthOffset, 1)
    readonly property var grid: buildGrid()
    onVisibleChanged: { if (!visible) monthOffset = 0; }

    readonly property color accent: Theme.accent
    readonly property color todayText: Theme.onAccent
    readonly property color weekdayColor: Theme.muted
    readonly property color dayText: Theme.text
    readonly property color dimText: Theme.muted

    readonly property real padding: 14
    readonly property real headerHeight: 22
    readonly property real weekdayHeight: 16
    readonly property real cellHeight: 32
    readonly property real cellGap: 6
    readonly property real rowGap: 4
    readonly property real gridCellWidth: (root.implicitWidth - 2 * root.padding - 6 * root.cellGap) / 7

    readonly property int gridRows: Math.max(5, Math.ceil((root.month.getDay() + root.daysInMonth()) / 7))
    readonly property real gridHeight: root.gridRows * root.cellHeight + (root.gridRows - 1) * root.rowGap

    readonly property real contentHeight:
        root.padding +
        root.headerHeight +
        10 +
        root.weekdayHeight +
        8 +
        root.gridHeight +
        root.padding

    implicitHeight: root.contentHeight
    implicitWidth: 380

    function daysInMonth() {
        return new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate();
    }

    function buildGrid() {
        const firstDay = month.getDay();
        const days = daysInMonth();
        const today = monthOffset === 0 ? root.today : 0;
        const cells = [];

        for (let i = 0; i < firstDay; i += 1)
            cells.push({ day: 0, current: false, today: false });

        for (let i = 1; i <= days; i += 1)
            cells.push({ day: i, current: true, today: i === today });

        const total = root.gridRows * 7;
        while (cells.length < total)
            cells.push({ day: 0, current: false, today: false });

        return cells;
    }

    component MonthButton: ToolButton {
        id: arrow
        focusPolicy: Qt.TabFocus
        required property int direction
        implicitWidth: 28
        implicitHeight: 24
        Accessible.name: direction < 0 ? "Previous month" : "Next month"
        onClicked: root.monthOffset += direction
        background: Rectangle {
            radius: 8
            color: arrow.down ? Theme.selected : "transparent"
            border.width: arrow.visualFocus ? 1 : 0
            border.color: Theme.accent
        }
        contentItem: MIcon { name: parent.direction < 0 ? "chevron_left" : "chevron_right"; size: 18 }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        spacing: 0


        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.headerHeight
            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(root.month, "MMMM yyyy")
                color: Theme.text
                font.family: "SF Pro Display"
                font.pixelSize: 16
            }
            MonthButton { direction: -1 }
            MonthButton { direction: 1 }
        }

        Item {
            Layout.preferredHeight: 10
        }


        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.weekdayHeight
            spacing: root.cellGap

            Repeater {
                model: ["S", "M", "T", "W", "T", "F", "S"]

                Text {
                    Layout.fillWidth: true
                    text: modelData
                    color: root.weekdayColor
                    horizontalAlignment: Text.AlignHCenter
                    font.family: root.fontFamily
                    font.pixelSize: 10
                }
            }
        }

        Item {
            Layout.preferredHeight: 8
        }


        Grid {
            id: monthGrid

            Layout.fillWidth: true
            Layout.preferredHeight: root.gridHeight
            columns: 7
            columnSpacing: root.cellGap
            rowSpacing: root.rowGap

            Repeater {
                model: root.grid

                Rectangle {
                    width: root.gridCellWidth
                    height: root.cellHeight
                    radius: height / 2
                    color: modelData.today ? root.accent : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: modelData.day > 0 ? String(modelData.day) : ""
                        color: modelData.today ? root.todayText : (modelData.current ? root.dayText : root.dimText)
                        font.family: root.fontFamily
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
