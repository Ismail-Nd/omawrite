import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import QtQuick.Window

ApplicationWindow {
    id: window
    width: 1280
    height: 820
    minimumWidth: 720
    minimumHeight: 520
    visible: true
    readonly property var workspace: backend.workspace()
    readonly property var current: workspace.activeBackend || backend
    readonly property color pageColor: current.themeBackground
    readonly property color textColor: current.themeForeground
    readonly property color accentColor: current.themeAccent
    property bool sidebarVisible: true
    property bool closingAll: false
    property bool closeConfirmed: false
    title: (current.modified ? "* " : "") + current.fileName + " — Omawrite"
    color: pageColor
    Material.theme: current.darkMode ? Material.Dark : Material.Light
    Material.accent: accentColor

    function toggleFullScreen() {
        visibility = visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen;
    }
    function requestTabClose(index) {
        workspace.activeIndex = index;
        const pane = documents.itemAt(index);
        if (pane) pane.requestClose();
    }
    function moveNote(source, destination) {
        if (!workspace.moveFile(source, destination)) errorDialog.open();
    }
    function finishTabClose(index) {
        workspace.removeTab(index);
        if (closingAll) Qt.callLater(closeNext);
        else if (workspace.rowCount() === 0) workspace.newTab();
    }
    function closeNext() {
        if (workspace.rowCount() === 0) {
            closeConfirmed = true;
            close();
        } else requestTabClose(0);
    }
    onClosing: function(event) {
        if (closeConfirmed) return;
        event.accepted = false;
        closingAll = true;
        closeNext();
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: { closingAll = false; requestTabClose(workspace.activeIndex); } }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: workspace.activeIndex = (workspace.activeIndex + 1) % documents.count }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: workspace.activeIndex = (workspace.activeIndex + documents.count - 1) % documents.count }
    Shortcut { sequence: "Ctrl+Shift+O"; onActivated: folderDialog.open() }
    Shortcut { sequence: "Ctrl+\\"; onActivated: sidebarVisible = !sidebarVisible }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: backend.newWindow() }

    Dialogs.FolderDialog {
        id: folderDialog
        title: "Choose your notes folder"
        currentFolder: workspace.folder
        onAccepted: workspace.folder = selectedFolder
    }
    Dialog {
        id: createDialog
        property bool directory: false
        title: directory ? "New folder" : "New note"
        modal: true
        anchors.centerIn: parent
        width: Math.min(460, window.width - 40)
        standardButtons: Dialog.Ok | Dialog.Cancel
        closePolicy: Popup.CloseOnEscape
        onOpened: { nameField.text = ""; nameField.forceActiveFocus(); }
        onAccepted: {
            if (!workspace.createEntry(nameField.text, directory)) errorDialog.open();
        }
        contentItem: ColumnLayout {
            TextField {
                id: nameField
                Layout.fillWidth: true
                placeholderText: createDialog.directory ? "Projects" : "Projects/meeting-notes.md"
                onAccepted: createDialog.accept()
            }
            Label { text: "Relative to your notes folder. Subfolders are welcome."; wrapMode: Text.Wrap; Layout.fillWidth: true; opacity: 0.65 }
        }
    }
    Dialog {
        id: errorDialog
        title: "Could not complete action"
        modal: true
        anchors.centerIn: parent
        standardButtons: Dialog.Ok
        Label { text: workspace.status; width: Math.min(400, window.width - 80); wrapMode: Text.Wrap }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            id: sidebar
            visible: window.sidebarVisible
            Layout.preferredWidth: Math.min(260, window.width * 0.3)
            Layout.fillHeight: true
            color: Qt.tint(window.pageColor, Qt.rgba(0.5, 0.5, 0.5, 0.045))
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "NOTES"; color: window.textColor; font.pixelSize: 11; font.bold: true; Layout.fillWidth: true; opacity: 0.6 }
                    OutlineIconButton { iconName: "plus"; iconColor: window.textColor; tooltip: "New note"; enabled: workspace.folder.toString() !== ""; Accessible.name: "New note"; ToolTip.visible: hovered; ToolTip.text: "New note"; onClicked: { createDialog.directory = false; createDialog.open(); } }
                    OutlineIconButton { iconName: "folder-plus"; iconColor: window.textColor; tooltip: "New folder"; enabled: workspace.folder.toString() !== ""; Accessible.name: "New folder"; ToolTip.visible: hovered; ToolTip.text: "New folder"; onClicked: { createDialog.directory = true; createDialog.open(); } }
                }
                Button {
                    id: rootFolderButton
                    objectName: "rootFolderButton"
                    Layout.fillWidth: true
                    highlighted: rootFolderDrop.containsDrag
                    DropArea {
                        id: rootFolderDrop
                        anchors.fill: parent
                        keys: ["omawrite/note"]
                        onDropped: function(drop) {
                            const source = drop.source.sourcePath;
                            const destination = workspace.folderPath;
                            drop.acceptProposedAction();
                            Qt.callLater(window.moveNote, source, destination);
                        }
                    }
                    text: workspace.folderName || "Choose notes folder…"
                    flat: true
                    onClicked: folderDialog.open()
                    ToolTip.visible: hovered
                    ToolTip.text: workspace.folderPath ? workspace.folderPath + "\nDrop a note here to move it to the top level" : "Select a folder; you can switch it anytime"
                }
                TextField {
                    id: fileFilter
                    Layout.fillWidth: true
                    placeholderText: "Filter visible files…"
                    visible: workspace.folder.toString() !== ""
                    Accessible.name: "Filter files"
                }
                ListView {
                    id: fileTree
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: workspace.files
                    ScrollBar.vertical: ScrollBar {}
                    delegate: ItemDelegate {
                        id: fileRow
                        objectName: "fileRow:" + modelData.name
                        required property var modelData
                        readonly property bool matches: fileFilter.text === "" || modelData.directory || modelData.name.toLowerCase().indexOf(fileFilter.text.toLowerCase()) >= 0
                        width: fileTree.width
                        height: matches ? 32 : 0
                        visible: matches
                        leftPadding: 8 + modelData.depth * 16
                        contentItem: RowLayout {
                            spacing: 6
                            OutlineIcon {
                                width: 12; height: 12
                                Layout.preferredWidth: 12; Layout.preferredHeight: 12
                                name: modelData.expanded ? "chevron-down" : "chevron-right"
                                color: window.textColor
                                opacity: modelData.directory ? 0.55 : 0
                            }
                            OutlineIcon {
                                Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                name: modelData.directory ? "folder" : "file"
                                color: window.textColor; opacity: 0.55
                            }
                            Label {
                                text: modelData.name; font.pixelSize: 12; color: window.textColor
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                        }
                        highlighted: !modelData.directory && modelData.url.toString() === window.current.fileUrl.toString()
                        font.pixelSize: 12
                        background: Rectangle {
                            color: window.textColor
                            opacity: folderDrop.containsDrag ? 0.22 : fileRow.highlighted ? 0.12 : dragArea.containsMouse ? 0.05 : 0
                            border.color: folderDrop.containsDrag ? window.accentColor : "transparent"
                            border.width: folderDrop.containsDrag ? 1 : 0
                        }
                        MouseArea {
                            id: dragArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            drag.target: fileRow.modelData.directory ? null : dragGhost
                            drag.threshold: Qt.styleHints.startDragDistance
                            onPressed: function(mouse) {
                                const point = mapToItem(window.contentItem, mouse.x, mouse.y);
                                dragGhost.x = point.x;
                                dragGhost.y = point.y;
                            }
                            onReleased: if (dragGhost.Drag.active) dragGhost.Drag.drop()
                            onClicked: fileRow.modelData.directory ? workspace.toggleFolder(fileRow.modelData.path) : workspace.openFile(fileRow.modelData.url)
                        }
                        Item {
                            id: dragGhost
                            parent: window.contentItem
                            z: 1000
                            width: ghostLabel.implicitWidth + 24
                            height: 30
                            visible: Drag.active
                            property string sourcePath: fileRow.modelData.path
                            Drag.active: dragArea.drag.active
                            Drag.source: dragGhost
                            Drag.keys: ["omawrite/note"]
                            Drag.supportedActions: Qt.MoveAction
                            Drag.proposedAction: Qt.MoveAction
                            Drag.hotSpot.x: 0
                            Drag.hotSpot.y: 0
                            Rectangle { anchors.fill: parent; color: window.pageColor; border.color: window.accentColor }
                            Label { id: ghostLabel; anchors.centerIn: parent; text: fileRow.modelData.name; color: window.textColor; font.pixelSize: 12 }
                        }
                        DropArea {
                            id: folderDrop
                            anchors.fill: parent
                            enabled: fileRow.modelData.directory
                            keys: ["omawrite/note"]
                            onDropped: function(drop) {
                                const source = drop.source.sourcePath;
                                const destination = fileRow.modelData.path;
                                drop.acceptProposedAction();
                                // Refreshing the tree destroys this delegate; finish in the window.
                                Qt.callLater(window.moveNote, source, destination);
                            }
                        }
                        ToolTip.visible: dragArea.containsMouse && !dragArea.drag.active
                        ToolTip.text: modelData.directory ? "Drop a note here to move it into this folder" : modelData.path
                    }
                    Label {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        visible: fileTree.count === 0
                        text: workspace.folder.toString() === "" ? "Choose a folder for your notes.\n\nYou can still open any file in a tab." : "No notes yet.\nCreate your first note with +."
                        color: window.textColor
                        opacity: 0.5
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: 12
                    }
                }
                Button { text: "Change folder…"; flat: true; Layout.fillWidth: true; onClicked: folderDialog.open() }
            }
        }
        Rectangle { visible: sidebar.visible; Layout.preferredWidth: 1; Layout.fillHeight: true; color: window.textColor; opacity: 0.12 }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                spacing: 0
                OutlineIconButton { iconName: "sidebar"; iconColor: window.textColor; tooltip: "Toggle notes sidebar"; onClicked: sidebarVisible = !sidebarVisible }
                Flickable {
                    id: tabScroll
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    contentWidth: tabRow.width
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: tabRow
                        Repeater {
                            model: workspace
                            delegate: Rectangle {
                                required property int index
                                required property string tabTitle
                                required property bool dirty
                                width: Math.min(240, tabLabel.implicitWidth + 64)
                                height: 42
                                color: workspace.activeIndex === index ? Qt.tint(window.pageColor, Qt.rgba(0.5,0.5,0.5,0.12)) : window.pageColor
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: window.accentColor; visible: workspace.activeIndex === index }
                                TapHandler { onTapped: workspace.activeIndex = index }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    spacing: 6
                                    Label { id: tabLabel; text: (dirty ? "● " : "") + tabTitle; color: window.textColor; elide: Text.ElideMiddle; Layout.fillWidth: true; font.pixelSize: 12 }
                                    OutlineIconButton { iconName: "close"; iconColor: window.textColor; Layout.preferredWidth: 30; tooltip: "Close " + tabTitle; onClicked: { closingAll = false; requestTabClose(index); } }
                                }
                            }
                        }
                    }
                    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                    function revealActive() {
                        const tab = tabRow.children[workspace.activeIndex];
                        if (!tab) return;
                        contentX = Math.max(0, Math.min(tab.x, contentWidth - width));
                    }
                    Connections { target: workspace; function onActiveChanged() { Qt.callLater(tabScroll.revealActive); } }
                }
                OutlineIconButton { iconName: "plus"; iconColor: window.textColor; tooltip: "New tab"; onClicked: workspace.newTab() }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: window.textColor; opacity: 0.12 }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Repeater {
                    id: documents
                    objectName: "documents"
                    model: workspace
                    delegate: DocumentPane {
                        required property var document
                        required property int index
                        anchors.fill: parent
                        backend: document
                        hostWindow: window
                        workspace: window.workspace
                        tabIndex: index
                        visible: workspace.activeIndex === index
                        onCloseReady: window.finishTabClose(index)
                    }
                }
            }
        }
    }
    Component.onCompleted: {
        const geometry = backend.windowGeometry();
        if (geometry.x >= 0) x = geometry.x;
        if (geometry.y >= 0) y = geometry.y;
        width = geometry.width; height = geometry.height;
        if (geometry.maximized) showMaximized();
    }
    Component.onDestruction: backend.saveWindowGeometry(x, y, width, height, visibility === Window.Maximized)
}
