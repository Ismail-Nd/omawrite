import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A 28 px sidebar row: an optional disclosure chevron, a 14 px icon at 0.55,
// the label, and a trailing count at 0.65. A 0.08 fill on hover and 0.14 for
// "you are here", inset from the sidebar's edges so highlights never touch it.
Item {
    id: row
    required property var ui
    property string label
    property string detail
    property string iconName
    property int depth: 0
    property bool expandable: false
    property bool expanded: false
    property bool current: false
    property bool dropTarget: false
    property bool emphasized: false
    // Lists without folders (the outline) leave out the chevron's column, so
    // their text lines up with the section headings.
    property bool disclosureColumn: true
    property int leadingInset: ui.s(12)
    readonly property alias hovered: mouse.containsMouse
    readonly property alias mouseArea: mouse
    signal clicked()
    signal toggled()

    implicitHeight: ui.rowHeight
    implicitWidth: 200

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: ui.s(6)
        anchors.rightMargin: ui.s(6)
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: ui.radiusSmall
        color: row.current ? ui.selected : mouse.containsMouse ? ui.hover : "transparent"
        border.width: row.dropTarget ? 2 : 0
        border.color: ui.accent
        // "You are here" carries a 2 px accent mark at the row's leading edge.
        Rectangle {
            visible: row.current
            width: 2
            height: parent.height
            radius: 1
            color: ui.accent
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: row.leadingInset + row.depth * ui.s(14)
        anchors.rightMargin: ui.s(14)
        spacing: ui.s(6)

        Item {
            Layout.preferredWidth: ui.s(12)
            Layout.preferredHeight: ui.s(12)
            visible: row.disclosureColumn && (row.expandable || row.depth > 0)
            OutlineIcon {
                anchors.fill: parent
                visible: row.expandable
                name: row.expanded ? "chevron-down" : "chevron-right"
                color: ui.text
                opacity: 0.55
            }
        }
        OutlineIcon {
            visible: row.iconName !== ""
            Layout.preferredWidth: ui.iconSize
            Layout.preferredHeight: ui.iconSize
            name: row.iconName
            color: row.current ? ui.accent : ui.text
            opacity: row.current ? 1 : 0.55
        }
        Label {
            horizontalAlignment: Text.AlignLeft
            Layout.fillWidth: true
            text: row.label
            elide: Text.ElideRight
            color: ui.text
            font.family: ui.uiFont
            font.pixelSize: ui.body
            font.weight: row.current || row.emphasized ? Font.Medium : Font.Normal
            textFormat: Text.PlainText
        }
        Label {
            visible: row.detail !== ""
            text: row.detail
            color: ui.muted
            font.family: ui.uiFont
            font.pixelSize: ui.caption
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        drag.target: row.dragTarget
        drag.threshold: Qt.styleHints.startDragDistance
        preventStealing: row.dragTarget !== null
        onPressed: function(event) { row.pressedAt(event.x, event.y); }
        onReleased: row.released()
        onClicked: function(event) {
            if (event.button === Qt.RightButton) row.contextRequested(event.x, event.y);
            else if (row.expandable) row.toggled();
            else row.clicked();
        }
    }
    property Item dragTarget: null
    signal pressedAt(real x, real y)
    signal released()
    signal contextRequested(real x, real y)
}
