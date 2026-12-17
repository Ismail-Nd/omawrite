import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The notes sidebar: the folder's name, a search field, then Pinned, Recent,
// the folder tree and Tags, each folding under its heading. Search and the
// sections other than the tree come from the notes library when the backend
// provides one (`notes`); without it the field filters the tree.
Rectangle {
    id: sidebar
    required property var ui
    required property var workspace
    required property var library
    required property var current
    signal openUrl(url url)
    signal openAt(url url, int position)
    signal chooseFolder()
    signal createRequested(bool directory)
    signal moveRequested(string source, string destination)
    signal noteMenuRequested(var note, Item anchor, real x, real y)
    signal dismissed()

    color: ui.panel
    readonly property bool hasFolder: workspace.folder.toString() !== ""
    readonly property bool searching: searchField.text.length > 0
    // Each section stays folded or open across restarts.
    property bool pinnedOpen: backend.uiState("pinnedOpen", true)
    property bool recentOpen: backend.uiState("recentOpen", true)
    property bool foldersOpen: backend.uiState("foldersOpen", true)
    property bool tagsOpen: backend.uiState("tagsOpen", true)
    onPinnedOpenChanged: backend.setUiState("pinnedOpen", pinnedOpen)
    onRecentOpenChanged: backend.setUiState("recentOpen", recentOpen)
    onFoldersOpenChanged: backend.setUiState("foldersOpen", foldersOpen)
    onTagsOpenChanged: backend.setUiState("tagsOpen", tagsOpen)
    readonly property string currentUrl: current ? current.fileUrl.toString() : ""

    function focusSearch() {
        searchField.forceActiveFocus();
        searchField.selectAll();
    }
    function openFirstResult() {
        if (library && resultsRepeater.count > 0) {
            const first = library.searchResults.get(0);
            if (first) sidebar.openAt(first.url, first.matchStart);
        } else {
            for (let i = 0; i < workspace.files.length; ++i) {
                const entry = workspace.files[i];
                if (!entry.directory && matchesFilter(entry)) { sidebar.openUrl(entry.url); return; }
            }
        }
    }
    // The snippet with each match in full ink and medium weight, escaped so
    // nothing in a note is read as markup.
    function escapeHtml(text) {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    function highlighted(snippet, ranges) {
        if (!ranges || ranges.length === 0) return escapeHtml(snippet);
        const strong = ui.text.toString();
        let out = "", at = 0;
        const sorted = ranges.slice().sort(function(a, b) { return a.start - b.start; });
        for (let i = 0; i < sorted.length; ++i) {
            const r = sorted[i];
            if (r.start < at) continue;
            out += escapeHtml(snippet.slice(at, r.start))
                + "<font color=\"" + strong + "\"><b>" + escapeHtml(snippet.substr(r.start, r.length)) + "</b></font>";
            at = r.start + r.length;
        }
        return out + escapeHtml(snippet.slice(at));
    }
    function matchesFilter(entry) {
        return searchField.text === "" || entry.directory
            || entry.name.toLowerCase().indexOf(searchField.text.toLowerCase()) >= 0;
    }

    Timer {
        id: searchDelay
        interval: 150
        onTriggered: if (sidebar.library) sidebar.library.searchQuery = searchField.text
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Header: the folder's name, and New note / New folder / Today.
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: ui.barHeight
            Layout.leftMargin: ui.s(8)
            Layout.rightMargin: ui.s(6)
            spacing: ui.s(2)

            AbstractButton {
                id: folderButton
                objectName: "rootFolderButton"
                Layout.fillWidth: true
                Layout.preferredHeight: ui.s(26)
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                onClicked: sidebar.chooseFolder()
                ToolTip.visible: hovered
                ToolTip.delay: 450
                ToolTip.text: sidebar.hasFolder
                    ? qsTr("%1\nClick to change the notes folder; drop a note here to move it to the top level").arg(workspace.folderPath)
                    : qsTr("Choose a folder for your notes")
                background: Rectangle {
                    radius: ui.radiusSmall
                    color: rootDrop.containsDrag ? ui.selected : folderButton.hovered ? ui.hover : "transparent"
                    border.width: rootDrop.containsDrag ? 2 : 0
                    border.color: ui.accent
                }
                contentItem: Label {
                    leftPadding: ui.s(6)
                    text: workspace.folderName || qsTr("Choose notes folder…")
                    color: ui.text
                    font.family: ui.uiFont
                    font.pixelSize: ui.title
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                }
                DropArea {
                    id: rootDrop
                    anchors.fill: parent
                    keys: ["omawrite/note"]
                    onDropped: function(drop) {
                        const source = drop.source.sourcePath;
                        drop.acceptProposedAction();
                        Qt.callLater(sidebar.moveRequested, source, sidebar.workspace.folderPath);
                    }
                }
            }
            OutlineIconButton {
                objectName: "dailyNoteButton"
                visible: sidebar.library !== null
                enabled: sidebar.hasFolder
                iconName: "calendar"; iconColor: ui.text; radius: ui.radiusSmall
                implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
                tooltip: qsTr("Today's note · Ctrl+Shift+D")
                onClicked: sidebar.library.openDailyNote()
            }
            OutlineIconButton {
                objectName: "newNoteButton"
                enabled: sidebar.hasFolder
                iconName: "plus"; iconColor: ui.text; radius: ui.radiusSmall
                implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
                tooltip: qsTr("New note")
                onClicked: sidebar.createRequested(false)
            }
            OutlineIconButton {
                enabled: sidebar.hasFolder
                iconName: "folder-plus"; iconColor: ui.text; radius: ui.radiusSmall
                implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
                tooltip: qsTr("New folder")
                onClicked: sidebar.createRequested(true)
            }
        }

        // Search: a pill-less field with an outline, 28 px.
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: ui.s(10)
            Layout.rightMargin: ui.s(10)
            Layout.bottomMargin: ui.s(8)
            Layout.preferredHeight: ui.fieldHeight
            visible: sidebar.hasFolder
            radius: ui.radiusSmall
            color: ui.stripe
            border.width: 1
            border.color: searchField.activeFocus ? ui.accent : ui.outline
            OutlineIcon {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: ui.s(8)
                anchors.verticalCenter: parent.verticalCenter
                width: ui.iconSize; height: ui.iconSize
                name: "search"; color: ui.text; opacity: 0.55
            }
            TextInput {
                id: searchField
                objectName: "sidebarSearchField"
                anchors.left: searchIcon.right
                anchors.right: clearSearch.left
                anchors.leftMargin: ui.s(6)
                anchors.verticalCenter: parent.verticalCenter
                color: ui.text
                selectionColor: ui.accent
                selectedTextColor: ui.accentForeground
                font.family: ui.uiFont
                font.pixelSize: ui.body
                clip: true
                selectByMouse: true
                Accessible.name: qsTr("Search notes")
                onTextChanged: searchDelay.restart()
                Keys.onReturnPressed: sidebar.openFirstResult()
                Keys.onEscapePressed: {
                    if (text.length > 0) text = "";
                    else sidebar.dismissed();
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    visible: searchField.text.length === 0
                    text: sidebar.library ? qsTr("Search notes") : qsTr("Filter notes")
                    color: ui.muted
                    font: searchField.font
                }
            }
            Rectangle {
                id: searchKeyCap
                anchors.right: parent.right
                anchors.rightMargin: ui.s(6)
                anchors.verticalCenter: parent.verticalCenter
                visible: searchField.text.length === 0 && !searchField.activeFocus
                width: keyCapLabel.implicitWidth + ui.s(8)
                height: ui.s(16)
                radius: ui.radiusThumb
                color: ui.hover
                Label {
                    id: keyCapLabel
                    anchors.centerIn: parent
                    text: "Ctrl+Shift+E"
                    color: ui.muted
                    font.family: ui.uiFont
                    font.pixelSize: ui.s(10)
                }
            }
            OutlineIconButton {
                id: clearSearch
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: searchField.text.length > 0
                width: visible ? ui.s(24) : ui.s(6); height: ui.s(24)
                iconName: "close"; iconColor: ui.text; iconSize: ui.s(12)
                tooltip: qsTr("Clear search")
                onClicked: searchField.text = ""
            }
        }

        Flickable {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: sections.implicitHeight + ui.s(12)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: sections
                width: scroller.width

                // Search results, from the library's full-text index.
                Repeater {
                    id: resultsRepeater
                    model: sidebar.searching && sidebar.library ? sidebar.library.searchResults : null
                    delegate: Item {
                        id: result
                        required property var model
                        width: sections.width
                        height: ui.tallRowHeight + ui.s(4)
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: ui.s(6); anchors.rightMargin: ui.s(6)
                            anchors.topMargin: 1; anchors.bottomMargin: 1
                            radius: ui.radiusSmall
                            color: result.model.url.toString() === sidebar.currentUrl ? ui.selected
                                 : resultMouse.containsMouse ? ui.hover : "transparent"
                        }
                        Column {
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: ui.s(16); anchors.rightMargin: ui.s(14)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: ui.s(2)
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                width: parent.width
                                text: result.model.title
                                color: ui.text
                                font.family: ui.uiFont; font.pixelSize: ui.body; font.weight: Font.Medium
                                elide: Text.ElideRight; textFormat: Text.PlainText
                            }
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                width: parent.width
                                text: sidebar.highlighted(result.model.snippet, result.model.matchRanges)
                                color: ui.muted
                                font.family: ui.uiFont; font.pixelSize: ui.caption
                                elide: Text.ElideRight; textFormat: Text.StyledText
                                maximumLineCount: 1
                            }
                        }
                        MouseArea {
                            id: resultMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sidebar.openAt(result.model.url, result.model.matchStart)
                        }
                    }
                }
                Label {
                    horizontalAlignment: Text.AlignLeft
                    visible: sidebar.searching && sidebar.library !== null && resultsRepeater.count === 0
                    width: sections.width
                    padding: ui.s(16)
                    text: sidebar.library && sidebar.library.indexing ? qsTr("Searching…") : qsTr("No notes match")
                    color: ui.muted
                    font.family: ui.uiFont; font.pixelSize: ui.small
                    wrapMode: Text.Wrap
                }

                // A tag picked under Tags narrows to its notes until cleared.
                SectionHeading {
                    ui: sidebar.ui
                    visible: !sidebar.searching && sidebar.library !== null && sidebar.library.currentTag !== ""
                    text: sidebar.library ? "#" + sidebar.library.currentTag : ""
                    open: true
                    actionIcon: "close"
                    actionTooltip: qsTr("Clear tag")
                    onActionClicked: sidebar.library.currentTag = ""
                }
                Repeater {
                    model: !sidebar.searching && sidebar.library && sidebar.library.currentTag !== "" ? sidebar.library.noteList : null
                    delegate: NoteRow { ui: sidebar.ui }
                }

                SectionHeading {
                    ui: sidebar.ui
                    visible: !sidebar.searching && pinnedRepeater.count > 0
                    text: qsTr("Pinned")
                    open: sidebar.pinnedOpen
                    onToggled: sidebar.pinnedOpen = !sidebar.pinnedOpen
                }
                Repeater {
                    id: pinnedRepeater
                    model: !sidebar.searching && sidebar.library ? sidebar.library.pinned : null
                    delegate: NoteRow { ui: sidebar.ui; visible: sidebar.pinnedOpen; iconName: "pin" }
                }

                SectionHeading {
                    ui: sidebar.ui
                    visible: !sidebar.searching && recentRepeater.count > 0
                    text: qsTr("Recent")
                    open: sidebar.recentOpen
                    onToggled: sidebar.recentOpen = !sidebar.recentOpen
                }
                Repeater {
                    id: recentRepeater
                    model: !sidebar.searching && sidebar.library ? sidebar.library.recent : null
                    delegate: NoteRow {
                        ui: sidebar.ui
                        iconName: "clock"
                        // Five is enough to get back to what was just open;
                        // the quick switcher has the rest.
                        visible: sidebar.recentOpen && index < 5
                    }
                }

                SectionHeading {
                    ui: sidebar.ui
                    visible: sidebar.hasFolder && (!sidebar.searching || sidebar.library === null)
                    text: qsTr("Folders")
                    open: sidebar.foldersOpen
                    onToggled: sidebar.foldersOpen = !sidebar.foldersOpen
                }
                Repeater {
                    id: tree
                    objectName: "fileTree"
                    model: sidebar.foldersOpen && (!sidebar.searching || sidebar.library === null) ? sidebar.workspace.files : []
                    delegate: SidebarRow {
                        id: fileRow
                        required property var modelData
                        objectName: "fileRow:" + modelData.name
                        ui: sidebar.ui
                        width: sections.width
                        visible: sidebar.matchesFilter(modelData)
                        height: visible ? implicitHeight : 0
                        label: modelData.directory ? modelData.name : modelData.name.replace(/\.(md|markdown)$/i, "")
                        depth: modelData.depth
                        expandable: modelData.directory
                        expanded: modelData.expanded === true
                        iconName: modelData.directory ? "folder" : "file"
                        current: !modelData.directory && modelData.url.toString() === sidebar.currentUrl
                        dropTarget: folderDrop.containsDrag
                        dragTarget: modelData.directory ? null : dragGhost
                        onToggled: sidebar.workspace.toggleFolder(modelData.path)
                        onClicked: sidebar.openUrl(modelData.url)
                        onPressedAt: function(px, py) {
                            const point = mapToItem(sidebar, px, py);
                            dragGhost.x = point.x;
                            dragGhost.y = point.y;
                        }
                        onReleased: if (dragGhost.Drag.active) dragGhost.Drag.drop()
                        onContextRequested: function(px, py) {
                            if (!modelData.directory)
                                sidebar.noteMenuRequested({ path: modelData.path, url: modelData.url, title: label }, fileRow, px, py);
                        }
                        ToolTip.visible: hovered && !mouseArea.drag.active
                        ToolTip.delay: 700
                        ToolTip.text: modelData.directory ? qsTr("Drop a note here to move it into this folder") : modelData.path

                        Item {
                            id: dragGhost
                            parent: sidebar
                            z: 1000
                            width: ghostLabel.implicitWidth + ui.s(24)
                            height: ui.rowHeight
                            visible: Drag.active
                            property string sourcePath: fileRow.modelData.path
                            Drag.active: fileRow.mouseArea.drag.active
                            Drag.source: dragGhost
                            Drag.keys: ["omawrite/note"]
                            Drag.supportedActions: Qt.MoveAction
                            Drag.proposedAction: Qt.MoveAction
                            Drag.hotSpot.x: 0
                            Drag.hotSpot.y: 0
                            Rectangle { anchors.fill: parent; radius: ui.radiusSmall; color: ui.floating; border.color: ui.outline }
                            Label {
                                id: ghostLabel
                                anchors.centerIn: parent
                                text: qsTr("Move %1").arg(fileRow.label)
                                color: ui.text
                                font.family: ui.uiFont; font.pixelSize: ui.small
                            }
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
                                // Refreshing the tree destroys this delegate; finish in the sidebar.
                                Qt.callLater(sidebar.moveRequested, source, destination);
                            }
                        }
                    }
                }
                Label {
                    horizontalAlignment: Text.AlignLeft
                    visible: sidebar.foldersOpen && sidebar.workspace.files.length === 0 && sidebar.hasFolder
                    width: sections.width
                    leftPadding: ui.s(16); rightPadding: ui.s(16); topPadding: ui.s(6); bottomPadding: ui.s(6)
                    text: qsTr("No notes yet. Create one with +.")
                    color: ui.muted
                    font.family: ui.uiFont; font.pixelSize: ui.small
                    wrapMode: Text.Wrap
                }

                SectionHeading {
                    ui: sidebar.ui
                    visible: !sidebar.searching && tagsRepeater.count > 0
                    text: qsTr("Tags")
                    open: sidebar.tagsOpen
                    onToggled: sidebar.tagsOpen = !sidebar.tagsOpen
                }
                Repeater {
                    id: tagsRepeater
                    model: !sidebar.searching && sidebar.library ? sidebar.library.tags : null
                    delegate: SidebarRow {
                        required property var model
                        ui: sidebar.ui
                        width: sections.width
                        visible: sidebar.tagsOpen
                        height: visible ? implicitHeight : 0
                        iconName: "hash"
                        label: model.tag
                        detail: model.noteCount
                        current: sidebar.library.currentTag === model.tag
                        onClicked: sidebar.library.currentTag = (current ? "" : model.tag)
                    }
                }

                // Without a folder there is nothing to list yet.
                Column {
                    visible: !sidebar.hasFolder
                    width: sections.width
                    topPadding: ui.s(24)
                    spacing: ui.s(12)
                    Label {
                        width: parent.width
                        leftPadding: ui.s(16); rightPadding: ui.s(16)
                        text: qsTr("Choose a folder for your notes. You can still open any file in a tab.")
                        color: ui.muted
                        font.family: ui.uiFont; font.pixelSize: ui.small
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Choose folder…")
                        flat: true
                        font.family: ui.uiFont; font.pixelSize: ui.small
                        onClicked: sidebar.chooseFolder()
                    }
                }
            }
        }
    }

    // A note from one of the library's lists: its title, with the folder it
    // lives in as a muted detail.
    component NoteRow: SidebarRow {
        id: noteRow
        required property var model
        required property int index
        width: sections.width
        height: visible ? implicitHeight : 0
        label: model.title
        detail: model.folder
        iconName: "file"
        current: model.url.toString() === sidebar.currentUrl
        onClicked: sidebar.openUrl(model.url)
        onContextRequested: function(px, py) {
            sidebar.noteMenuRequested({ path: model.path, url: model.url, title: model.title, pinned: model.pinned }, noteRow, px, py);
        }
    }
}
