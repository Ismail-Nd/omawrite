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
    // Focus mode fades the chrome out (EXIT 150 ms) before it leaves the
    // layout, and back in when it ends. `focusDimming` is what stays lit:
    // "paragraph", "sentence" or "off" (FocusOverlay).
    property real chromeOpacity: focusMode ? 0 : 1
    Behavior on chromeOpacity { NumberAnimation { duration: window.focusMode ? theme.exitDuration : theme.enterDuration; easing.type: Easing.OutCubic } }
    readonly property bool chromeHidden: focusMode && chromeOpacity === 0
    property string focusDimming: backend.uiState("focusDimming", "paragraph")
    onFocusDimmingChanged: backend.setUiState("focusDimming", focusDimming)
    function cycleFocusDimming() { focusDimming = focusDimming === "paragraph" ? "sentence" : focusDimming === "sentence" ? "off" : "paragraph"; }
    // The writing goal and its progress, for the status bar and the HUD.
    readonly property var goals: statsPopover
    property bool typewriterMode: backend.uiState("typewriterMode", false)
    onSidebarVisibleChanged: backend.setUiState("sidebarVisible", sidebarVisible)
    onInspectorVisibleChanged: backend.setUiState("inspectorVisible", inspectorVisible)
    onTypewriterModeChanged: backend.setUiState("typewriterMode", typewriterMode)
    property string viewMode: backend.uiState("viewMode", "live")
    onViewModeChanged: backend.setUiState("viewMode", viewMode)
    property int sidebarSize: backend.uiState("sidebarWidth", theme.sidebarWidth)
    property var visits: []
    property int visit: -1
    function rememberVisit() {
        if (!current || closingAll) return;
        const url = current.fileUrl.toString();
        if (!url || visits[visit] === url) return;
        visits = visits.slice(0, visit + 1).concat([url]).slice(-100);
        visit = visits.length - 1;
    }
    function navigate(delta) {
        const target = visit + delta;
        if (target < 0 || target >= visits.length) return;
        visit = target;
        workspace.openFile(visits[target]);
    }
    // Whichever document is current and whenever its address arrives (a
    // note opened into a fresh tab gets it after the tab becomes current),
    // the binding sees it.
    readonly property string currentUrl: current ? current.fileUrl.toString() : ""
    onCurrentUrlChanged: rememberVisit()
    // Responsive (spec §4): under 1000 px, or when the editor would drop
    // under 480 px, the right panel floats over the editor; under 820 px the
    // sidebar does too. Floating, they open from their toggle and close on
    // Esc, a click outside, or when a note is chosen, and their docked state
    // is kept for when the window widens again.
    readonly property bool sidebarFloats: width < theme.s(820)
    readonly property int sidebarInlineWidth: sidebarFloats || !sidebarVisible || chromeHidden ? 0 : Math.min(sidebarSize, width * 0.36) + 1
    readonly property bool panelFloats: width < theme.s(1000) || width - sidebarInlineWidth - theme.inspectorWidth < theme.s(480)
    property bool sidebarOverlayOpen: false
    property bool panelOverlayOpen: false
    readonly property bool sidebarShown: !chromeHidden && (sidebarFloats ? sidebarOverlayOpen : sidebarVisible)
    readonly property bool panelShown: !chromeHidden && (panelFloats ? panelOverlayOpen : inspectorVisible)
    onSidebarFloatsChanged: sidebarOverlayOpen = false
    onPanelFloatsChanged: panelOverlayOpen = false
    function toggleSidebar() {
        focusMode = false;
        if (sidebarFloats) { panelOverlayOpen = false; sidebarOverlayOpen = !sidebarOverlayOpen; }
        else sidebarVisible = !sidebarVisible;
    }
    function toggleInspector() {
        focusMode = false;
        if (panelFloats) { sidebarOverlayOpen = false; panelOverlayOpen = !panelOverlayOpen; }
        else inspectorVisible = !inspectorVisible;
    }
    function showSidebar() {
        focusMode = false;
        if (sidebarFloats) { panelOverlayOpen = false; sidebarOverlayOpen = true; }
        else sidebarVisible = true;
    }
    function showInspector() {
        focusMode = false;
        if (panelFloats) { sidebarOverlayOpen = false; panelOverlayOpen = true; }
        else inspectorVisible = true;
    }
    function closeOverlays() { sidebarOverlayOpen = false; panelOverlayOpen = false; }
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
    // `length` > 0 also selects that many characters (a search hit), and
    // `newTab` opens the note in a tab of its own even when it is open.
    function openAt(url, position, length, newTab) {
        pendingJump = { url: url.toString(), position: position, length: length || 0 };
        if (newTab) workspace.newTab(url);
        else workspace.openFile(url);
        Qt.callLater(applyPendingJump);
    }
    function applyPendingJump() {
        if (!pendingJump || !activePane || current.fileUrl.toString() !== pendingJump.url) return;
        const position = pendingJump.position;
        const length = pendingJump.length;
        pendingJump = null;
        activePane.jumpTo(position, length);
    }
    Connections {
        target: window.current
        function onFileUrlChanged() { Qt.callLater(window.applyPendingJump); }
    }
    onActivePaneChanged: Qt.callLater(applyPendingJump)

    readonly property alias pagePreview: preview
    HoverPreview { id: preview; host: window; ui: theme }

    function showToast(text, undoFn) { toast.show(text, undoFn); }
    // What the document reports goes to a toast, except the routine news the
    // status bar already shows: opening, saving, a new file, unsaved changes.
    Connections {
        target: window.current
        function onStatusChanged() {
            const status = window.current.status;
            const name = window.current.fileName;
            if (status === "" || status === qsTr("Unsaved") || status === qsTr("Opened %1").arg(name)
                    || status === qsTr("Saved %1").arg(name) || status === qsTr("New file %1").arg(name))
                return;
            window.showToast(status);
        }
    }

    function focusEditor() {
        if (activePane) activePane.focusEditor();
    }
    function createNote(title) {
        if (library) library.createNote(settingsStore.newNoteFolderPath(), title);
        else if (!workspace.createEntry(title, false)) errorDialog.show(workspace.status);
    }
    function runCommand(id) {
        if (id.startsWith("insert-")) {
            if (activePane) activePane.insertBlock(id.slice(7));
            return;
        }
        switch (id) {
        case "switch": commandSheet.show("notes"); break;
        case "palette": commandSheet.show("commands"); break;
        case "toggle-source": viewMode = viewMode === "live" ? "source" : "live"; break;
        case "read": viewMode = viewMode === "read" ? "live" : "read"; break;
        case "back": navigate(-1); break;
        case "forward": navigate(1); break;
        case "new-template": activePane.chooseTemplate(activePane.textEdit.cursorPosition, activePane.textEdit.cursorPosition, true); break;
        case "new-note": createDialog.directory = false; createDialog.open(); break;
        case "new-folder": createDialog.directory = true; createDialog.open(); break;
        case "new-tab": workspace.newTab(); break;
        case "daily-settings": sidebar.openCalendar(true); break;
        case "calendar": sidebar.openCalendar(); break;
        case "daily": if (library) library.openDailyNote(); break;
        case "open": current.openDialog(); break;
        case "save": current.save(); break;
        case "save-as": current.saveAsDialog(); break;
        case "close-tab": closingAll = false; requestTabClose(workspace.activeIndex); break;
        case "choose-folder": folderDialog.open(); break;
        case "find": if (activePane) activePane.openSearch(false); break;
        case "replace": if (activePane) activePane.openSearch(true); break;
        case "search-notes": showSidebar(); Qt.callLater(sidebar.focusSearch); break;
        case "sidebar": toggleSidebar(); break;
        case "inspector": toggleInspector(); break;
        case "focus": focusMode = !focusMode; break;
        case "typewriter": typewriterMode = !typewriterMode; break;
        case "fullscreen": toggleFullScreen(); break;
        case "bookmarks": showSidebar(); sidebar.activate("bookmarks"); break;
        case "bookmark-heading": {
            const pos = activePane.textEdit.cursorPosition;
            const heading = current.outline.filter(h => h.position <= pos).pop();
            if (heading) workspace.addBookmark("file", library.currentPath, heading.title);
            else showToast(qsTr("Move the cursor under a heading first."));
            break;
        }
        case "bookmark-search":
            if (typeof vault !== "undefined" && vault.searchQuery)
                workspace.addBookmark("search", vault.searchQuery, "", vault.searchCaseSensitive, vault.searchRegex);
            else if (library.searchQuery) workspace.addBookmark("search", library.searchQuery);
            else { showSidebar(); sidebar.focusSearch(); }
            break;
        case "pin": if (library && library.currentPath !== "") library.setPinned(library.currentPath, !library.currentPinned); break;
        case "rename": if (sidebar.visible && sidebar.beginRename()) break;
            if (library && library.currentPath !== "") renameDialog.ask(library.currentPath, current.fileName.replace(/\.(md|markdown)$/i, "")); break;
        case "trash": if (library && library.currentPath !== "") {
                if (settingsStore.confirmTrash) trashDialog.ask(library.currentPath, current.fileName);
                else library.trashNote(library.currentPath);
            } break;
        case "export-html": exportDialog.ask("html"); break;
        case "export-pdf": exportDialog.ask("pdf"); break;
        case "print": current.printDocument(); break;
        case "copy-html": current.copyAsHtml(); break;
        case "font": settingsSheet.show("editor"); break;
        case "settings": settingsSheet.show(); break;
        case "bigger": current.increaseTextSize(); break;
        case "smaller": current.decreaseTextSize(); break;
        case "reset-size": current.resetTextSize(); break;
        case "new-window": backend.newWindow(); break;
        case "shortcuts": if (activePane) activePane.showShortcuts(); break;
        case "quit": window.close(); break;
        }
    }
    CommandRegistry { id: registry; host: window; bindMainKeys: true; bindPaneKeys: true }
    // What Settings edits (src/SettingsStore.qml), for the panes and views.
    SettingsStore { id: settingsStore; host: window; registry: registry }
    readonly property var settings: settingsStore
    readonly property string attachmentsFolder: settingsStore.attachmentsFolder
    readonly property var commands: registry.entries

    onClosing: function(event) {
        if (closeConfirmed) return;
        event.accepted = false;
        closingAll = true;
        closeNext();
    }
    Shortcut {
        sequence: "Escape"
        enabled: !preview.visible && (window.sidebarOverlayOpen || window.panelOverlayOpen)
        onActivated: { window.closeOverlays(); window.focusEditor(); }
    }
    Shortcut {
        // Esc leaves focus mode only when nothing nearer to the writer, the
        // find bar or a popup, would take it.
        sequence: "Escape"
        enabled: !preview.visible && window.focusMode && !(window.activePane && window.activePane.searchOpen)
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

    function createWithTemplate(path) { fromTemplate.source = path; fromTemplate.open(); }
    NoteDialog {
        id: fromTemplate
        objectName: "fromTemplateDialog"
        ui: theme
        property string source
        containerWidth: window.width
        containerHeight: window.height
        title: qsTr("New note from template")
        hint: qsTr("Created in your notes folder. Use / to put it in a subfolder.")
        acceptText: qsTr("Create")
        onAcceptedText: function(name) {
            const slash = name.lastIndexOf("/");
            window.library.createFromTemplate(source, slash < 0 ? "" : name.slice(0, slash), name.slice(slash + 1));
        }
        onClosed: window.focusEditor()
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
                if (window.library) window.library.createNote(slash >= 0 ? name.slice(0, slash) : settingsStore.newNoteFolderPath(), slash >= 0 ? name.slice(slash + 1) : name);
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
        hint: settingsStore.updateLinksOnRename ? qsTr("Links to it in other notes are updated too.") : ""
        acceptText: qsTr("Rename")
        onAcceptedText: function(name) { window.library.renameNote(path, name, settingsStore.updateLinksOnRename); }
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
        function onTemplateCursor(url, position) { window.openAt(url, position); }
        function onFailed(message) { errorDialog.show(message); }
        function onCompleted(action, path) {
            const name = path.slice(path.lastIndexOf("/") + 1).replace(/\.(md|markdown)$/i, "");
            if (action === "trashNote") window.showToast(qsTr("Moved “%1” to the trash").arg(name));
            else if (action === "renameNote") window.showToast(qsTr("Renamed to “%1”").arg(name));
            else if (action === "moveNote") window.showToast(qsTr("Moved “%1”").arg(name));
            else if (action === "exportHtml" || action === "exportPdf") window.showToast(qsTr("Exported %1").arg(path.slice(path.lastIndexOf("/") + 1)));
        }
    }

    StatsPopover {
        id: statsPopover
        ui: theme
        host: window
        current: window.current
        pane: window.activePane
        anchorRight: window.width - theme.gap8
        anchorBottom: window.height - (statusBar.visible ? statusBar.height : 0)
        onClosed: window.focusEditor()
    }

    Toast {
        id: toast
        ui: theme
        centerX: centerColumn.x + centerColumn.width / 2
        bottomY: window.height - (statusBar.visible ? statusBar.height : 0)
    }

    Menu {
        id: actionsMenu
        objectName: "noteActions"
        Repeater {
            model: ["save", "save-as", "open", "rename", "pin", "export-html", "export-pdf", "palette", "shortcuts", "settings"]
            delegate: MenuItem {
                required property string modelData
                readonly property var entry: window.commands.find(c => c.id === modelData)
                text: entry.title
                enabled: entry.enabled !== false
                onTriggered: window.runCommand(modelData)
            }
        }
    }

    SettingsSheet {
        id: settingsSheet
        ui: theme
        store: settingsStore
        registry: registry
        host: window
        workspace: window.workspace
        containerWidth: window.width
        containerHeight: window.height
        onClosed: Qt.callLater(window.focusEditor)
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
        onCommandTriggered: function(id) { Qt.callLater(registry.run, id); }
        onHeadingRequested: function(position) { window.activePane.jumpTo(position); }
        onTagRequested: function(tag) { window.showSidebar(); sidebar.showTag(tag); }
        onCreateNote: function(title) { window.createNote(title); }
        onClosed: Qt.callLater(window.focusEditor)
    }

    Item {
        id: body
        anchors.fill: parent
        // Right-to-left languages read the whole window mirrored.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Item {
                id: sidebarSlot
                visible: window.sidebarShown && !window.sidebarFloats
                Layout.preferredWidth: sidebar.width
                Layout.fillHeight: true
            }
            Rectangle {
                visible: sidebarSlot.visible
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: resize.containsMouse ? theme.accent : theme.hairline
                z: 2
                MouseArea {
                    id: resize
                    anchors.centerIn: parent
                    width: 7
                    height: parent.height
                    hoverEnabled: true
                    cursorShape: Qt.SplitHCursor
                    property real origin
                    onPressed: mouse => origin = mapToItem(window.contentItem, mouse.x, 0).x
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const x = mapToItem(window.contentItem, mouse.x, 0).x;
                        const direction = Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1;
                        window.sidebarSize = Math.max(theme.s(200), Math.min(theme.s(420), sidebar.width + direction * (x - origin)));
                        origin = x;
                    }
                    onReleased: backend.setUiState("sidebarWidth", window.sidebarSize)
                    onDoubleClicked: { window.sidebarSize = theme.sidebarWidth; backend.setUiState("sidebarWidth", window.sidebarSize); }
                }
            }

            ColumnLayout {
                id: centerColumn
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                TabStrip {
                    id: tabStrip
                    objectName: "topBar"
                    ui: theme
                    workspace: window.workspace
                    visible: !window.chromeHidden
                    opacity: window.chromeOpacity
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    sidebarOpen: window.sidebarShown
                    inspectorOpen: window.panelShown
                    onToggleSidebar: window.toggleSidebar()
                    onToggleInspector: window.toggleInspector()
                    viewMode: window.viewMode
                    onViewModeRequested: mode => window.viewMode = mode
                    canGoBack: window.visit > 0
                    canGoForward: window.visit + 1 < window.visits.length
                    onGoBack: window.navigate(-1)
                    onGoForward: window.navigate(1)
                    onOpenNoteMenu: actionsMenu.popup(noteMenuAnchor, noteMenuAnchor.width - actionsMenu.width, noteMenuAnchor.height)
                    onCloseTab: function(index) { window.closingAll = false; window.requestTabClose(index); }
                }
                Rectangle { visible: tabStrip.visible; opacity: window.chromeOpacity; Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }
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
                            typewriter: window.typewriterMode || window.focusMode
                            visible: workspace.activeIndex === index
                            onCloseReady: window.finishTabClose(index)
                        }
                    }
                }
                StatusBar {
                    id: statusBar
                    objectName: "statusBar"
                    visible: !window.chromeHidden
                    opacity: window.chromeOpacity
                    Layout.fillWidth: true
                    ui: theme
                    current: window.current
                    pane: window.activePane
                    library: window.library
                    workspace: window.workspace
                    viewMode: window.viewMode
                    typewriter: window.typewriterMode
                    saveFailed: !!(pane && pane.saveFailed)
                    onRetrySave: window.current.save()
                    goals: statsPopover
                    onWordsClicked: statsPopover.opened ? statsPopover.close() : statsPopover.open()
                    onLinksClicked: { inspector.showTab("links"); window.showInspector(); }
                    onFolderClicked: folderPath => { window.showSidebar(); sidebar.revealFolder(folderPath); }
                }
            }

            Rectangle { visible: panelSlot.visible; Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.hairline }
            Item {
                id: panelSlot
                visible: window.panelShown && !window.panelFloats
                Layout.preferredWidth: inspector.width
                Layout.fillHeight: true
            }
        }

        // A click outside a floating panel closes it.
        MouseArea {
            objectName: "overlayDismiss"
            anchors.fill: parent
            z: 10
            visible: (window.sidebarShown && window.sidebarFloats) || (window.panelShown && window.panelFloats)
            onPressed: window.closeOverlays()
        }
        // Floating, a panel lifts on the Popover look: an outline on its
        // open edge and a shadow band past it.
        Rectangle {
            z: 11
            visible: sidebar.visible && window.sidebarFloats
            anchors.left: sidebar.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: theme.s(12)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, theme.shadowPopover.opacity) }
                GradientStop { position: 1; color: "transparent" }
            }
            Rectangle { width: 1; height: parent.height; color: theme.outline }
        }
        Rectangle {
            z: 11
            visible: inspector.visible && window.panelFloats
            anchors.right: inspector.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: theme.s(12)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, theme.shadowPopover.opacity) }
            }
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: theme.outline }
        }

        NotesSidebar {
            id: sidebar
            objectName: "notesSidebar"
            ui: theme
            workspace: window.workspace
            library: window.library
            current: window.current
            visible: window.sidebarShown
            opacity: window.chromeOpacity
            z: window.sidebarFloats ? 11 : 0
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: window.sidebarFloats ? Math.min(window.sidebarSize, window.width - theme.s(64))
                                        : Math.min(window.sidebarSize, window.width * 0.36)
            onSettingsRequested: window.runCommand("settings")
            updateLinksOnRename: settingsStore.updateLinksOnRename
            confirmTrash: settingsStore.confirmTrash
            onOpenUrl: function(url) { window.sidebarOverlayOpen = false; window.workspace.openFile(url); }
            onOpenAt: function(url, position) { window.sidebarOverlayOpen = false; window.openAt(url, position); }
            onOpenMatch: function(url, position, length, newTab) {
                window.sidebarOverlayOpen = false;
                window.openAt(url, position, length, newTab);
            }
            searchViewSource: "SearchView.qml"
            onChooseFolder: folderDialog.open()
            onCreateRequested: function(directory) { createDialog.directory = directory; createDialog.open(); }
            onMoveRequested: function(source, destination) { window.moveNote(source, destination); }
            onDismissed: window.focusEditor()
        }

        RightPanel {
            id: inspector
            objectName: "inspector"
            HoverHandler {
                enabled: "backlinksOpen" in inspector
                onPointChanged: if (hovered) preview.trackBacklink(inspector, point)
                onHoveredChanged: if (!hovered) preview.leave(inspector)
            }
            ui: theme
            current: window.current
            library: window.library
            pane: window.activePane
            folderPath: window.workspace.folderPath
            // Docked beside the editor, or floating over it in a narrow window.
            visible: window.panelShown
            opacity: window.chromeOpacity
            z: window.panelFloats ? 11 : 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.min(theme.inspectorWidth, window.width - theme.s(64))
            onOpenUrl: function(url) { window.workspace.openFile(url); }
            onOpenAt: function(url, position, newTab) { window.openAt(url, position, 0, newTab); }
            onNotify: function(text, undo) { window.showToast(text, undo); }
            onClose: { if (window.panelFloats) window.panelOverlayOpen = false; else window.inspectorVisible = false; }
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
