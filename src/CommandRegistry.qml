import QtQuick

// Every command the window offers, in one place: its id, its title (in the
// interface language), the icon that says what it does, the group the palette
// files it under, its default keys and what it does. The command palette, the
// shortcuts sheet and the menus read `entries`; wave 2's hotkey editor writes
// `keyOverrides`. A command runs through `run(id)`, which calls its own handler
// or, for the window's existing actions, `host.runCommand(id)`.
//
// Keys: a command whose `bind` is true gets its Shortcut from here. The others
// are still bound where they always were (Main.qml or DocumentPane.qml) and
// are listed here so the palette and the sheet show them; they move here one
// by one as those files hand them over (docs/WAVE1.md, Requests), since two
// Shortcuts on one key cancel each other out.
Item {
    id: registry
    visible: false
    width: 0
    height: 0

    // The window: its state (library, workspace, panes, toggles) and its
    // runCommand(id). Null in a registry used only for reading the list.
    property var host: null
    // id → [sequences] that replace a command's default keys.
    property var keyOverrides: ({})
    // Command ids, most recently run first, remembered between sessions.
    // Stored as one line per id: settings keep a string, not a JS array.
    property var recent: {
        const stored = typeof backend !== "undefined" && backend.uiState ? backend.uiState("recentCommands", "") : "";
        return typeof stored === "string" && stored !== "" ? stored.split("\n") : [];
    }
    readonly property int recentLimit: 5

    signal ran(string id)

    // Groups in the order the palette lists them (§5.7).
    readonly property var groupOrder: ["note", "view", "navigation", "insert", "vault"]
    readonly property var groupTitles: ({
        recent: qsTr("Recent"), note: qsTr("Note"), view: qsTr("View"),
        navigation: qsTr("Navigation"), insert: qsTr("Insert"), vault: qsTr("Vault")
    })

    readonly property bool hasHost: host !== null && host !== undefined
    readonly property var library: hasHost ? host.library : null
    readonly property bool hasFolder: hasHost && host.workspace && host.workspace.folder.toString() !== ""
    readonly property bool hasNote: library !== null && library !== undefined && library.currentPath !== ""
    readonly property bool hasPane: hasHost && host.activePane !== null && host.activePane !== undefined

    // The commands, grouped. `keys` are portable sequences ("Ctrl+Shift+P");
    // the first is the one shown. `palette: false` keeps a command out of the
    // palette (it only means something with the editor focused) while the
    // shortcuts sheet still lists it.
    readonly property var definitions: [
        // NAVIGATION
        { id: "switch", group: "navigation", icon: "search", title: qsTr("Go to note"), keys: ["Ctrl+O"], bind: false,
          run: function() { registry.openPalette("notes"); } },
        { id: "palette", group: "navigation", icon: "command", title: qsTr("Command palette"), keys: ["Ctrl+P", "Ctrl+Shift+P"], bind: false,
          run: function() { registry.openPalette("commands"); } },
        { id: "heading", group: "navigation", icon: "outline", title: qsTr("Go to heading"), keys: [], bind: true,
          enabled: hasPane, run: function() { registry.openPalette("headings"); } },
        { id: "tag", group: "navigation", icon: "tag", title: qsTr("Go to tag"), keys: [], bind: true,
          enabled: library !== null, run: function() { registry.openPalette("tags"); } },
        { id: "search-notes", group: "navigation", icon: "search", title: qsTr("Search all notes"), keys: ["Ctrl+Shift+E"], bind: false },
        { id: "daily", group: "navigation", icon: "calendar", title: qsTr("Open today's note"), keys: ["Ctrl+Shift+D"], bind: false,
          enabled: library !== null && hasFolder },
        { id: "back", group: "navigation", icon: "tab-previous", title: qsTr("Go back"), keys: ["Alt+Left"], bind: false },
        { id: "forward", group: "navigation", icon: "tab-next", title: qsTr("Go forward"), keys: ["Alt+Right"], bind: false },
        { id: "new-tab", group: "navigation", icon: "plus", title: qsTr("New tab"), keys: ["Ctrl+N"], bind: false },
        { id: "next-tab", group: "navigation", icon: "tab-next", title: qsTr("Next tab"), keys: ["Ctrl+Tab"], bind: false,
          run: function() { registry.cycleTab(1); } },
        { id: "previous-tab", group: "navigation", icon: "tab-previous", title: qsTr("Previous tab"), keys: ["Ctrl+Shift+Tab"], bind: false,
          run: function() { registry.cycleTab(-1); } },
        { id: "close-tab", group: "navigation", icon: "close", title: qsTr("Close tab"), keys: ["Ctrl+W"], bind: false },
        { id: "find", group: "navigation", icon: "search", title: qsTr("Find in note"), keys: ["Ctrl+F"], bind: false },
        { id: "replace", group: "navigation", icon: "replace", title: qsTr("Find and replace"), keys: ["Ctrl+H"], bind: false },

        // NOTE
        { id: "save", group: "note", icon: "save", title: qsTr("Save"), keys: ["Ctrl+S"], bind: false },
        { id: "save-as", group: "note", icon: "save", title: qsTr("Save as…"), keys: ["Ctrl+Shift+S"], bind: false },
        { id: "open", group: "note", icon: "folder-open", title: qsTr("Open file…"), keys: ["Ctrl+Alt+O"], bind: true },
        { id: "rename", group: "note", icon: "edit", title: qsTr("Rename note…"), keys: ["F2"], bind: false, enabled: hasNote },
        { id: "pin", group: "note", icon: "pin", title: hasNote && library.currentPinned ? qsTr("Unpin note") : qsTr("Pin note"),
          keys: [], bind: true, enabled: hasNote },
        { id: "trash", group: "note", icon: "trash", title: qsTr("Move note to trash…"), keys: [], bind: true, enabled: hasNote },
        { id: "export-html", group: "note", icon: "export", title: qsTr("Export as HTML…"), keys: [], bind: true, enabled: library !== null },
        { id: "export-pdf", group: "note", icon: "export", title: qsTr("Export as PDF…"), keys: [], bind: true, enabled: library !== null },
        { id: "print", group: "note", icon: "print", title: qsTr("Print…"), keys: ["Ctrl+Alt+P"], bind: false },
        { id: "copy-html", group: "note", icon: "copy", title: qsTr("Copy as HTML"), keys: ["Ctrl+Shift+C"], bind: false },
        { id: "undo", group: "note", icon: "undo", title: qsTr("Undo"), keys: ["Ctrl+Z"], bind: false, palette: false },
        { id: "redo", group: "note", icon: "redo", title: qsTr("Redo"), keys: ["Ctrl+Shift+Z", "Ctrl+Y"], bind: false, palette: false },

        // VIEW
        { id: "toggle-source", group: "view", icon: "code", title: qsTr("Toggle Markdown source"), keys: ["Ctrl+E"], bind: false },
        { id: "read", group: "view", icon: "file", title: hasHost && host.viewMode === "read" ? qsTr("Leave reading view") : qsTr("Reading view"),
          keys: ["Ctrl+Shift+R"], bind: false },
        { id: "sidebar", group: "view", icon: "sidebar", title: hasHost && host.sidebarVisible ? qsTr("Hide sidebar") : qsTr("Show sidebar"),
          keys: ["Ctrl+\\"], bind: false },
        { id: "inspector", group: "view", icon: "panel-right", title: hasHost && host.inspectorVisible ? qsTr("Hide inspector") : qsTr("Show inspector"),
          keys: ["Ctrl+Shift+I"], bind: false },
        { id: "focus", group: "view", icon: "focus", title: hasHost && host.focusMode ? qsTr("Leave focus mode") : qsTr("Focus mode"),
          keys: ["Ctrl+Shift+F"], bind: false },
        { id: "typewriter", group: "view", icon: "typewriter",
          title: hasHost && host.typewriterMode ? qsTr("Turn off typewriter scrolling") : qsTr("Turn on typewriter scrolling"), keys: [], bind: true },
        { id: "fullscreen", group: "view", icon: "fullscreen", title: qsTr("Full screen"), keys: ["F11", "Meta+F"], bind: false },
        { id: "font", group: "view", icon: "font", title: qsTr("Choose font…"), keys: [], bind: true, enabled: !hasHost || hasPane },
        { id: "bigger", group: "view", icon: "zoom-in", title: qsTr("Increase text size"), keys: ["Ctrl+=", "Ctrl++"], bind: false },
        { id: "smaller", group: "view", icon: "zoom-out", title: qsTr("Decrease text size"), keys: ["Ctrl+-"], bind: false },
        { id: "reset-size", group: "view", icon: "text-size", title: qsTr("Reset text size"), keys: ["Ctrl+0"], bind: false },
        { id: "shortcuts", group: "view", icon: "keyboard", title: qsTr("Keyboard shortcuts"), keys: ["F1", "Ctrl+?", "Ctrl+/"], bind: false },

        // INSERT (the / menu's blocks, and the editor's formatting keys)
        { id: "bold", group: "insert", icon: "bold", title: qsTr("Bold"), keys: ["Ctrl+B"], bind: false, palette: false },
        { id: "italic", group: "insert", icon: "italic", title: qsTr("Italic"), keys: ["Ctrl+I"], bind: false, palette: false },
        { id: "strikethrough", group: "insert", icon: "strikethrough", title: qsTr("Strikethrough"), keys: ["Ctrl+Shift+X"], bind: false, palette: false },
        { id: "insert-link", group: "insert", icon: "link", title: qsTr("Link"), keys: ["Ctrl+K"], bind: false, insert: true },
        { id: "insert-h1", group: "insert", icon: "heading1", title: qsTr("Heading 1"), keys: [], bind: true, insert: true },
        { id: "insert-h2", group: "insert", icon: "heading2", title: qsTr("Heading 2"), keys: [], bind: true, insert: true },
        { id: "insert-h3", group: "insert", icon: "heading3", title: qsTr("Heading 3"), keys: [], bind: true, insert: true },
        { id: "insert-task", group: "insert", icon: "task", title: qsTr("Task list"), keys: [], bind: true, insert: true },
        { id: "insert-bullet", group: "insert", icon: "list", title: qsTr("Bullet list"), keys: [], bind: true, insert: true },
        { id: "insert-numbered", group: "insert", icon: "list-numbered", title: qsTr("Numbered list"), keys: [], bind: true, insert: true },
        { id: "insert-quote", group: "insert", icon: "quote", title: qsTr("Quote"), keys: [], bind: true, insert: true },
        { id: "insert-code", group: "insert", icon: "code", title: qsTr("Code block"), keys: [], bind: true, insert: true },
        { id: "insert-table", group: "insert", icon: "table", title: qsTr("Table"), keys: [], bind: true, insert: true },
        { id: "insert-divider", group: "insert", icon: "divider", title: qsTr("Divider"), keys: [], bind: true, insert: true },
        { id: "insert-image", group: "insert", icon: "image", title: qsTr("Image"), keys: [], bind: true, insert: true },
        { id: "insert-date", group: "insert", icon: "calendar", title: qsTr("Date and time"), keys: [], bind: true, insert: true },

        // VAULT
        { id: "new-note", group: "vault", icon: "file-plus", title: qsTr("New note"), keys: [], bind: true, enabled: !hasHost || hasFolder },
        { id: "new-folder", group: "vault", icon: "folder-plus", title: qsTr("New folder"), keys: [], bind: true, enabled: !hasHost || hasFolder },
        { id: "choose-folder", group: "vault", icon: "folder", title: qsTr("Choose notes folder…"), keys: ["Ctrl+Shift+O"], bind: false },
        { id: "new-window", group: "vault", icon: "window", title: qsTr("New window"), keys: ["Ctrl+Shift+N"], bind: false },
        { id: "quit", group: "vault", icon: "quit", title: qsTr("Quit"), keys: ["Ctrl+Q"], bind: false }
    ]

    // What everything else reads: one plain object per command, with the keys
    // in effect and `shortcut`, the first of them, for a menu's label.
    readonly property var entries: {
        const overrides = keyOverrides;
        return definitions.map(function(d) {
            const keys = overrides[d.id] !== undefined ? overrides[d.id] : d.keys;
            const insertOk = d.insert !== true || !registry.hasHost || (registry.hasPane && registry.host.viewMode !== "read");
            return {
                id: d.id, title: d.title, icon: d.icon, group: d.group,
                groupTitle: registry.groupTitles[d.group],
                keys: keys, shortcut: keys.length > 0 ? keys[0] : "",
                enabled: d.enabled !== false && insertOk,
                palette: d.palette !== false,
                insert: d.insert === true
            };
        });
    }

    function entry(id) {
        for (let i = 0; i < entries.length; ++i)
            if (entries[i].id === id) return entries[i];
        return null;
    }
    function keysFor(id) {
        const e = entry(id);
        return e ? e.keys : [];
    }
    function definition(id) {
        for (let i = 0; i < definitions.length; ++i)
            if (definitions[i].id === id) return definitions[i];
        return null;
    }

    // Runs a command if it is there and enabled. Returns whether it ran.
    function run(id) {
        const d = definition(id);
        const e = entry(id);
        if (!d || !e || !e.enabled) return false;
        if (id !== "palette" && id !== "switch") remember(id);
        if (d.run) d.run();
        else if (hasHost && host.runCommand) host.runCommand(id);
        else return false;
        ran(id);
        return true;
    }
    function remember(id) {
        const list = recent.filter(function(r) { return r !== id; });
        list.unshift(id);
        recent = list.slice(0, 20);
        if (typeof backend !== "undefined" && backend.setUiState) backend.setUiState("recentCommands", recent.join("\n"));
    }

    function openPalette(mode) {
        if (hasHost && host.openPalette) host.openPalette(mode);
        else if (hasHost && host.runCommand) host.runCommand(mode === "notes" ? "switch" : "palette");
    }
    function cycleTab(delta) {
        if (!hasHost) return;
        const count = host.workspace.rowCount();
        if (count > 0) host.workspace.activeIndex = (host.workspace.activeIndex + count + delta) % count;
    }

    // The keys this registry binds itself.
    Repeater {
        model: registry.hasHost ? registry.definitions.filter(function(d) { return d.bind && d.keys.length > 0; }) : []
        delegate: Item {
            id: binding
            required property var modelData
            readonly property var entry: registry.entry(modelData.id)
            Shortcut {
                sequences: binding.entry ? binding.entry.keys : []
                enabled: binding.entry !== null && binding.entry.enabled
                context: Qt.WindowShortcut
                onActivated: registry.run(binding.modelData.id)
            }
        }
    }
}
