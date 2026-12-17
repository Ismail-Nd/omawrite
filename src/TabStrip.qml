import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A local header so that each document island can have its own tabs.
// Navigation stays beside the tabs. Writing controls live on the dock.
Rectangle {
    id: strip
    required property var ui
    required property var workspace
    required property var host
    readonly property bool sidebarOpen: host.sidebarShown
    readonly property bool inspectorOpen: host.panelShown
    readonly property bool canGoBack: host.visit > 0
    readonly property bool canGoForward: host.visit + 1 < host.visits.length
    signal toggleSidebar()
    signal toggleInspector()
    signal goBack()
    signal goForward()
    signal closeTab(int index)
    onToggleSidebar: host.toggleSidebar()
    onToggleInspector: host.toggleInspector()
    onGoBack: host.navigate(-1)
    onGoForward: host.navigate(1)
    onCloseTab: index => host.closeTab(index)
    visible: !host.chromeHidden
    opacity: host.chromeOpacity
    function tabLabel(document, name) {
        return document === host.graphDocument ? qsTr("Graph") : name.replace(/\.(md|markdown)$/i, "");
    }

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property real fillScale: ui.dark ? 1 : 0.7

    color: "transparent"
    implicitHeight: ui.documentHeaderHeight

    component BarButton: OutlineIconButton {
        iconColor: strip.ui.text
        radius: height / 2
        fillScale: strip.fillScale
        implicitWidth: strip.ui.iconButton
        implicitHeight: strip.ui.iconButton
        iconSize: strip.ui.iconSize
        Layout.alignment: Qt.AlignVCenter
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: ui.gap8
        anchors.rightMargin: ui.gap8
        spacing: ui.gap4

        BarButton {
            objectName: "sidebarToggle"
            iconName: "sidebar"
            checkedLook: false
            tooltip: strip.sidebarOpen ? qsTr("Hide sidebar (Ctrl+\\)") : qsTr("Show sidebar (Ctrl+\\)")
            onClicked: strip.toggleSidebar()
        }
        BarButton {
            objectName: "backButton"
            // The arrows point the way the reader goes, so they swap with the
            // layout in a right-to-left language.
            iconName: strip.rightToLeft ? "chevron-right" : "chevron-left"
            enabled: strip.canGoBack
            tooltip: qsTr("Back (Alt+Left)")
            onClicked: strip.goBack()
        }
        BarButton {
            objectName: "forwardButton"
            iconName: strip.rightToLeft ? "chevron-left" : "chevron-right"
            enabled: strip.canGoForward
            tooltip: qsTr("Forward (Alt+Right)")
            onClicked: strip.goForward()
        }
        Item { Layout.preferredWidth: strip.ui.gap4 }

        Flickable {
            id: tabScroll
            objectName: "tabScroll"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: tabRow.width
            clip: true
            interactive: contentWidth > width
            boundsBehavior: Flickable.StopAtBounds
            readonly property bool overflowing: tabRow.width > width + 1
            Row {
                id: tabRow
                height: tabScroll.height
                spacing: strip.ui.gap6
                Repeater {
                    id: tabs
                    model: strip.workspace
                    delegate: Item {
                        id: tab
                        objectName: "tab" + index
                        required property int index
                        required property var document
                        required property string tabTitle
                        required property bool dirty
                        readonly property bool active: strip.workspace.activeIndex === index
                        readonly property bool hovered: tabMouse.containsMouse || closeButton.hovered
                        // Shrink from 180 to 96 px as tabs crowd, as Monodrive does.
                        width: Math.max(strip.ui.s(96), Math.min(strip.ui.s(180),
                            (tabScroll.width - strip.ui.s(30)) / Math.max(1, tabs.count) - strip.ui.gap6))
                        height: tabRow.height
                        Accessible.role: Accessible.PageTab
                        Accessible.name: strip.tabLabel(tab.document, tab.tabTitle)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: strip.ui.pillHeight
                            radius: height / 2
                            color: tab.active ? strip.ui.selected : tab.hovered ? strip.ui.hover : "transparent"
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
                            anchors.leftMargin: strip.ui.gap12
                            anchors.rightMargin: strip.ui.gap4
                            spacing: strip.ui.gap4
                            OutlineIcon {
                                visible: tab.document === strip.host.graphDocument
                                name: "link"
                                color: strip.ui.muted
                                Layout.preferredWidth: strip.ui.iconSize
                                Layout.preferredHeight: strip.ui.iconSize
                            }
                            Label {
                                font.weight: tab.active ? Font.Medium : Font.Normal
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                                text: strip.tabLabel(tab.document, tab.tabTitle)
                                color: tab.active ? strip.ui.text : strip.ui.muted
                                font.family: strip.ui.uiFont
                                font.pixelSize: strip.ui.small
                                elide: Text.ElideMiddle
                                textFormat: Text.PlainText
                            }
                            Item {
                                Layout.preferredWidth: strip.ui.s(16)
                                Layout.preferredHeight: strip.ui.s(16)
                                // The unsaved dot gives way to the close button
                                // under the pointer, so neither moves the name.
                                Rectangle {
                                    objectName: "modifiedDot"
                                    anchors.centerIn: parent
                                    visible: tab.dirty && !tab.hovered
                                    width: strip.ui.s(6); height: width; radius: width / 2
                                    color: tab.active ? strip.ui.text : strip.ui.icon
                                }
                                OutlineIconButton {
                                    id: closeButton
                                    anchors.fill: parent
                                    visible: tab.hovered || (tab.active && !tab.dirty)
                                    iconName: "close"; iconColor: strip.ui.text; iconSize: strip.ui.smallIconSize
                                    radius: width / 2
                                    fillScale: strip.fillScale
                                    tooltip: qsTr("Close %1 (Ctrl+W)").arg(tab.tabTitle)
                                    onClicked: strip.closeTab(tab.index)
                                }
                            }
                        }
                    }
                }
                OutlineIconButton {
                    objectName: "newTabButton"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "plus"; iconColor: strip.ui.text; radius: height / 2
                    fillScale: strip.fillScale
                    implicitWidth: strip.ui.iconButton; implicitHeight: strip.ui.iconButton; iconSize: strip.ui.smallIconSize
                    tooltip: qsTr("New tab (Ctrl+N)")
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

        BarButton {
            id: overflowButton
            objectName: "tabOverflowButton"
            visible: tabScroll.overflowing
            iconName: "chevron-down"
            iconSize: strip.ui.smallIconSize
            tooltip: qsTr("All tabs")
            onClicked: tabMenu.opened ? tabMenu.close() : tabMenu.popup(overflowButton, 0, overflowButton.height + strip.ui.gap4)
        }
        Menu {
            id: tabMenu
            objectName: "tabMenu"
            Instantiator {
                model: strip.workspace
                delegate: MenuItem {
                    required property int index
                    required property string tabTitle
                    required property bool dirty
                    required property var document
                    text: (dirty ? "● " : "") + strip.tabLabel(document, tabTitle)
                    checkable: true
                    checked: strip.workspace.activeIndex === index
                    onTriggered: strip.workspace.activeIndex = index
                }
                onObjectAdded: function(index, object) { tabMenu.insertItem(index, object); }
                onObjectRemoved: function(index, object) { tabMenu.removeItem(object); }
            }
        }

        Item { Layout.preferredWidth: strip.ui.gap8 }

        BarButton {
            objectName: "inspectorToggle"
            iconName: "panel-right"
            checkedLook: strip.inspectorOpen
            tooltip: strip.inspectorOpen ? qsTr("Hide right panel (Ctrl+Shift+I)") : qsTr("Show right panel (Ctrl+Shift+I)")
            onClicked: strip.toggleInspector()
        }
    }
}
