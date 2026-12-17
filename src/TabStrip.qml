import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The top bar: the sidebar's button, the open documents as thin tabs, and at
// the far end the palette and the inspector. A tab is a 24 px pill: 0.14 fill
// and medium ink for the active one, none and 0.65 ink for the rest, with a
// close button that shows on hover or while the document has unsaved changes.
Rectangle {
    id: strip
    required property var ui
    required property var workspace
    property bool sidebarOpen: true
    property bool inspectorOpen: false
    signal toggleSidebar()
    signal toggleInspector()
    signal openPalette()
    signal closeTab(int index)

    color: ui.page
    implicitHeight: ui.barHeight

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: ui.s(6)
        anchors.rightMargin: ui.s(6)
        spacing: ui.s(4)

        OutlineIconButton {
            objectName: "sidebarToggle"
            iconName: "sidebar"; iconColor: ui.text; radius: ui.radiusSmall
            implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
            checkedLook: false
            tooltip: strip.sidebarOpen ? qsTr("Hide sidebar · Ctrl+\\") : qsTr("Show sidebar · Ctrl+\\")
            onClicked: strip.toggleSidebar()
        }

        Flickable {
            id: tabScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: tabRow.width
            clip: true
            interactive: contentWidth > width
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: tabRow
                height: tabScroll.height
                spacing: ui.s(2)
                Repeater {
                    id: tabs
                    model: strip.workspace
                    delegate: Item {
                        id: tab
                        required property int index
                        required property string tabTitle
                        required property bool dirty
                        readonly property bool active: strip.workspace.activeIndex === index
                        // Shrink from 180 to 96 px as tabs crowd, as Monodrive does.
                        width: Math.max(ui.s(96), Math.min(ui.s(180), (tabScroll.width - ui.s(30)) / Math.max(1, tabs.count) - ui.s(2)))
                        height: tabRow.height
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: ui.s(24)
                            radius: ui.radiusSmall
                            color: tab.active ? ui.selected : tabMouse.containsMouse ? ui.hover : "transparent"
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: function(event) {
                                if (event.button === Qt.MiddleButton) strip.closeTab(tab.index);
                                else strip.workspace.activeIndex = tab.index;
                            }
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: ui.s(10)
                            anchors.rightMargin: ui.s(3)
                            spacing: ui.s(4)
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                                text: tab.tabTitle.replace(/\.(md|markdown)$/i, "")
                                color: tab.active ? ui.text : ui.muted
                                font.family: ui.uiFont
                                font.pixelSize: ui.small
                                font.weight: tab.active ? Font.Medium : Font.Normal
                                elide: Text.ElideMiddle
                                textFormat: Text.PlainText
                            }
                            Item {
                                Layout.preferredWidth: ui.s(18)
                                Layout.preferredHeight: ui.s(18)
                                // The unsaved dot gives way to the close button
                                // under the pointer, so neither moves the name.
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: tab.dirty && !tabMouse.containsMouse && !closeButton.hovered
                                    width: ui.s(6); height: width; radius: width / 2
                                    color: tab.active ? ui.text : ui.icon
                                }
                                OutlineIconButton {
                                    id: closeButton
                                    anchors.fill: parent
                                    visible: tabMouse.containsMouse || hovered || (tab.active && !tab.dirty)
                                    iconName: "close"; iconColor: ui.text; iconSize: ui.s(12)
                                    radius: ui.radiusSmall
                                    tooltip: qsTr("Close %1 · Ctrl+W").arg(tab.tabTitle)
                                    onClicked: strip.closeTab(tab.index)
                                }
                            }
                        }
                    }
                }
                OutlineIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "plus"; iconColor: ui.text; radius: ui.radiusSmall
                    implicitWidth: ui.s(24); implicitHeight: ui.s(24); iconSize: ui.s(12)
                    tooltip: qsTr("New tab · Ctrl+N")
                    onClicked: strip.workspace.newTab()
                }
            }
            function revealActive() {
                const tab = tabRow.children[strip.workspace.activeIndex];
                if (!tab) return;
                if (tab.x < contentX) contentX = tab.x;
                else if (tab.x + tab.width > contentX + width) contentX = Math.min(tab.x + tab.width - width, Math.max(0, contentWidth - width));
            }
            Connections { target: strip.workspace; function onActiveChanged() { Qt.callLater(tabScroll.revealActive); } }
        }

        OutlineIconButton {
            objectName: "paletteButton"
            iconName: "command"; iconColor: ui.text; radius: ui.radiusSmall
            implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
            tooltip: qsTr("Commands · Ctrl+Shift+P")
            onClicked: strip.openPalette()
        }
        OutlineIconButton {
            objectName: "inspectorToggle"
            iconName: "panel-right"; iconColor: ui.text; radius: ui.radiusSmall
            implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
            checkedLook: strip.inspectorOpen
            tooltip: strip.inspectorOpen ? qsTr("Hide inspector · Ctrl+Shift+I") : qsTr("Show inspector · Ctrl+Shift+I")
            onClicked: strip.toggleInspector()
        }
    }
}
