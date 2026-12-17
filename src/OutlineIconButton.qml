import QtQuick
import QtQuick.Controls

Button {
    id: control
    property string iconName
    property color iconColor: "#909191"
    property string tooltip
    implicitWidth: 32
    implicitHeight: 32
    padding: 8
    focusPolicy: Qt.NoFocus
    Accessible.name: tooltip
    ToolTip.visible: hovered && tooltip.length > 0
    ToolTip.text: tooltip
    ToolTip.delay: 450
    background: Rectangle {
        color: control.iconColor
        opacity: control.down ? 0.14 : control.hovered ? 0.07 : 0
    }
    contentItem: Item {
        OutlineIcon {
            anchors.centerIn: parent
            width: 16
            height: 16
            name: control.iconName
            color: control.iconColor
            opacity: control.enabled ? (control.hovered ? 1 : 0.7) : 0.3
        }
    }
}
