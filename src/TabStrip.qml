import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The top bar (spec §4), 40 px, with no formatting in it: the sidebar's
// button, back and forward through the notes this window visited, the open
// notes as pill tabs, then at the far end the Live · Source · Read switch,
// the right panel's button and the note's ⋯ menu.
//
// A tab is a 24 px pill, 180 px wide shrinking to 96: a 0.14 fill and full ink
// for the active one, none and 0.65 ink for the rest, 0.08 under the pointer.
// The close × sits in a 16 px circle on hover and on the active tab; a 6 px
// dot takes its place while the note has unsaved changes, until hovered.
// When the tabs no longer fit they scroll, and a ⌄ button lists them all.
Rectangle {
    id: strip
    required property var ui
    required property var workspace
    property bool sidebarOpen: true
    property bool inspectorOpen: false
    property bool canGoBack: false
    property bool canGoForward: false
    property string viewMode: "live"
    readonly property alias noteMenuAnchor: noteMenuButton
    signal toggleSidebar()
    signal toggleInspector()
    signal goBack()
    signal goForward()
    signal viewModeRequested(string mode)
    signal openNoteMenu()
    signal closeTab(int index)

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property real fillScale: ui.dark ? 1 : 0.7

    color: ui.page
    implicitHeight: ui.barHeight

    component BarButton: OutlineIconButton {
        iconColor: strip.ui.text
        radius: strip.ui.radiusSmall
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
                        required property string tabTitle
                        required property bool dirty
                        readonly property bool active: strip.workspace.activeIndex === index
                        readonly property bool hovered: tabMouse.containsMouse || closeButton.hovered
                        // Shrink from 180 to 96 px as tabs crowd, as Monodrive does.
                        width: Math.max(strip.ui.s(96), Math.min(strip.ui.s(180),
                            (tabScroll.width - strip.ui.s(30)) / Math.max(1, tabs.count) - strip.ui.gap6))
                        height: tabRow.height
                        Accessible.role: Accessible.PageTab
                        Accessible.name: tab.tabTitle
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: strip.ui.tabHeight
                            radius: strip.ui.radiusSmall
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
                            anchors.leftMargin: strip.ui.gap8
                            anchors.rightMargin: strip.ui.gap4
                            spacing: strip.ui.gap4
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                                text: tab.tabTitle.replace(/\.(md|markdown)$/i, "")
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
                    iconName: "plus"; iconColor: strip.ui.text; radius: strip.ui.radiusSmall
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
                    text: (dirty ? "● " : "") + tabTitle.replace(/\.(md|markdown)$/i, "")
                    checkable: true
                    checked: strip.workspace.activeIndex === index
                    onTriggered: strip.workspace.activeIndex = index
                }
                onObjectAdded: function(index, object) { tabMenu.insertItem(index, object); }
                onObjectRemoved: function(index, object) { tabMenu.removeItem(object); }
            }
        }

        Item { Layout.preferredWidth: strip.ui.gap8 }

        // Live · Source · Read: a 24 px track at the button fill with the
        // chosen segment raised.
        Rectangle {
            id: modeSwitch
            objectName: "viewModeSwitch"
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: strip.ui.tabHeight
            implicitWidth: modeRow.implicitWidth + 2 * strip.ui.gap2
            radius: strip.ui.radiusSmall
            color: strip.ui.rest
            Accessible.role: Accessible.PageTabList
            Row {
                id: modeRow
                anchors.centerIn: parent
                spacing: 0
                Repeater {
                    model: [
                        { mode: "live", label: qsTr("Live"), key: qsTr("Live preview (Ctrl+E)") },
                        { mode: "source", label: qsTr("Source"), key: qsTr("Markdown source (Ctrl+E)") },
                        { mode: "read", label: qsTr("Read"), key: qsTr("Reading view") }
                    ]
                    delegate: Rectangle {
                        id: segment
                        required property var modelData
                        objectName: "viewMode_" + modelData.mode
                        readonly property bool chosen: strip.viewMode === modelData.mode
                        width: Math.max(strip.ui.s(52), segmentLabel.implicitWidth + 2 * strip.ui.gap8)
                        height: strip.ui.tabHeight - 2 * strip.ui.gap2
                        radius: Math.min(strip.ui.radiusSmall, strip.ui.s(3))
                        color: chosen ? strip.ui.raised : "transparent"
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label
                        Accessible.checked: chosen
                        // The design language's raised shadow, y 1 blur 2,
                        // drawn as a one-pixel line under the segment.
                        Rectangle {
                            visible: segment.chosen
                            z: -1
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 1
                            width: parent.width; height: parent.height
                            radius: parent.radius
                            color: Qt.rgba(0, 0, 0, strip.ui.dark ? 0.3 : 0.12)
                        }
                        Label {
                            id: segmentLabel
                            anchors.centerIn: parent
                            text: segment.modelData.label
                            color: segment.chosen || segmentMouse.containsMouse ? strip.ui.text : strip.ui.muted
                            font.family: strip.ui.uiFont
                            font.pixelSize: strip.ui.small
                            font.weight: segment.chosen ? Font.Medium : Font.Normal
                            textFormat: Text.PlainText
                        }
                        MouseArea {
                            id: segmentMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: strip.viewModeRequested(segment.modelData.mode)
                        }
                        ToolTip.visible: segmentMouse.containsMouse
                        ToolTip.text: modelData.key
                        ToolTip.delay: 450
                    }
                }
            }
        }

        Item { Layout.preferredWidth: strip.ui.gap4 }

        BarButton {
            objectName: "inspectorToggle"
            iconName: "panel-right"
            checkedLook: strip.inspectorOpen
            tooltip: strip.inspectorOpen ? qsTr("Hide right panel (Ctrl+Shift+I)") : qsTr("Show right panel (Ctrl+Shift+I)")
            onClicked: strip.toggleInspector()
        }
        BarButton {
            id: noteMenuButton
            objectName: "noteMenuButton"
            iconName: "more"
            tooltip: qsTr("Note menu")
            onClicked: strip.openNoteMenu()
        }
    }
}
