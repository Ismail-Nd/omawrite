import QtQuick
import QtQuick.Controls

// A small list at the caret, for the [[ link picker and the / insert menu.
// The editor keeps the focus and steers it: ↑ ↓ move, ↩ or Tab picks, Esc
// closes. On the floating surface under a hairline, 28 px rows, at most
// eight in view.
Popup {
    id: popover
    required property var ui
    // [{ title, detail, icon }]; icon and detail may be empty.
    property var rows: []
    property int currentIndex: 0
    signal picked(int index)

    modal: false
    focus: false
    closePolicy: Popup.CloseOnPressOutsideParent
    padding: ui.s(6)
    width: ui.s(280)
    readonly property int gap: ui.s(2)
    readonly property int visibleRows: Math.min(rows.length, 8)
    height: visibleRows * ui.rowHeight + Math.max(0, visibleRows - 1) * gap + topPadding + bottomPadding
    enter: Transition {}
    exit: Transition {}

    function move(step) {
        if (rows.length === 0) return;
        currentIndex = (currentIndex + step + rows.length) % rows.length;
    }
    onRowsChanged: currentIndex = rows.length > 0 ? Math.min(currentIndex, rows.length - 1) : 0

    background: Rectangle {
        color: popover.ui.floating
        radius: popover.ui.radiusCard
        border.color: popover.ui.outline
        border.width: 1
    }

    contentItem: ListView {
        id: list
        objectName: "popoverList"
        // A popup doesn't inherit the window's mirroring; its content does.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        clip: true
        spacing: popover.gap
        model: popover.rows
        currentIndex: popover.currentIndex
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: ListView.view.width
            height: popover.ui.rowHeight
            radius: popover.ui.radiusSmall
            color: index === popover.currentIndex ? popover.ui.selected
                 : rowHover.hovered ? popover.ui.hover : "transparent"

            HoverHandler { id: rowHover }
            TapHandler { onTapped: popover.picked(row.index) }

            OutlineIcon {
                id: rowIcon
                visible: (row.modelData.icon || "") !== ""
                name: row.modelData.icon || ""
                color: popover.ui.icon
                width: popover.ui.s(16)
                height: width
                anchors.left: parent.left
                anchors.leftMargin: popover.ui.s(8)
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                anchors.left: rowIcon.visible ? rowIcon.right : parent.left
                anchors.leftMargin: popover.ui.s(8)
                anchors.right: detail.left
                anchors.rightMargin: popover.ui.s(8)
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.title
                color: popover.ui.text
                font.family: popover.ui.uiFont
                font.pixelSize: popover.ui.body
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                textFormat: Text.PlainText
            }
            Label {
                id: detail
                anchors.right: parent.right
                anchors.rightMargin: popover.ui.s(8)
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, row.width * 0.45)
                text: row.modelData.detail || ""
                color: popover.ui.muted
                font.family: popover.ui.uiFont
                font.pixelSize: popover.ui.small
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }
        }
    }
}
