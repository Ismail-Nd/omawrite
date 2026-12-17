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
    // The notes library, when the backend provides one: search, tags,
    // backlinks, pinned and recent notes. Everything works without it.
    readonly property var library: typeof notes !== "undefined" ? notes : null
    readonly property var activePane: documents.count > 0 ? documents.itemAt(workspace.activeIndex) : null
    readonly property color pageColor: current.themeBackground
    readonly property color textColor: current.themeForeground
    readonly property color accentColor: current.themeAccent
    // The sidebar, inspector and typewriter scrolling come back as they were
    // left; focus mode always starts off, so the window never opens bare.
    property bool sidebarVisible: backend.uiState("sidebarVisible", true)
    property bool inspectorVisible: backend.uiState("inspectorVisible", false)
    property bool focusMode: false
    property bool typewriterMode: backend.uiState("typewriterMode", false)
    onSidebarVisibleChanged: backend.setUiState("sidebarVisible", sidebarVisible)
    onInspectorVisibleChanged: backend.setUiState("inspectorVisible", inspectorVisible)
    onTypewriterModeChanged: backend.setUiState("typewriterMode", typewriterMode)
    property bool closingAll: false
    property bool closeConfirmed: false
    title: (current.modified ? "* " : "") + current.fileName + " — Omawrite"
    color: pageColor
    Material.theme: current.darkMode ? Material.Dark : Material.Light
    Material.accent: accentColor
    Material.background: pageColor
    Material.foreground: textColor

    UiTokens {
        id: theme
        background: window.pageColor
        foreground: window.textColor
        accent: window.accentColor
        danger: backend.themeColors && backend.themeColors.red ? backend.themeColors.red : "#e06c75"
        dark: window.current.darkMode
        // The chrome follows the desktop's text size, not the zoom the writer
        // gives their text with Ctrl+= and Ctrl+-.
        textScale: backend.desktopTextScale !== undefined ? backend.desktopTextScale
                                                         : Math.max(0.9, window.current.textScale)
        windowRadius: backend.themeRadius !== undefined ? backend.themeRadius : 0
        selectionColor: window.current.themeSelection
        blue: backend.themeColors && (backend.themeColors.color4 || backend.themeColors.blue)
              ? (backend.themeColors.color4 || backend.themeColors.blue) : window.accentColor
        systemFont: typeof systemFontFamily !== "undefined" ? systemFontFamily : ""
    }

    function toggleFullScreen() {
        visibility = visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen;
    }
    function requestTabClose(index) {
        workspace.activeIndex = index;
        const pane = documents.itemAt(index);
        if (pane) pane.requestClose();
    }
    function moveNote(source, destination) {
        if (library) library.moveNote(source, destination);
        else if (!workspace.moveFile(source, destination)) errorDialog.show(workspace.status);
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
    // Opening a search result lands on its match once the note is showing,
    // which may be a moment later when it opens in a new tab.
    property var pendingJump: null
    function openAt(url, position) {
        pendingJump = { url: url.toString(), position: position };
        workspace.openFile(url);
        Qt.callLater(applyPendingJump);
    }
    function applyPendingJump() {
        if (!pendingJump || !activePane || current.fileUrl.toString() !== pendingJump.url) return;
        const position = pendingJump.position;
        pendingJump = null;
        activePane.jumpTo(position);
    }
    Connections {
        target: window.current
        function onFileUrlChanged() { Qt.callLater(window.applyPendingJump); }
    }
    onActivePaneChanged: Qt.callLater(applyPendingJump)

    function showToast(text) { toast.text = text; toast.open(); toastTimer.restart(); }

    function focusEditor() {
        if (activePane) activePane.focusEditor();
    }
    function createNote(title) {
        if (library) library.createNote("", title);
        else if (!workspace.createEntry(title, false)) errorDialog.show(workspace.status);
    }
    function runCommand(id) {
        switch (id) {
        case "new-note": createDialog.directory = false; createDialog.open(); break;
        case "new-folder": createDialog.directory = true; createDialog.open(); break;
        case "new-tab": workspace.newTab(); break;
        case "daily": if (library) library.openDailyNote(); break;
        case "open": current.openDialog(); break;
        case "save": current.save(); break;
        case "save-as": current.saveAsDialog(); break;
        case "close-tab": closingAll = false; requestTabClose(workspace.activeIndex); break;
        case "choose-folder": folderDialog.open(); break;
        case "find": if (activePane) activePane.openSearch(false); break;
        case "replace": if (activePane) activePane.openSearch(true); break;
        case "search-notes": sidebarVisible = true; focusMode = false; Qt.callLater(sidebar.focusSearch); break;
        case "sidebar": sidebarVisible = !sidebarVisible; break;
        case "inspector": inspectorVisible = !inspectorVisible; break;
        case "focus": focusMode = !focusMode; break;
        case "typewriter": typewriterMode = !typewriterMode; break;
        case "fullscreen": toggleFullScreen(); break;
        case "pin": if (library && library.currentPath !== "") library.setPinned(library.currentPath, !library.currentPinned); break;
        case "rename": if (library && library.currentPath !== "") renameDialog.ask(library.currentPath, current.fileName.replace(/\.(md|markdown)$/i, "")); break;
        case "trash": if (library && library.currentPath !== "") trashDialog.ask(library.currentPath, current.fileName); break;
        case "export-html": exportDialog.ask("html"); break;
        case "export-pdf": exportDialog.ask("pdf"); break;
        case "print": current.printDocument(); break;
        case "copy-html": current.copyAsHtml(); break;
        case "font": if (activePane) activePane.openFontPicker(); break;
        case "bigger": current.increaseTextSize(); break;
        case "smaller": current.decreaseTextSize(); break;
        case "reset-size": current.resetTextSize(); break;
        case "new-window": backend.newWindow(); break;
        case "shortcuts": if (activePane) activePane.showShortcuts(); break;
        case "quit": window.close(); break;
        }
    }
    readonly property var commands: {
        const hasLibrary = library !== null;
        const hasNote = hasLibrary && library.currentPath !== "";
        return [
            { id: "new-note", title: qsTr("New note"), shortcut: "", enabled: workspace.folder.toString() !== "" },
            { id: "daily", title: qsTr("Open today's note"), shortcut: "Ctrl+Shift+D", enabled: hasLibrary && workspace.folder.toString() !== "" },
            { id: "new-tab", title: qsTr("New tab"), shortcut: "Ctrl+N" },
            { id: "open", title: qsTr("Open file…"), shortcut: "Ctrl+O" },
            { id: "save", title: qsTr("Save"), shortcut: "Ctrl+S" },
            { id: "save-as", title: qsTr("Save as…"), shortcut: "Ctrl+Shift+S" },
            { id: "close-tab", title: qsTr("Close tab"), shortcut: "Ctrl+W" },
            { id: "search-notes", title: qsTr("Search all notes"), shortcut: "Ctrl+Shift+E" },
            { id: "find", title: qsTr("Find in note"), shortcut: "Ctrl+F" },
            { id: "replace", title: qsTr("Find and replace"), shortcut: "Ctrl+H" },
            { id: "pin", title: hasLibrary && library.currentPinned ? qsTr("Unpin note") : qsTr("Pin note"), shortcut: "", enabled: hasNote },
            { id: "rename", title: qsTr("Rename note…"), shortcut: "F2", enabled: hasNote },
            { id: "trash", title: qsTr("Move note to trash…"), shortcut: "", enabled: hasNote },
            { id: "new-folder", title: qsTr("New folder"), shortcut: "", enabled: workspace.folder.toString() !== "" },
            { id: "choose-folder", title: qsTr("Choose notes folder…"), shortcut: "Ctrl+Shift+O" },
            { id: "sidebar", title: sidebarVisible ? qsTr("Hide sidebar") : qsTr("Show sidebar"), shortcut: "Ctrl+\\" },
            { id: "inspector", title: inspectorVisible ? qsTr("Hide inspector") : qsTr("Show inspector"), shortcut: "Ctrl+Shift+I" },
            { id: "focus", title: focusMode ? qsTr("Leave focus mode") : qsTr("Focus mode"), shortcut: "Ctrl+Shift+F" },
            { id: "typewriter", title: typewriterMode ? qsTr("Turn off typewriter scrolling") : qsTr("Turn on typewriter scrolling"), shortcut: "" },
            { id: "fullscreen", title: qsTr("Full screen"), shortcut: "F11" },
            { id: "export-html", title: qsTr("Export as HTML…"), shortcut: "", enabled: hasLibrary },
            { id: "export-pdf", title: qsTr("Export as PDF…"), shortcut: "", enabled: hasLibrary },
            { id: "print", title: qsTr("Print…"), shortcut: "Ctrl+Alt+P" },
            { id: "copy-html", title: qsTr("Copy as HTML"), shortcut: "Ctrl+Shift+C" },
            { id: "font", title: qsTr("Choose font…"), shortcut: "" },
            { id: "bigger", title: qsTr("Increase text size"), shortcut: "Ctrl+=" },
            { id: "smaller", title: qsTr("Decrease text size"), shortcut: "Ctrl+-" },
            { id: "reset-size", title: qsTr("Reset text size"), shortcut: "Ctrl+0" },
            { id: "new-window", title: qsTr("New window"), shortcut: "Ctrl+Shift+N" },
            { id: "shortcuts", title: qsTr("Keyboard shortcuts"), shortcut: "F1" },
            { id: "quit", title: qsTr("Quit"), shortcut: "Ctrl+Q" }
        ];
    }

    onClosing: function(event) {
        if (closeConfirmed) return;
        event.accepted = false;
        closingAll = true;
        closeNext();
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: { closingAll = false; requestTabClose(workspace.activeIndex); } }
    Shortcut { sequence: "Ctrl+Q"; onActivated: window.close() }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: workspace.activeIndex = (workspace.activeIndex + 1) % documents.count }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: workspace.activeIndex = (workspace.activeIndex + documents.count - 1) % documents.count }
    Shortcut { sequence: "Ctrl+Shift+O"; onActivated: folderDialog.open() }
    Shortcut { sequence: "Ctrl+\\"; onActivated: { focusMode = false; sidebarVisible = !sidebarVisible; } }
    Shortcut { sequence: "Ctrl+Shift+I"; onActivated: { focusMode = false; inspectorVisible = !inspectorVisible; } }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: focusMode = !focusMode }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: backend.newWindow() }
    Shortcut { sequence: "Ctrl+P"; onActivated: commandSheet.show("notes") }
    Shortcut { sequence: "Ctrl+Shift+P"; onActivated: commandSheet.show("commands") }
    Shortcut { sequence: "Ctrl+Shift+E"; onActivated: runCommand("search-notes") }
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: window.library !== null; onActivated: window.library.openDailyNote() }
    Shortcut { sequence: "F2"; enabled: window.library !== null; onActivated: runCommand("rename") }
    Shortcut {
        // Esc leaves focus mode only when nothing nearer to the writer, the
        // find bar or a popup, would take it.
        sequence: "Escape"
        enabled: window.focusMode && !(window.activePane && window.activePane.searchOpen)
        onActivated: window.focusMode = false
    }

    Dialogs.FolderDialog {
        id: folderDialog
        title: qsTr("Choose your notes folder")
        currentFolder: workspace.folder
        onAccepted: workspace.folder = selectedFolder
    }
    Dialogs.FileDialog {
        id: exportDialog
        property string format: "html"
        function ask(kind) {
            format = kind;
            const base = window.current.fileName.replace(/\.(md|markdown)$/i, "");
            selectedFile = "file://" + (window.library && window.library.currentPath !== ""
                ? window.library.currentPath.replace(/\.(md|markdown)$/i, "") : base) + "." + kind;
            open();
        }
        title: format === "pdf" ? qsTr("Export as PDF") : qsTr("Export as HTML")
        fileMode: Dialogs.FileDialog.SaveFile
        nameFilters: format === "pdf" ? [qsTr("PDF files (*.pdf)")] : [qsTr("HTML files (*.html)")]
        onAccepted: {
            if (format === "pdf") window.library.exportPdf(selectedFile.toString());
            else window.library.exportHtml(selectedFile.toString());
        }
    }

    NoteDialog {
        id: createDialog
        objectName: "createDialog"
        ui: theme
        property bool directory: false
        containerWidth: window.width
        containerHeight: window.height
        title: directory ? qsTr("New folder") : qsTr("New note")
        placeholder: directory ? qsTr("Projects") : qsTr("Meeting notes")
        hint: directory ? qsTr("Created in your notes folder. Use / for subfolders.")
                        : qsTr("Created in your notes folder. Use / to put it in a subfolder.")
        acceptText: qsTr("Create")
        onAcceptedText: function(name) {
            if (directory) {
                if (window.library) window.library.createFolder("", name);
                else if (!workspace.createEntry(name, true)) errorDialog.show(workspace.status);
            } else {
                const slash = name.lastIndexOf("/");
                if (window.library) window.library.createNote(slash >= 0 ? name.slice(0, slash) : "", slash >= 0 ? name.slice(slash + 1) : name);
                else if (!workspace.createEntry(/\.(md|markdown)$/i.test(name) ? name : name + ".md", false)) errorDialog.show(workspace.status);
            }
        }
        onClosed: window.focusEditor()
    }
    NoteDialog {
        id: renameDialog
        ui: theme
        property string path
        function ask(notePath, name) { path = notePath; initialText = name; open(); }
        containerWidth: window.width
        containerHeight: window.height
        title: qsTr("Rename note")
        hint: qsTr("Links to it in other notes are updated too.")
        acceptText: qsTr("Rename")
        onAcceptedText: function(name) { window.library.renameNote(path, name, true); }
        onClosed: window.focusEditor()
    }
    ConfirmDialog {
        id: trashDialog
        ui: theme
        property string path
        function ask(notePath, name) { path = notePath; message = qsTr("“%1” goes to the desktop's trash, where you can restore it.").arg(name); open(); }
        containerWidth: window.width
        containerHeight: window.height
        title: qsTr("Move note to trash?")
        destructive: false
        acceptText: qsTr("Move to trash")
        onConfirmed: window.library.trashNote(path)
        onClosed: window.focusEditor()
    }
    ConfirmDialog {
        id: errorDialog
        ui: theme
        function show(text) { message = text; open(); }
        containerWidth: window.width
        containerHeight: window.height
        title: qsTr("Could not complete that")
        acceptText: qsTr("OK")
        showCancel: false
    }
    Connections {
        target: window.library
        ignoreUnknownSignals: true
        function onFailed(message) { errorDialog.show(message); }
        function onCompleted(action, path) {
            const name = path.slice(path.lastIndexOf("/") + 1).replace(/\.(md|markdown)$/i, "");
            if (action === "trashNote") window.showToast(qsTr("Moved “%1” to the trash").arg(name));
            else if (action === "renameNote") window.showToast(qsTr("Renamed to “%1”").arg(name));
            else if (action === "moveNote") window.showToast(qsTr("Moved “%1”").arg(name));
            else if (action === "exportHtml" || action === "exportPdf") window.showToast(qsTr("Exported %1").arg(path.slice(path.lastIndexOf("/") + 1)));
        }
    }

    Menu {
        id: noteMenu
        property var note: ({})
        MenuItem {
            text: noteMenu.note.pinned ? qsTr("Unpin") : qsTr("Pin")
            enabled: window.library !== null
            onTriggered: window.library.setPinned(noteMenu.note.path, !noteMenu.note.pinned)
        }
        MenuItem {
            text: qsTr("Open in new tab")
            onTriggered: window.workspace.newTab(noteMenu.note.url)
        }
        MenuItem {
            text: qsTr("Rename…")
            enabled: window.library !== null
            onTriggered: renameDialog.ask(noteMenu.note.path, noteMenu.note.title)
        }
        MenuSeparator {}
        MenuItem {
            text: qsTr("Move to trash…")
            enabled: window.library !== null
            onTriggered: trashDialog.ask(noteMenu.note.path, noteMenu.note.title)
        }
    }

    // A 36 px toast above the status bar says what just happened, past tense,
    // and goes by itself.
    Popup {
        id: toast
        property string text
        objectName: "toast"
        modal: false
        focus: false
        closePolicy: Popup.NoAutoClose
        x: Math.round((window.width - width) / 2)
        y: window.height - height - theme.statusHeight - theme.s(12)
        height: theme.s(36)
        padding: 0
        leftPadding: theme.s(14)
        rightPadding: theme.s(14)
        enter: Transition {}
        exit: Transition {}
        background: Rectangle { color: theme.floating; radius: theme.radiusCard; border.color: theme.outline }
        contentItem: Label {
            text: toast.text
            color: theme.text
            font.family: theme.uiFont
            font.pixelSize: theme.body
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
        }
        Timer { id: toastTimer; interval: 3000; onTriggered: toast.close() }
    }

    CommandPalette {
        id: commandSheet
        objectName: "commandPalette"
        ui: theme
        workspace: window.workspace
        library: window.library
        commands: window.commands
        containerWidth: window.width
        containerHeight: window.height
        onOpenUrl: function(url) { window.workspace.openFile(url); }
        onCommandTriggered: function(id) { window.runCommand(id); }
        onCreateNote: function(title) { window.createNote(title); }
        onClosed: Qt.callLater(window.focusEditor)
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        // Right-to-left languages read the whole window mirrored.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        NotesSidebar {
            id: sidebar
            objectName: "notesSidebar"
            ui: theme
            workspace: window.workspace
            library: window.library
            current: window.current
            visible: window.sidebarVisible && !window.focusMode
            Layout.preferredWidth: Math.min(theme.sidebarWidth, window.width * 0.3)
            Layout.fillHeight: true
            onOpenUrl: function(url) { window.workspace.openFile(url); }
            onOpenAt: function(url, position) { window.openAt(url, position); }
            onChooseFolder: folderDialog.open()
            onCreateRequested: function(directory) { createDialog.directory = directory; createDialog.open(); }
            onMoveRequested: function(source, destination) { window.moveNote(source, destination); }
            onNoteMenuRequested: function(note, anchor, x, y) {
                noteMenu.note = note;
                noteMenu.popup(anchor, x, y);
            }
            onDismissed: window.focusEditor()
        }
        Rectangle { visible: sidebar.visible; Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.hairline }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            TabStrip {
                id: tabStrip
                ui: theme
                workspace: window.workspace
                visible: !window.focusMode
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                sidebarOpen: window.sidebarVisible
                inspectorOpen: window.inspectorVisible
                onToggleSidebar: window.sidebarVisible = !window.sidebarVisible
                onToggleInspector: window.inspectorVisible = !window.inspectorVisible
                onOpenPalette: commandSheet.show("commands")
                onCloseTab: function(index) { window.closingAll = false; window.requestTabClose(index); }
            }
            Rectangle { visible: tabStrip.visible; Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }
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
                        ui: theme
                        tabIndex: index
                        chromeHidden: window.focusMode
                        typewriter: window.typewriterMode
                        visible: workspace.activeIndex === index
                        onCloseReady: window.finishTabClose(index)
                    }
                }
            }
        }

        Rectangle { visible: inspector.visible; Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.hairline }
        InspectorPanel {
            id: inspector
            objectName: "inspector"
            ui: theme
            current: window.current
            library: window.library
            pane: window.activePane
            folderPath: window.workspace.folderPath
            // It takes its width from the editor, and stays out of a window
            // too narrow to keep a comfortable column beside it.
            visible: window.inspectorVisible && !window.focusMode && window.width >= 900
            Layout.preferredWidth: theme.inspectorWidth
            Layout.fillHeight: true
            onOpenUrl: function(url) { window.workspace.openFile(url); }
            onClose: window.inspectorVisible = false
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
