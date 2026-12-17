import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A section's heading: its name in small medium type at 0.65 with a 12 px
// chevron after it, the two one button that folds the section. An optional
// icon button sits at the far end.
Item {
    id: heading
    required property var ui
    property string text
    property bool open: true
    property string actionIcon
    property string actionTooltip
    signal toggled()
    signal actionClicked()

    width: parent ? parent.width : 200
    height: visible ? ui.rowHeight + ui.s(4) : 0

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: ui.s(4)
        anchors.leftMargin: ui.s(16)
        anchors.rightMargin: ui.s(8)
        spacing: ui.s(4)
        Label {
            horizontalAlignment: Text.AlignLeft
            text: heading.text
            color: ui.muted
            font.family: ui.uiFont
            font.pixelSize: ui.small
            font.weight: Font.Medium
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.maximumWidth: heading.width - ui.s(60)
        }
        OutlineIcon {
            visible: heading.actionIcon === ""
            Layout.preferredWidth: ui.s(10)
            Layout.preferredHeight: ui.s(10)
            name: heading.open ? "chevron-down" : "chevron-right"
            color: ui.text
            opacity: headingMouse.containsMouse ? 0.65 : 0.3
        }
        Item { Layout.fillWidth: true }
        OutlineIconButton {
            visible: heading.actionIcon !== ""
            iconName: heading.actionIcon
            iconColor: ui.text
            iconSize: ui.s(10)
            implicitWidth: ui.s(22); implicitHeight: ui.s(22)
            radius: ui.radiusSmall
            tooltip: heading.actionTooltip
            onClicked: heading.actionClicked()
        }
    }
    MouseArea {
        id: headingMouse
        anchors.fill: parent
        anchors.rightMargin: heading.actionIcon !== "" ? ui.s(32) : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: heading.toggled()
    }
}
