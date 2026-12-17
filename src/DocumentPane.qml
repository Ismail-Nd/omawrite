import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import QtQuick.Window
import "EditorMutations.js" as EditorMutations

Item {
    id: win
    objectName: "documentPane"
    required property var backend
    required property var hostWindow
    property var workspace
    required property var ui
    property int tabIndex: 0
    // Focus mode hides the formatting bar and the status bar, leaving the text.
    property bool chromeHidden: false
    // Typewriter scrolling keeps the caret's line at the middle of the view.
    property bool typewriter: false
    signal closeReady()
    onVisibleChanged: if (visible) editor.forceActiveFocus()
    onTypewriterChanged: if (typewriter) Qt.callLater(editorFlick.ensureCursorVisible)

    function focusEditor() { editor.forceActiveFocus(); }
    function openFontPicker() { fontPicker.open(); }
    function showShortcuts() { shortcutsDialog.open(); }
    function jumpTo(position) {
        editor.forceActiveFocus();
        editor.cursorPosition = Math.max(0, Math.min(editor.length, position));
        // Bring the heading to the upper third rather than the bottom edge.
        var top = editor.y + editor.cursorRectangle.y;
        editorFlick.scrollTo(editorFlick.clampContentY(top - editorFlick.height / 3));
    }
    // The document's ATX headings, outside code fences, for the inspector when
    // the backend has no outline of its own.
    function headings() {
        var text = editor.getText(0, editor.length);
        var out = [];
        let fence = false;
        let position = 0;
        let lines = text.split("\n");
        for (let i = 0; i < lines.length; ++i) {
            let line = lines[i];
            if (/^\s{0,3}(```|~~~)/.test(line)) fence = !fence;
            else if (!fence) {
                let match = line.match(/^ {0,3}(#{1,6})\s+(.*?)\s*#*\s*$/);
                if (match && match[2].length > 0)
                    out.push({ level: match[1].length, title: match[2], position: position });
            }
            position += line.length + 1;
        }
        return out;
    }

    readonly property bool darkMode: backend.darkMode
    readonly property color pageColor: backend.themeBackground
    readonly property color textColor: backend.themeForeground
    readonly property color mutedColor: ui.icon
    readonly property color selectionFill: backend.themeSelection
    readonly property color selectionTextColor: backend.themeSelectionForeground
    // The desktop's text size knob (GNOME's text-scaling-factor, which
    // `omarchy display text size` drives) anchored so its 12px default leaves
    // the app at the sizes it was designed around, times the user's own
    // text size set with Ctrl+= / Ctrl+- / Ctrl+wheel.
    readonly property real textScale: backend.textScale
    readonly property int editorFontPixelSize: scaledSize(20)
    readonly property int footerHeight: chromeHidden ? scaledSize(8) : ui.statusHeight
    readonly property int toolbarHeight: chromeHidden ? 0 : scaledSize(34)
    // Never wider than the Flickable's viewport, whatever the floor asks for:
    // a tiling compositor can resize the window below its minimum width.
    readonly property int editorWidth: Math.min(
        Math.round(writerFontMetrics.averageCharacterWidth * 68),
        Math.max(360, width - Math.round(writerFontMetrics.averageCharacterWidth * 20)),
        Math.max(0, width - 48))
    property bool closeConfirmed: false
    property bool searchOpen: false
    property bool searchUpdating: false
    property var searchMatches: []
    property int searchMatchIndex: -1
    property url pendingOpenUrl
    property string pendingAction: ""
    property bool replaceOpen: false
    property bool awaitingPendingSave: false



    function requestClose() {
        if (!backend.modified) { closeReady(); return; }
        pendingAction = "close";
        if (!unsavedChangesDialog.opened) unsavedChangesDialog.open();
    }

    function requestOpen(url) { workspace.openFile(url); }

    function completePendingAction() {
        var action = pendingAction;
        pendingAction = "";
        if (action === "close") {
            closeReady();
        } else if (action === "open") {
            backend.open(pendingOpenUrl);
        }
    }

    FontMetrics {
        id: writerFontMetrics
        font.family: backend.editorFont
        font.pixelSize: win.editorFontPixelSize
    }

    // Every hardcoded size in the interface is expressed at text scale 1.
    function scaledSize(pixels) {
        return Math.max(1, Math.round(pixels * win.textScale));
    }

    function toggleFullScreen() { hostWindow.toggleFullScreen(); }

    // Only the search field and the next and previous controls select a
    // match. When the document changes underneath, the matches follow along
    // without taking the writer's caret.
    function updateSearch(selectMatch) {
        searchDelay.stop();
        var previous = searchMatchIndex >= 0 ? searchMatches[searchMatchIndex] : 0;
        searchMatches = backend.searchMatches(searchField.text);
        searchMatchIndex = selectMatch ? (searchMatches.length > 0 ? 0 : -1)
                                       : matchAtOrAfter(previous);
        showSearchMatch(selectMatch);
    }

    function matchAtOrAfter(position) {
        for (var i = 0; i < searchMatches.length; ++i) {
            if (searchMatches[i] >= position)
                return i;
        }
        return searchMatches.length > 0 ? 0 : -1;
    }

    function showSearchMatch(selectMatch) {
        var start = searchMatchIndex >= 0 ? searchMatches[searchMatchIndex] : -1;
        searchUpdating = true;
        backend.setSearchHighlight(searchField.text, start);
        if (selectMatch && start >= 0) {
            editor.select(start, start + searchField.text.length);
            editorFlick.ensureCursorVisible();
        }
        searchUpdating = false;
    }

    // Typing in the search field waits for a pause before searching, so
    // anything that acts on the matches catches up with the field first.
    function flushSearch() {
        if (searchDelay.running)
            updateSearch(true);
    }

    function moveSearch(direction) {
        // A pending search lands on its first match, which is where the
        // writer meant to go, rather than one past it.
        if (searchDelay.running) {
            updateSearch(true);
            return;
        }
        if (searchMatches.length === 0)
            return;
        searchMatchIndex = (searchMatchIndex + direction + searchMatches.length)
                           % searchMatches.length;
        showSearchMatch(true);
    }

    // The matches stop following the field and the text while the bar is
    // closed, and a search still waiting for a pause is dropped on closing,
    // so opening the bar searches again for what the field holds.
    function openSearch(withReplace) {
        searchOpen = true;
        if (withReplace)
            replaceOpen = true;
        searchField.forceActiveFocus();
        searchField.selectAll();
        // A search still waiting in an open bar lands on its first match.
        updateSearch(searchDelay.running);
    }

    function closeSearch() {
        searchDelay.stop();
        // Hand focus to the editor before hiding the bar. Hiding the field
        // that holds focus leaves the input method with nothing focused for
        // a moment, and fcitx5 can then miss the next Ctrl+F.
        Qt.inputMethod.reset();
        editor.forceActiveFocus();
        searchOpen = false;
        searchUpdating = true;
        backend.setSearchHighlight("", -1);
        editor.deselect();
        searchUpdating = false;
        replaceOpen = false;
    }

    // Restyling a large document for each letter typed makes typing a word
    // stall, so the search waits until the typing pauses.
    Timer {
        id: searchDelay
        interval: 150
        onTriggered: win.updateSearch(true)
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+S"
        onActivated: backend.save()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+H"
        onActivated: win.openSearch(true)
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+B"
        context: Qt.WindowShortcut
        onActivated: editor.wrapSelection("**")
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+I"
        context: Qt.WindowShortcut
        onActivated: editor.wrapSelection("*")
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+Shift+X"
        context: Qt.WindowShortcut
        onActivated: editor.wrapSelection("~~")
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+K"
        context: Qt.WindowShortcut
        onActivated: editor.insertLink()
    }

    Shortcut {
        enabled: win.visible
        sequences: ["Ctrl+?", "Ctrl+/", "F1"]
        onActivated: shortcutsDialog.open()
    }

    Shortcut {
        enabled: win.visible
        // Ctrl++ is a different shortcut to Qt, not a shifted Ctrl+=, and it is
        // the only one a layout that puts + on its own key can reach.
        sequences: ["Ctrl+=", "Ctrl++"]
        onActivated: backend.increaseTextSize()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+-"
        onActivated: backend.decreaseTextSize()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+0"
        onActivated: backend.resetTextSize()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+O"
        onActivated: backend.openDialog()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+N"
        onActivated: workspace.newTab()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+Shift+S"
        onActivated: backend.saveAsDialog()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+Alt+P"
        onActivated: backend.printDocument()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+Shift+C"
        onActivated: backend.copyAsHtml()
    }

    Shortcut {
        enabled: win.visible
        sequences: ["Meta+F", "F11"]
        onActivated: toggleFullScreen()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+Z"
        context: Qt.WindowShortcut
        onActivated: editor.undo()
    }

    Shortcut {
        enabled: win.visible
        sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]
        context: Qt.WindowShortcut
        onActivated: editor.redo()
    }

    Shortcut {
        enabled: win.visible
        sequence: "Ctrl+F"
        onActivated: win.openSearch(false)
    }

    Shortcut {
        sequence: "Ctrl+G"
        enabled: win.visible && win.searchOpen
        onActivated: win.moveSearch(1)
    }

    Connections {
        target: backend

        function onOpenDialogRequested() {
            openFileDialog.open();
        }

        function onSaveDialogRequested(suggestedUrl) {
            saveFileDialog.selectedFile = suggestedUrl;
            saveFileDialog.open();
        }

        function onSaveSucceeded() {
            // Only a save the writer chose in the prompt carries out the
            // pending close or open, never an auto-save that lands meanwhile.
            const confirmed = win.awaitingPendingSave;
            win.awaitingPendingSave = false;
            if (confirmed && win.pendingAction !== "")
                win.completePendingAction();
        }

        function onSaveFailed() {
            // A failed save leaves the document as it was, so the close or
            // open it was for is off; a later save must not carry it out.
            win.awaitingPendingSave = false;
            win.pendingAction = "";
        }

        function onExternalChangeDetected(deleted, locallyModified) {
            workspace.activeIndex = win.tabIndex;
            externalChangeDialog.deleted = deleted;
            externalChangeDialog.locallyModified = locallyModified;
            externalChangeDialog.open();
        }
    }

    Dialogs.FileDialog {
        id: openFileDialog
        title: qsTr("Open File")
        fileMode: Dialogs.FileDialog.OpenFile
        nameFilters: [qsTr("Markdown files (*.md *.markdown)"), qsTr("All files (*)")]
        onAccepted: win.requestOpen(selectedFile)
    }

    Dialogs.FileDialog {
        id: saveFileDialog
        title: qsTr("Save File")
        fileMode: Dialogs.FileDialog.SaveFile
        nameFilters: [qsTr("Markdown files (*.md *.markdown)"), qsTr("All files (*)")]
        onAccepted: backend.saveAs(selectedFile)
        onRejected: {
            win.awaitingPendingSave = false;
            win.pendingAction = "";
        }
    }

    UnsavedChangesDialog {
        id: unsavedChangesDialog
        surfaceColor: win.ui.floating
        outlineColor: win.ui.outline
        cornerRadius: win.ui.radiusCard
        objectName: "unsavedChangesDialog"
        fileName: backend.fileName
        darkMode: win.darkMode
        textScale: win.textScale
        textColor: win.textColor
        strongTextColor: win.textColor
        activeButtonColor: backend.themeAccent
        containerWidth: win.width
        containerHeight: win.height

        // Discard must still mean discard, so nothing is auto-saved while
        // the writer decides.
        onAboutToShow: backend.holdAutoSave(true)
        onClosed: backend.holdAutoSave(false)

        onDiscardRequested: {
            backend.discardRecovery();
            win.completePendingAction();
        }

        onSaveRequested: {
            win.awaitingPendingSave = true;
            backend.save();
        }
        onCancelRequested: win.pendingAction = ""
    }

    ExternalChangeDialog {
        id: externalChangeDialog
        surfaceColor: win.ui.floating
        outlineColor: win.ui.outline
        cornerRadius: win.ui.radiusCard
        darkMode: win.darkMode
        textScale: win.textScale
        textColor: win.textColor
        strongTextColor: win.textColor
        activeButtonColor: backend.themeAccent
        containerWidth: win.width
        containerHeight: win.height

        onKeepRequested: backend.keepExternalVersion()
        onReloadRequested: backend.reloadFromDisk()
    }

    ShortcutsDialog {
        id: shortcutsDialog
        scrimColor: win.ui.scrim
        surfaceColor: win.ui.floating
        outlineColor: win.ui.outline
        cornerRadius: win.ui.radiusCard
        darkMode: win.darkMode
        textScale: win.textScale
        textColor: win.textColor
        activeButtonColor: backend.themeAccent
        containerWidth: win.width
        containerHeight: win.height
    }

    // Formatting, quiet until the pointer comes near: icons at 0.3 that rise
    // to the usual 0.55 while the bar is hovered.
    Row {
        id: formatting
        z: 2
        spacing: win.scaledSize(2)
        visible: !win.chromeHidden
        anchors.top: parent.top
        anchors.topMargin: win.scaledSize(4)
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: formattingHover.hovered ? 1 : 0.6
        HoverHandler { id: formattingHover }
        Repeater {
            model: [
                { icon: "bold", label: qsTr("Bold · Ctrl+B") },
                { icon: "italic", label: qsTr("Italic · Ctrl+I") },
                { icon: "heading1", label: qsTr("Heading 1") },
                { icon: "heading2", label: qsTr("Heading 2") },
                { icon: "list", label: qsTr("Bullet list") },
                { icon: "task", label: qsTr("Task list") },
                { icon: "code", label: qsTr("Inline code") },
                { icon: "link", label: qsTr("Link · Ctrl+K") }
            ]
            delegate: OutlineIconButton {
                required property var modelData
                iconName: modelData.icon
                iconColor: win.textColor
                tooltip: modelData.label
                radius: win.ui.radiusSmall
                iconSize: win.ui.iconSize
                implicitWidth: win.ui.iconButton
                implicitHeight: win.ui.iconButton
                onClicked: {
                    if (modelData.icon === "bold") editor.wrapSelection("**");
                    else if (modelData.icon === "italic") editor.wrapSelection("*");
                    else if (modelData.icon === "code") editor.wrapSelection("`");
                    else if (modelData.icon === "link") editor.insertLink();
                    else win.prefixLines(modelData.icon === "heading1" ? "# " : modelData.icon === "heading2" ? "## " : modelData.icon === "list" ? "- " : "- [ ] ");
                    editor.forceActiveFocus();
                }
            }
        }
    }
    function prefixLines(prefix) {
        const text = editor.getText(0, editor.length);
        const start = editor.selectionStart === 0 ? 0 : text.lastIndexOf("\n", editor.selectionStart - 1) + 1;
        let end = text.indexOf("\n", editor.selectionEnd);
        if (end < 0) end = text.length;
        const replacement = text.substring(start, end).split("\n").map(function(line) { return prefix + line; }).join("\n");
        editor.replaceText(start, end, replacement);
    }

    // The [[ link picker and the / insert menu share one popover at the caret.
    // It opens on the key that starts it, follows what is typed after, and
    // closes when the caret leaves what it started.
    readonly property var library: typeof notes !== "undefined" ? notes : null
    property string popoverKind: ""      // "", "wiki" or "slash"
    property int popoverStart: -1        // where its [[ or / is
    property string popoverQuery: ""

    readonly property var slashItems: [
        { id: "h1", title: qsTr("Heading 1"), detail: "#", icon: "heading1", keys: "h1 heading title", line: "# " },
        { id: "h2", title: qsTr("Heading 2"), detail: "##", icon: "heading2", keys: "h2 heading", line: "## " },
        { id: "h3", title: qsTr("Heading 3"), detail: "###", icon: "heading3", keys: "h3 heading", line: "### " },
        { id: "task", title: qsTr("Task list"), detail: "- [ ]", icon: "task", keys: "todo checkbox task", line: "- [ ] " },
        { id: "bullet", title: qsTr("Bullet list"), detail: "-", icon: "list", keys: "bullet list unordered", line: "- " },
        { id: "numbered", title: qsTr("Numbered list"), detail: "1.", icon: "list-numbered", keys: "numbered ordered list", line: "1. " },
        { id: "quote", title: qsTr("Quote"), detail: ">", icon: "quote", keys: "quote blockquote", line: "> " },
        { id: "code", title: qsTr("Code block"), detail: "```", icon: "code", keys: "code block fence", block: "```\n\n```", caret: 4 },
        { id: "table", title: qsTr("Table"), detail: "3 × 3", icon: "table", keys: "table grid",
          block: "| " + qsTr("Column") + " | " + qsTr("Column") + " | " + qsTr("Column") + " |\n| --- | --- | --- |\n|  |  |  |\n|  |  |  |",
          select: [2, 2 + qsTr("Column").length] },
        { id: "divider", title: qsTr("Divider"), detail: "---", icon: "divider", keys: "divider rule horizontal line hr", block: "---\n" },
        { id: "link", title: qsTr("Link"), detail: "[ ]( )", icon: "link", keys: "link url", inline: "link" },
        { id: "image", title: qsTr("Image"), detail: "![ ]( )", icon: "image", keys: "image picture", inline: "image" },
        { id: "date", title: qsTr("Date and time"), detail: "", icon: "calendar", keys: "date time now today", inline: "date" }
    ]

    // Letters in order, earlier and adjacent ones scoring higher, as the
    // quick switcher ranks; -1 when the letters aren't there.
    function fuzzyScore(text, pattern) {
        if (pattern === "") return 0;
        const t = text.toLowerCase();
        const p = pattern.toLowerCase();
        let score = 0, ti = 0, run = 0;
        for (let pi = 0; pi < p.length; ++pi) {
            const found = t.indexOf(p[pi], ti);
            if (found < 0) return -1;
            run = found === ti ? run + 1 : 0;
            score += 10 + run * 5 - Math.min(found - ti, 10);
            if (found === 0 || " /-_".indexOf(t[found - 1]) >= 0) score += 8;
            ti = found + 1;
        }
        return score - t.length * 0.1;
    }

    // Called once the key has landed, with where it was typed: keys that
    // arrive in a burst are all in the text by then, so the check looks at
    // the character typed rather than the one before the caret.
    function maybeOpenPopover(kind, at) {
        if (popoverKind !== "" || at < 0 || backend.insideFence(at))
            return;
        if (kind === "wiki") {
            if (at < 1 || editor.getText(at - 1, at + 1) !== "[[") return;
            popoverStart = at - 1;
        } else {
            // At the start of a line or after a space, so a path or a
            // fraction stays as typed.
            if (editor.getText(at, at + 1) !== "/") return;
            const before = at >= 1 ? editor.getText(at - 1, at) : "\n";
            if (before !== "\n" && before !== " " && before !== "\t" && before !== "\u2029") return;
            popoverStart = at;
        }
        popoverKind = kind;
        refreshPopover();
    }

    function closePopover() {
        popoverKind = "";
        popoverStart = -1;
        popoverQuery = "";
        if (popover.opened) popover.close();
        popover.rows = [];
    }

    function refreshPopover() {
        if (popoverKind === "") return;
        const pos = editor.cursorPosition;
        const marker = popoverKind === "wiki" ? 2 : 1;
        if (pos < popoverStart + marker || editor.selectionStart !== editor.selectionEnd) {
            closePopover();
            return;
        }
        const typed = editor.getText(popoverStart, pos);
        if (popoverKind === "wiki") {
            if (typed.slice(0, 2) !== "[[" || /[\[\]\n\u2029]/.test(typed.slice(2))) { closePopover(); return; }
            popoverQuery = typed.slice(2);
            if (library) library.quickQuery = popoverQuery.split("#")[0].split("|")[0].trim();
            rebuildWikiRows();
        } else {
            if (typed[0] !== "/" || !/^[^\s\/]*$/.test(typed.slice(1))) { closePopover(); return; }
            popoverQuery = typed.slice(1);
            const q = popoverQuery;
            const rows = slashItems
                .map(function(item) {
                    const score = Math.max(fuzzyScore(item.title, q), fuzzyScore(item.keys, q));
                    return { item: item, score: score };
                })
                .filter(function(r) { return r.score >= 0; });
            if (q !== "") rows.sort(function(a, b) { return b.score - a.score; });
            showPopoverRows(rows.map(function(r) {
                return { title: r.item.title, detail: r.item.detail, icon: r.item.icon, item: r.item };
            }));
        }
    }

    function rebuildWikiRows() {
        if (popoverKind !== "wiki") return;
        const q = popoverQuery.split("#")[0].split("|")[0].trim();
        let rows = [];
        if (library) {
            const results = library.quickResults;
            for (let i = 0; i < results.count && rows.length < 20; ++i) {
                const r = results.get(i);
                rows.push({ title: r.title, detail: r.folder, icon: "file", name: r.title });
            }
        }
        if (q !== "" && !rows.some(function(r) { return r.title.toLowerCase() === q.toLowerCase(); }))
            rows.push({ title: qsTr("Link to “%1”").arg(q), detail: qsTr("New note"), icon: "file-plus", name: q });
        showPopoverRows(rows);
    }

    function showPopoverRows(rows) {
        // Nothing matches: the popover steps aside and the text stays as typed.
        if (rows.length === 0) {
            popover.rows = [];
            if (popover.opened) popover.close();
            return;
        }
        const changed = JSON.stringify(rows.map(function(r) { return r.title; }))
                     !== JSON.stringify(popover.rows.map(function(r) { return r.title; }));
        popover.rows = rows;
        if (changed) popover.currentIndex = 0;
        placePopover();
        if (!popover.opened) popover.open();
    }

    // Below the caret's line, or above it when that would run off the view.
    function placePopover() {
        const rect = editor.cursorRectangle;
        popover.x = Math.max(0, Math.min(rect.x, editor.width - popover.width));
        const below = rect.y + rect.height + ui.s(4);
        const bottomInView = editor.y + below + popover.height - editorFlick.contentY;
        popover.y = bottomInView > editorFlick.height && rect.y - popover.height - ui.s(4) - editorFlick.contentY + editor.y > 0
            ? rect.y - popover.height - ui.s(4) : below;
    }

    function acceptPopover(index) {
        const row = popover.rows[index];
        if (!row || popoverKind === "") { closePopover(); return; }
        const kind = popoverKind;
        const start = popoverStart;
        let end = editor.cursorPosition;
        closePopover();
        if (kind === "wiki") {
            // A closing ]] already there is taken over rather than doubled.
            if (editor.getText(end, end + 2) === "]]") end += 2;
            EditorMutations.replaceRange(editor, start, end, "[[" + row.name + "]]");
            return;
        }
        insertSlashItem(row.item, start, end);
    }

    function insertSlashItem(item, start, end) {
        const text = editor.getText(0, start);
        const lineStart = text.lastIndexOf("\n") + 1;
        const atLineStart = /^[ \t]*$/.test(text.slice(lineStart));
        // A line's kind starts its own line; mid-line it begins a new one.
        const lead = atLineStart ? "" : "\n";
        if (item.line !== undefined) {
            EditorMutations.replaceRange(editor, start, end, lead + item.line);
        } else if (item.block !== undefined) {
            const block = lead + item.block;
            if (item.select)
                EditorMutations.replaceRange(editor, start, end, block, lead.length + item.select[0], lead.length + item.select[1]);
            else if (item.caret !== undefined)
                EditorMutations.replaceRange(editor, start, end, block, lead.length + item.caret, lead.length + item.caret);
            else
                EditorMutations.replaceRange(editor, start, end, block);
        } else if (item.inline === "link") {
            const label = qsTr("link text");
            EditorMutations.replaceRange(editor, start, end, "[" + label + "](https://)", 1, 1 + label.length);
        } else if (item.inline === "image") {
            const alt = qsTr("description");
            EditorMutations.replaceRange(editor, start, end, "![" + alt + "](image.png)", 2, 2 + alt.length);
        } else if (item.inline === "date") {
            // Written into the note, so in a form any reader and tool
            // understands rather than the interface language's.
            EditorMutations.replaceRange(editor, start, end, Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm"));
        }
    }

    // Ctrl+click or Ctrl+Enter on a [[link]] opens its note, and asks before
    // making one that isn't there yet.
    function openWikiLink(target) {
        if (!library || target === "") return false;
        const path = library.resolveWikiLink(target);
        if (path !== "") library.openNote(path);
        else createLinkDialog.ask(target);
        return true;
    }

    // What Ctrl+Enter does where the caret is: follow a link, or tick a task.
    function activateAtCaret() {
        const target = backend.wikiLinkAt(editor.cursorPosition);
        if (target !== "") return openWikiLink(target);
        const caret = editor.cursorPosition;
        if (backend.toggleTask(caret, false)) {
            editor.cursorPosition = caret;
            return true;
        }
        return false;
    }

    Connections {
        target: win.library ? win.library.quickResults : null
        ignoreUnknownSignals: true
        enabled: win.popoverKind === "wiki"
        function onModelReset() { Qt.callLater(win.rebuildWikiRows); }
        function onCountChanged() { Qt.callLater(win.rebuildWikiRows); }
    }

    ConfirmDialog {
        id: createLinkDialog
        objectName: "createLinkDialog"
        ui: win.ui
        property string target
        function ask(name) {
            target = name;
            title = qsTr("Create “%1”?").arg(name);
            message = qsTr("No note is called that yet. It is created in your notes folder, and the link then leads to it.");
            open();
        }
        containerWidth: win.width
        containerHeight: win.height
        acceptText: qsTr("Create")
        onConfirmed: {
            const slash = target.lastIndexOf("/");
            win.library.createNote(slash >= 0 ? target.slice(0, slash) : "", slash >= 0 ? target.slice(slash + 1) : target);
        }
        onClosed: editor.forceActiveFocus()
    }

    Item {
        anchors.fill: parent

        Flickable {
            id: editorFlick
            objectName: "editorScroll"
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            // Inset the scrolling area by the formatting bar above and the
            // status bar below, so scrolled text never runs under either.
            anchors.topMargin: win.toolbarHeight + win.scaledSize(6)
            anchors.bottomMargin: win.footerHeight
            clip: true
            contentWidth: width
            // Typewriter scrolling needs room to bring the last line up to the
            // middle, so the page runs on by half the view below the text.
            contentHeight: Math.max(height, editor.y + editor.implicitHeight
                                    + (win.typewriter ? Math.round(height / 2) : 220))
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                // Wheel scrolling moves contentY directly rather than
                // flicking the Flickable, so the bar has to be told about
                // that activity; linger briefly after the last event.
                active: hovered || pressed || wheelScroll.running || scrollLinger.running
            }

            // Also lingers after paging through the document from the
            // keyboard, so the bar shows where the jump landed. Writing past
            // the bottom edge scrolls too, but leaves the bar hidden.
            Timer {
                id: scrollLinger
                objectName: "scrollLinger"
                interval: 600
            }

            // Flickable turns a wheel notch into a flick sized by the small
            // application font, which crawls next to a browser. Reproduce
            // Chromium's wheel physics instead (cc::ScrollOffsetAnimationCurve):
            // each notch moves 3 lines of 40px towards a running target, the
            // animation gets shorter as the outstanding distance grows, and a
            // notch landing mid-animation carries the current velocity into
            // the new curve, so sustained spinning keeps picking up speed.
            readonly property real wheelStep: win.scaledSize(120)

            FrameAnimation {
                id: wheelScroll
                running: false

                property real startY: 0
                property real targetY: 0
                property real duration: 0.2
                // Cubic bezier easing; ease-in-out (0.42, 0, 0.58, 1) for a
                // fresh scroll, with y1 tilted on retarget so the curve's
                // initial slope matches the velocity it inherits.
                property real cx1: 0.42
                property real cy1: 0
                readonly property real cx2: 0.58
                readonly property real cy2: 1

                onTriggered: {
                    var x = elapsedTime / duration;
                    if (x >= 1) {
                        editorFlick.contentY = editorFlick.snapToPixel(targetY);
                        stop();
                        return;
                    }
                    editorFlick.contentY = editorFlick.snapToPixel(
                        startY + (targetY - startY) * curveY(solveCurve(x)));
                }

                function begin(from, to, dur, slope) {
                    startY = from;
                    targetY = to;
                    duration = dur;
                    cx1 = 0.42;
                    cy1 = 0.42 * Math.max(-1000, Math.min(1000, slope));
                    restart();
                }

                function retarget(newTarget) {
                    var s = solveCurve(Math.min(1, elapsedTime / duration));
                    var pos = startY + (targetY - startY) * curveY(s);
                    var delta = newTarget - pos;
                    if (Math.abs(delta) < 0.5) {
                        editorFlick.contentY = newTarget;
                        stop();
                        return;
                    }

                    var velocity = curveDY(s) / Math.max(1e-6, curveDX(s))
                        * (targetY - startY) / duration;
                    var dur = editorFlick.wheelDuration(delta);
                    // When already moving faster than the eased curve would,
                    // bound the duration by the time to target at the current
                    // velocity; the 2.5x covers the ease-out tail.
                    if (velocity !== 0 && delta / velocity > 0)
                        dur = Math.min(dur, delta / velocity * 2.5);
                    begin(pos, newTarget, dur, velocity * dur / delta);
                }

                // Cubic bezier through (0,0), (cx1,cy1), (cx2,cy2), (1,1),
                // evaluated by Newton-solving the curve parameter from x.
                function curveX(s) { return 3 * s * (1 - s) * ((1 - s) * cx1 + s * cx2) + s * s * s; }
                function curveY(s) { return 3 * s * (1 - s) * ((1 - s) * cy1 + s * cy2) + s * s * s; }
                function curveDX(s) { return 3 * (1 - s) * (1 - s) * cx1 + 6 * (1 - s) * s * (cx2 - cx1) + 3 * s * s * (1 - cx2); }
                function curveDY(s) { return 3 * (1 - s) * (1 - s) * cy1 + 6 * (1 - s) * s * (cy2 - cy1) + 3 * s * s * (1 - cy2); }

                function solveCurve(x) {
                    var s = x;
                    for (var i = 0; i < 8; ++i) {
                        var error = curveX(s) - x;
                        if (Math.abs(error) < 0.001)
                            break;
                        var d = curveDX(s);
                        if (Math.abs(d) < 1e-6)
                            break;
                        s = Math.max(0, Math.min(1, s - error / d));
                    }
                    return s;
                }
            }

            WheelHandler {
                // Wayland compositors route every pointer's scroll through
                // one seat device that Qt classifies as a touchpad, so the
                // device type cannot tell a mouse wheel from two-finger
                // scrolling. Distinguish by event shape instead: discrete
                // wheel notches arrive with only angleDelta set, while
                // finger scrolling carries pixel-precise pixelDelta.
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function(wheel) {
                    if (wheel.modifiers & Qt.ControlModifier) {
                        editorFlick.zoomByWheel(wheel);
                        wheel.accepted = true;
                        return;
                    }

                    scrollLinger.restart();
                    if (wheel.pixelDelta.y !== 0)
                        editorFlick.scrollTo(editorFlick.clampContentY(editorFlick.contentY - wheel.pixelDelta.y));
                    else
                        editorFlick.scrollByWheel(wheel);
                    wheel.accepted = true;
                }
            }

            onMovementStarted: wheelScroll.stop()
            onContentYChanged: editor.hoveredLinkUrl = ""

            // Ctrl+wheel changes the text size, as it does in a browser. A
            // wheel notch is a whole step, but a touchpad trickles in pixels,
            // so bank the fractions and step once a whole one is scrolled.
            property real zoomNotches: 0

            function zoomByWheel(wheel) {
                // Finger scrolling synthesizes an angleDelta too, so pixelDelta
                // is the one to test first, as in onWheel.
                var notches = wheel.pixelDelta.y !== 0
                    ? wheel.pixelDelta.y / 50
                    : wheel.angleDelta.y / 120;
                if (zoomNotches * notches < 0)
                    zoomNotches = 0;

                zoomNotches += notches;
                while (zoomNotches >= 1) {
                    backend.increaseTextSize();
                    zoomNotches -= 1;
                }
                while (zoomNotches <= -1) {
                    backend.decreaseTextSize();
                    zoomNotches += 1;
                }
            }

            function scrollByWheel(wheel) {
                // High-resolution wheels report fractional notches; feed
                // those through the same animated path, like Chromium does
                // for every wheel-source event.
                var notches = wheel.angleDelta.y / 120;
                if (notches === 0)
                    return;

                if (wheelScroll.running) {
                    wheelScroll.retarget(clampContentY(wheelScroll.targetY - notches * wheelStep));
                    return;
                }

                var target = clampContentY(contentY - notches * wheelStep);
                if (target !== contentY)
                    wheelScroll.begin(contentY, target, wheelDuration(target - contentY), 0);
            }

            // Chromium's inverse-delta duration: 200ms for a single notch,
            // ramping down to 100ms once 480px are outstanding.
            function wheelDuration(delta) {
                var pixels = Math.abs(delta) / win.textScale;
                return Math.max(6, Math.min(12, 14 - pixels / 60)) / 60;
            }

            function clampContentY(y) {
                return Math.max(0, Math.min(Math.max(0, contentHeight - height), y));
            }

            // Whole device pixels keep natively hinted glyphs from
            // re-rasterizing mid-animation, which reads as shimmer.
            function snapToPixel(y) {
                return Math.round(y * Screen.devicePixelRatio) / Screen.devicePixelRatio;
            }

            // Jump to a position, abandoning any wheel animation still running.
            function scrollTo(y) {
                wheelScroll.stop();
                contentY = snapToPixel(y);
            }

            // Keep the editing caret within the viewport so writing past the
            // bottom edge scrolls the page along with the text.
            function ensureCursorVisible() {
                var margin = win.editorFontPixelSize * 2;
                var cursorTop = editor.y + editor.cursorRectangle.y;
                var cursorBottom = cursorTop + editor.cursorRectangle.height;
                var maxContentY = Math.max(0, contentHeight - height);

                // A selection being made with the mouse scrolls as usual, so
                // dragging past an edge still reaches the text beyond it.
                if (win.typewriter && editor.selectionStart === editor.selectionEnd) {
                    var centered = cursorTop + editor.cursorRectangle.height / 2 - height / 2;
                    scrollTo(Math.max(0, Math.min(maxContentY, centered)));
                    return;
                }

                if (cursorBottom + margin > contentY + height)
                    scrollTo(Math.min(maxContentY, cursorBottom + margin - height));
                else if (cursorTop - margin < contentY)
                    scrollTo(Math.max(0, cursorTop - margin));
            }

            TextEdit {
                id: editor
                objectName: "sourceEditor"
                x: Math.round((editorFlick.width - width) / 2)
                // The resting position counts from the window's top edge, so
                // take back the top inset the Flickable already adds.
                y: Math.max(0, Math.max(42, Math.round(win.height * 0.05)) - win.footerHeight)
                width: win.editorWidth
                height: Math.max(editorFlick.height - y - 96, implicitHeight + 20)
                text: ""
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                persistentSelection: true
                activeFocusOnPress: true
                color: win.textColor
                selectedTextColor: win.selectionTextColor
                selectionColor: win.selectionFill
                font.family: backend.editorFont
                font.pixelSize: win.editorFontPixelSize
                font.weight: Font.Normal
                // Native rendering hints glyphs to the pixel grid, which is
                // crispest at whole scale factors but misplaces and unevenly
                // rasterizes glyphs at fractional ones (and goes stale when
                // the compositor delivers the fractional scale after the
                // first frame). Fall back to Qt's scalable renderer there.
                renderType: Screen.devicePixelRatio % 1 === 0 ? TextEdit.NativeRendering : TextEdit.QtRendering
                cursorDelegate: Rectangle {
                    width: 1
                    color: win.textColor
                }
                onCursorRectangleChanged: editorFlick.ensureCursorVisible()
                onCursorPositionChanged: {
                    backend.setCaretPosition(cursorPosition);
                    if (win.popoverKind !== "") Qt.callLater(win.refreshPopover);
                }
                onFontChanged: backend.documentFontChanged()

                // One edit command, so a single undo takes the change back.
                function replaceText(start, end, replacement) {
                    backend.replaceRange(start, end, replacement);
                }

                function replaceSelectionWith(replacement) {
                    EditorMutations.replaceRange(editor, selectionStart, selectionEnd, replacement);
                }

                function wrapSelection(marker) {
                    forceActiveFocus();
                    EditorMutations.toggleWrap(editor, marker,
                                               backend.emphasisSpanAt(cursorPosition, marker));
                }

                function insertLink() {
                    forceActiveFocus();
                    var start = selectionStart;
                    var end = selectionEnd;
                    var selected = text.slice(start, end);
                    var url = backend.clipboardUrl();
                    var label = selected.length > 0 ? selected : "link text";
                    var markdown = markdownLink(label, url.length > 0 ? url : "https://");
                    var labelLength = escapeMarkdownLinkText(label).length;
                    if (selected.length === 0) {
                        EditorMutations.replaceRange(editor, start, end, markdown,
                                                     1, 1 + labelLength);
                    } else if (url.length === 0) {
                        EditorMutations.replaceRange(editor, start, end, markdown,
                                                     labelLength + 3,
                                                     markdown.length - 1);
                    } else {
                        EditorMutations.replaceRange(editor, start, end, markdown);
                    }
                }

                function smartReturn(softBreak) {
                    if (softBreak) {
                        replaceSelectionWith("\n");
                        return;
                    }
                    var lineStart = text.lastIndexOf("\n", cursorPosition - 1) + 1;
                    var line = text.slice(lineStart, cursorPosition);
                    if (backend.insideFence(cursorPosition)) {
                        replaceSelectionWith("\n");
                        return;
                    }
                    var match = line.match(/^(\s*)([-+*]|\d+[.)]|>+)\s+(.*)$/);
                    if (match) {
                        if (match[3].length === 0) {
                            EditorMutations.replaceRange(editor, lineStart,
                                                         cursorPosition, "\n");
                        } else {
                            var marker = match[2];
                            if (/^\d/.test(marker))
                                marker = (parseInt(marker) + 1) + marker.slice(-1);
                            replaceSelectionWith("\n" + match[1] + marker + " ");
                        }
                        return;
                    }
                    // A new paragraph stands apart from the one above it by a
                    // blank line, which is the second break here. A line that
                    // is already blank has nothing to stand apart from, so
                    // that break would only be a gap nobody asked for.
                    // The break lands on what the selection leaves behind, which
                    // is not the caret's line when it was dragged right to left.
                    var start = selectionStart;
                    var end = selectionEnd;
                    var head = text.slice(text.lastIndexOf("\n", start - 1) + 1, start);
                    var lineEnd = text.indexOf("\n", end);
                    var rest = lineEnd < 0 ? text.slice(end)
                                           : text.slice(end, lineEnd);
                    if (/^\s*$/.test(head) && /^\s*$/.test(rest)) {
                        replaceSelectionWith("\n");
                        return;
                    }
                    replaceSelectionWith("\n\n");
                }

                // Tab nests the list items the caret or selection touches four
                // spaces deeper, and Shift+Tab lifts them back out by the same
                // step. Lines that are neither items, their indented
                // continuations, nor blank, and code fences, leave Tab alone.
                function indentListItems(outdent) {
                    // "* * *" and "- - -" are rules, not items.
                    var listItem = function(line) {
                        return /^[ \t]*(?:[-+*]|\d+[.)])[ \t]/.test(line)
                            && !/^ {0,3}([-*])([ \t]*\1){2,}[ \t]*$/.test(line);
                    };
                    // A tab runs to the next four-column stop.
                    var columns = function(line) {
                        return line.match(/^[ \t]*/)[0].split("").reduce(function(column, c) {
                            return c === "\t" ? column + 4 - column % 4 : column + 1;
                        }, 0);
                    };

                    // A selection that ends at the start of a line leaves it be.
                    // lastIndexOf would read -1 as 0, a newline right there.
                    var start = selectionStart > 0 ? text.lastIndexOf("\n", selectionStart - 1) + 1 : 0;
                    var end = text.indexOf("\n", Math.max(start, selectionEnd - 1));
                    if (end < 0)
                        end = text.length;
                    var lines = text.slice(start, end).split("\n");
                    // The selection starts at an item and holds only lines that
                    // belong to one: other items, blanks, and indented lines.
                    // A fence indented under an item moves along with it whole;
                    // a selection that starts or ends inside code would split it.
                    var filled = lines.filter(function(line) { return /\S/.test(line); });
                    if (!listItem(filled[0] || "")
                        || filled.some(function(line) { return /^\S/.test(line) && !listItem(line); })
                        || backend.insideFence(start)
                        || backend.insideFence(end))
                        return false;

                    // Every line moves by the same step, so the nesting within
                    // the selection is kept. Four spaces nest under any marker
                    // up to "99.", and Shift+Tab lifts no further than the
                    // shallowest line can go.
                    var step = outdent ? -Math.min.apply(null, [4].concat(filled.map(columns))) : 4;
                    if (step === 0)
                        return true;
                    var moved = lines.map(function(line) {
                        var lead = line.match(/^[ \t]*/)[0];
                        return /\S/.test(line)
                            ? " ".repeat(columns(line) + step) + line.slice(lead.length)
                            : line;
                    });
                    var nested = moved.join("\n");
                    var from = Math.max(start, selectionStart + moved[0].length - lines[0].length);
                    // Neither end of the selection leaves its line, even when
                    // the indent it sat in is gone.
                    var lastStart = start + nested.length - moved[moved.length - 1].length;
                    var to = Math.max(from, lastStart, selectionEnd + nested.length - (end - start));
                    var forward = cursorPosition === selectionEnd;
                    replaceText(start, end, nested);
                    select(forward ? from : to, forward ? to : from);
                    return true;
                }

                function escapeMarkdownLinkText(linkText) {
                    return linkText.replace(/\\/g, "\\\\")
                                   .replace(/\[/g, "\\[")
                                   .replace(/\]/g, "\\]");
                }

                function escapeMarkdownLinkDestination(linkUrl) {
                    return linkUrl.replace(/\\/g, "\\\\")
                                  .replace(/\(/g, "\\(")
                                  .replace(/\)/g, "\\)");
                }

                function markdownLink(label, url) {
                    return "[" + escapeMarkdownLinkText(label) + "]("
                        + escapeMarkdownLinkDestination(url) + ")";
                }

                function pasteClipboardUrlAsMarkdownLink() {
                    var start = selectionStart;
                    var end = selectionEnd;
                    if (start === end)
                        return false;

                    var url = backend.clipboardUrl();
                    if (url === "")
                        return false;

                    var selected = text.slice(start, end);
                    var leading = selected.match(/^\s*/)[0];
                    var trailing = selected.match(/\s*$/)[0];
                    var linkText = selected.slice(leading.length,
                                                  selected.length - trailing.length);
                    if (linkText === "")
                        return false;

                    replaceSelectionWith(leading + markdownLink(linkText, url) + trailing);
                    return true;
                }

                function pasteClipboardAsPlainText() {
                    var pastedText = backend.clipboardText();
                    if (pastedText.length > 0)
                        replaceSelectionWith(pastedText);
                }

                function moveCursorVisibly(direction) {
                    if (selectionStart !== selectionEnd) {
                        cursorPosition = direction > 0 ? selectionEnd : selectionStart;
                        return;
                    }

                    var pos = backend.cursorPositionStep(cursorPosition, direction);
                    cursorPosition = Math.max(0, Math.min(length, pos));
                }

                function movePage(direction, extendSelection) {
                    var pageStep = Math.max(win.editorFontPixelSize,
                                            editorFlick.height - win.editorFontPixelSize * 2);
                    var rect = cursorRectangle;
                    var targetY = rect.y + rect.height / 2 + direction * pageStep;
                    var target = positionAt(rect.x, Math.max(0, targetY));
                    if (extendSelection)
                        moveCursorSelection(target, TextEdit.SelectCharacters);
                    else
                        cursorPosition = target;
                }

                function deleteParagraphBreakBehindCursor() {
                    if (selectionStart !== selectionEnd || cursorPosition < 2)
                        return false;

                    // getText reads just the two characters, where text would
                    // copy the whole document on every Backspace.
                    if (getText(cursorPosition - 2, cursorPosition) !== "\n\n")
                        return false;

                    var start = cursorPosition - 2;
                    var lineEnd = text.indexOf("\n", cursorPosition);
                    var line = lineEnd < 0 ? text.slice(cursorPosition)
                                           : text.slice(cursorPosition, lineEnd);
                    // Something on the caret's line and the pair above it is a
                    // paragraph break and nothing else, either the one Return
                    // wrote to end a paragraph or the one the writer is now
                    // closing to join what it separates. Both breaks go.
                    if (/^\s*$/.test(line)) {
                        // On a blank line Return writes a single break, so up
                        // here the pair may be that break and one that was
                        // already in the document. Above a blank line Return
                        // writes a single break too, and so wrote neither of
                        // these.
                        var above = text.slice(text.lastIndexOf("\n", start - 1) + 1, start);
                        if (/^\s*$/.test(above))
                            return false;
                        // Past that the two Returns leave the same text and the
                        // same caret, and no reading of either says which was
                        // pressed. What decides instead is that the gap is left
                        // standing: both breaks go only while a blank line of
                        // it survives them. The end of the document below the
                        // caret leaves it none...
                        if (lineEnd < 0)
                            return false;
                        // ...and so does the next paragraph, which the pair
                        // would otherwise be pulled up against.
                        var belowEnd = text.indexOf("\n", lineEnd + 1);
                        var below = belowEnd < 0 ? text.slice(lineEnd + 1)
                                                 : text.slice(lineEnd + 1, belowEnd);
                        if (!/^\s*$/.test(below))
                            return false;
                    }

                    remove(start, cursorPosition);
                    cursorPosition = start;
                    return true;
                }

                Keys.priority: Keys.BeforeItem
                // While the popover is open its keys reach it, ahead of the
                // window's Esc that leaves focus mode.
                Keys.onShortcutOverride: function(event) {
                    if (popover.opened && [Qt.Key_Escape, Qt.Key_Up, Qt.Key_Down, Qt.Key_Return,
                                           Qt.Key_Enter, Qt.Key_Tab].indexOf(event.key) >= 0)
                        event.accepted = true;
                }
                Keys.onPressed: function(event) {
                    if (popover.opened && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                            popover.move(event.key === Qt.Key_Up ? -1 : 1);
                            event.accepted = true;
                            return;
                        }
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Tab) {
                            win.acceptPopover(popover.currentIndex);
                            event.accepted = true;
                            return;
                        }
                        if (event.key === Qt.Key_Escape) {
                            // The [[ or / stays as typed.
                            win.closePopover();
                            event.accepted = true;
                            return;
                        }
                    }
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            && (event.modifiers & Qt.ControlModifier)
                            && !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier | Qt.ShiftModifier))) {
                        if (win.activateAtCaret())
                            event.accepted = true;
                        return;
                    }
                    if ((event.text === "[" || event.text === "/") && selectionStart === selectionEnd) {
                        const kind = event.text === "[" ? "wiki" : "slash";
                        const at = cursorPosition;
                        Qt.callLater(function() { win.maybeOpenPopover(kind, at); });
                    }
                    var pasteKey = (event.key === Qt.Key_V)
                        && (event.modifiers & Qt.ControlModifier)
                        && !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier | Qt.ShiftModifier));
                    var shiftInsert = (event.key === Qt.Key_Insert)
                        && (event.modifiers & Qt.ShiftModifier)
                        && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
                    if (pasteKey || shiftInsert) {
                        if (!pasteClipboardUrlAsMarkdownLink())
                            pasteClipboardAsPlainText();
                        event.accepted = true;
                        return;
                    }

                    var pageKey = event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp;
                    var documentEdgeKey = (event.key === Qt.Key_Home || event.key === Qt.Key_End)
                        && (event.modifiers & Qt.ControlModifier);
                    if (pageKey || documentEdgeKey)
                        scrollLinger.restart();

                    var returnKey = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                    var commandModifier = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
                    if (returnKey && !commandModifier) {
                        smartReturn(event.modifiers & Qt.ShiftModifier);
                        event.accepted = true;
                    } else if (!commandModifier && event.key === Qt.Key_Backspace
                               && deleteParagraphBreakBehindCursor()) {
                        event.accepted = true;
                    } else if (!commandModifier && !(event.modifiers & Qt.ShiftModifier)
                               && event.key === Qt.Key_Right) {
                        moveCursorVisibly(1);
                        event.accepted = true;
                    } else if (!commandModifier && !(event.modifiers & Qt.ShiftModifier)
                               && event.key === Qt.Key_Left) {
                        moveCursorVisibly(-1);
                        event.accepted = true;
                    } else if (!commandModifier
                               && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                               && indentListItems(event.key === Qt.Key_Backtab
                                                  || (event.modifiers & Qt.ShiftModifier))) {
                        event.accepted = true;
                    } else if (!commandModifier
                               && (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)) {
                        movePage(event.key === Qt.Key_PageDown ? 1 : -1,
                                 event.modifiers & Qt.ShiftModifier);
                        event.accepted = true;
                    }
                }

                onTextChanged: {
                    hoveredLinkUrl = "";
                    if (win.popoverKind !== "") Qt.callLater(win.refreshPopover);
                    if (win.searchUpdating)
                        return;
                    var contentChanged = backend.editorTextChanged();
                    if (win.searchOpen && contentChanged)
                        win.updateSearch(false);
                }

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: qsTr("# Start writing")
                    visible: editor.length === 0 && !editor.activeFocus
                    color: win.mutedColor
                    font.family: editor.font.family
                    font.pixelSize: editor.font.pixelSize
                    font.weight: editor.font.weight
                }

                property string hoveredLinkUrl: ""
                property real linkHoverX: 0
                property real linkHoverY: 0

                // positionAt() snaps to the nearest caret, even past the end of a
                // line, so only count a character the pointer is inside: the one
                // on either side of that caret, whichever way the text runs.
                function linkUrlUnder(x, y) {
                    var caret = positionAt(x, y);
                    for (var position = Math.max(0, caret - 1);
                         position <= caret && position < length; ++position) {
                        var box = positionToRectangle(position);
                        var next = positionToRectangle(position + 1);
                        // A hidden marker has no width; only a line's last
                        // character needs an estimate.
                        var edge = next.y === box.y
                            ? next.x : box.x + writerFontMetrics.averageCharacterWidth;
                        if (y >= box.y && y < box.y + box.height
                                && x >= Math.min(box.x, edge) && x < Math.max(box.x, edge))
                            return backend.linkUrlAt(position);
                    }
                    return "";
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    hoverEnabled: true
                    cursorShape: Qt.IBeamCursor
                    onPositionChanged: (mouse) => {
                        editor.linkHoverX = mouse.x;
                        editor.linkHoverY = mouse.y;
                        editor.hoveredLinkUrl = editor.linkUrlUnder(mouse.x, mouse.y);
                    }
                    onExited: editor.hoveredLinkUrl = ""
                }

                // Ctrl+click follows a [[link]] or a web link.
                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    acceptedModifiers: Qt.ControlModifier
                    onTapped: function(eventPoint) {
                        const position = editor.positionAt(eventPoint.position.x, eventPoint.position.y);
                        const target = backend.wikiLinkAt(position);
                        if (target !== "") {
                            win.openWikiLink(target);
                            return;
                        }
                        const url = backend.linkUrlAt(position);
                        if (/^(https?|mailto):/i.test(url))
                            Qt.openUrlExternally(url);
                    }
                }

                // A click on a task's box ticks it.
                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    acceptedModifiers: Qt.NoModifier
                    onTapped: function(eventPoint) {
                        const position = editor.positionAt(eventPoint.position.x, eventPoint.position.y);
                        backend.toggleTask(position, true);
                    }
                }

                EditorPopover {
                    id: popover
                    objectName: "editorPopover"
                    ui: win.ui
                    onPicked: function(index) { win.acceptPopover(index); }
                    onClosed: if (win.popoverKind !== "" && rows.length > 0) win.closePopover()
                }

                ToolTip {
                    visible: editor.hoveredLinkUrl.length > 0
                    x: editor.linkHoverX + 12
                    y: editor.linkHoverY + 20
                    contentItem: Label {
                        objectName: "linkTooltipText"
                        // A destination is document text; AutoText would render
                        // one that looks like HTML instead of showing it.
                        textFormat: Text.PlainText
                        text: editor.hoveredLinkUrl
                        font.family: backend.editorFont
                        font.pixelSize: win.scaledSize(12)
                        elide: Text.ElideMiddle
                    }
                    width: Math.min(implicitWidth, win.width - 32)
                }

                Component.onCompleted: {
                    backend.attachDocument(textDocument);
                    if (win.visible) forceActiveFocus();
                    workspace.documentReady(win.tabIndex);
                }
            }
        }

        // The status bar: a 26 px strip under a hairline. Save, open and the
        // font on the left with what just happened; the counts on the right.
        Rectangle {
            id: statusBar
            objectName: "statusBar"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: win.ui.statusHeight
            visible: !win.chromeHidden
            color: win.pageColor
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ui.hairline }

            Row {
                id: footerStatus
                anchors.left: parent.left
                anchors.leftMargin: win.scaledSize(12)
                anchors.verticalCenter: parent.verticalCenter
                spacing: win.scaledSize(12)

                FooterIconButton {
                    objectName: "saveButton"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "save"
                    iconColor: win.mutedColor
                    tooltip: qsTr("Save · Ctrl+S")
                    onClicked: backend.save()
                }

                FooterIconButton {
                    objectName: "openButton"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "open"
                    iconColor: win.mutedColor
                    tooltip: qsTr("Open · Ctrl+O")
                    onClicked: backend.openDialog()
                }

                FooterIconButton {
                    id: fontButton
                    objectName: "fontButton"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "font"
                    iconColor: win.mutedColor
                    tooltip: qsTr("Font")
                    onClicked: fontPicker.opened ? fontPicker.close() : fontPicker.open()
                }

                // Where the note lives in the notes folder, folder › note.
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property string relative: {
                        const url = backend.fileUrl.toString();
                        const folder = win.workspace && win.workspace.folder.toString() !== "" ? win.workspace.folder.toString() + "/" : "";
                        if (url === "") return "";
                        const inside = folder !== "" && url.indexOf(folder) === 0;
                        return decodeURIComponent(inside ? url.slice(folder.length) : url.slice(url.lastIndexOf("/") + 1));
                    }
                    visible: relative !== ""
                    text: relative.replace(/\.(md|markdown)$/i, "").split("/").join("  ›  ")
                    color: win.ui.text
                    opacity: 0.8
                    font.family: win.ui.uiFont
                    font.pixelSize: win.ui.caption
                    elide: Text.ElideLeft
                    width: Math.min(implicitWidth, statusBar.width * 0.35)
                    textFormat: Text.PlainText
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (backend.fileUrl.toString() !== "" ? "·  " : "") + backend.status
                    color: win.ui.muted
                    font.family: win.ui.uiFont
                    font.pixelSize: win.ui.caption
                    visible: backend.status !== ""
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, Math.max(0, statusBar.width - footerCounts.width - win.scaledSize(140)))
                    textFormat: Text.PlainText
                }
            }

            Label {
                id: footerCounts
                objectName: "wordCountLabel"
                anchors.right: parent.right
                anchors.rightMargin: win.scaledSize(12)
                anchors.verticalCenter: parent.verticalCenter
                readonly property int minutes: backend.readingMinutes !== undefined
                    ? backend.readingMinutes : Math.ceil(backend.wordCount / 200)
                text: (win.typewriter ? qsTr("Typewriter") + "  ·  " : "")
                    + qsTr("%Ln words", "", backend.wordCount)
                    + (backend.wordCount > 0 ? "  ·  " + qsTr("%Ln min read", "", Math.max(1, minutes)) : "")
                color: win.ui.muted
                font.family: win.ui.uiFont
                font.pixelSize: win.ui.caption
            }
        }

        // In focus mode the count stays, faint, where the status bar was.
        Label {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: win.scaledSize(12)
            anchors.bottomMargin: win.scaledSize(8)
            visible: win.chromeHidden
            text: qsTr("%Ln words", "", backend.wordCount)
            color: win.ui.disabled
            font.family: win.ui.uiFont
            font.pixelSize: win.ui.caption
        }

        FontPicker {
            id: fontPicker
        surfaceColor: win.ui.floating
        outlineColor: win.ui.outline
        cornerRadius: win.ui.radiusCard
            objectName: "fontPicker"
            // Parented to its button, so a press on the button is not a press
            // outside that closes it only for the click to open it again.
            parent: fontButton
            x: -8
            y: -height - 10
            width: win.scaledSize(320)
            maximumHeight: Math.min(win.scaledSize(440), win.height - 80)
            fonts: backend.availableFonts
            currentFont: backend.editorFont
            defaultFont: "IBM Plex Mono"
            darkMode: win.darkMode
            textScale: win.textScale
            textColor: win.textColor
            mutedColor: win.mutedColor
            highlightColor: backend.themeAccent
            onFontChosen: function(family) { backend.editorFont = family; }
            onClosed: editor.forceActiveFocus()
        }


        // The find bar floats over the top of the text, centered on the
        // column, on the same surface as the palette.
        Pane {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: win.scaledSize(6)
            width: Math.min(win.width - win.scaledSize(24), Math.max(win.scaledSize(520), win.editorWidth))
            height: win.scaledSize(win.replaceOpen ? 76 : 40)
            visible: win.searchOpen
            z: 10
            leftPadding: win.scaledSize(14)
            rightPadding: win.scaledSize(6)
            topPadding: 0
            bottomPadding: 0
            Material.elevation: 0
            // Reaches here from either field or the buttons beside them.
            Keys.onEscapePressed: function(event) {
                win.closeSearch();
                event.accepted = true;
            }

            background: Rectangle {
                radius: win.ui.radiusCard
                color: win.ui.floating
                border.color: win.ui.outline
            }

            RowLayout {
                anchors.fill: parent
                spacing: 8

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    TextInput {
                        id: searchField
                        objectName: "searchField"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: win.replaceOpen ? parent.height / 2 : parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        activeFocusOnTab: true
                        color: win.textColor
                        selectionColor: win.selectionFill
                        selectedTextColor: win.selectionTextColor
                        font.pixelSize: win.ui.title
                        clip: true
                        onTextChanged: searchDelay.restart()
                        Keys.onReturnPressed: function(event) {
                            win.moveSearch((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                            event.accepted = true;
                        }
                    }

                    TextInput {
                        id: replaceField
                        objectName: "replaceField"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: parent.height / 2
                        visible: win.replaceOpen
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        activeFocusOnTab: true
                        clip: true
                        color: win.textColor
                        selectionColor: win.selectionFill
                        selectedTextColor: win.selectionTextColor
                        font.pixelSize: win.ui.title
                        Keys.onReturnPressed: replaceCurrentButton.clicked()
                    }

                    Label {
                        anchors.verticalCenter: replaceField.verticalCenter
                        text: qsTr("Replace with")
                        visible: win.replaceOpen && replaceField.text.length === 0
                        color: win.mutedColor
                        font.pixelSize: win.ui.title
                    }

                    Label {
                        anchors.verticalCenter: searchField.verticalCenter
                        text: qsTr("Find")
                        visible: searchField.text.length === 0
                        color: win.mutedColor
                        font.pixelSize: win.ui.title
                    }
                }

                Label {
                    Layout.preferredWidth: win.scaledSize(58)
                    Layout.fillHeight: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: win.searchMatches.length === 0
                        ? "0/0"
                        : (win.searchMatchIndex + 1) + "/" + win.searchMatches.length
                    color: win.ui.muted
                    font.family: win.ui.uiFont
                    font.pixelSize: win.ui.small
                }

                Button {
                    id: replaceCurrentButton
                    objectName: "replaceButton"
                    visible: win.replaceOpen
                    text: qsTr("Replace")
                    flat: true
                    font.pixelSize: win.ui.small
                    onClicked: {
                        win.flushSearch();
                        if (win.searchMatchIndex < 0) return;
                        var start = win.searchMatches[win.searchMatchIndex];
                        var replacement = replaceField.text;
                        EditorMutations.replaceRange(editor, start,
                                                     start + searchField.text.length,
                                                     replacement);
                        // Carry on past what was just written, so a replacement
                        // the query also matches is not found again.
                        win.searchMatches = backend.searchMatches(searchField.text);
                        win.searchMatchIndex = win.matchAtOrAfter(start + replacement.length);
                        win.showSearchMatch(true);
                    }
                }

                Button {
                    objectName: "replaceAllButton"
                    visible: win.replaceOpen
                    text: qsTr("All")
                    flat: true
                    font.pixelSize: win.ui.small
                    onClicked: {
                        win.flushSearch();
                        var query = searchField.text;
                        var matches = win.searchMatches;
                        if (query.length === 0 || matches.length === 0) return;
                        // One replacement over the span of every match, so a
                        // single undo takes them all back.
                        var first = matches[0];
                        var replaced = "";
                        var position = first;
                        for (var i = 0; i < matches.length; ++i) {
                            replaced += editor.text.slice(position, matches[i]) + replaceField.text;
                            position = matches[i] + query.length;
                        }
                        EditorMutations.replaceRange(editor, first, position, replaced);
                        win.updateSearch(false);
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: win.scaledSize(20)
                    color: win.ui.outline
                }

                SearchIconButton {
                    iconName: "up"
                    iconColor: win.textColor
                    onClicked: win.moveSearch(-1)
                }

                SearchIconButton {
                    iconName: "down"
                    iconColor: win.textColor
                    onClicked: win.moveSearch(1)
                }

                SearchIconButton {
                    iconName: "close"
                    iconColor: win.textColor
                    onClicked: win.closeSearch()
                }
            }
        }
    }

}
