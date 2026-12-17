import QtQuick
import QtQuick.Controls

// A status bar icon button: a 14 px stroke icon that comes to full ink under
// the pointer, with a 28 px hit area around its 16 px box. Its colour is the
// muted text already, so at rest it keeps 0.85 of that rather than 0.55.
Item {
    id: control

    property string iconName
    property color iconColor: "#666666"
    property string tooltip

    signal clicked()

    width: 16
    height: 16

    Accessible.role: Accessible.Button
    Accessible.name: tooltip
    ToolTip.visible: hitArea.containsMouse && tooltip.length > 0
    ToolTip.text: tooltip
    ToolTip.delay: 450

    OutlineIcon {
        anchors.centerIn: parent
        width: 14
        height: 14
        name: control.iconName
        color: control.iconColor
        opacity: !control.enabled ? 0.3 : hitArea.containsMouse ? 1 : 0.85
    }

    MouseArea {
        id: hitArea
        anchors.centerIn: parent
        width: 28
        height: 28
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: control.clicked()
    }
}
