import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A centered popover with a bare query field over a list of 28 px rows, used
// twice: as the quick switcher (notes, by fuzzy title and path) and as the
// command sheet. ↑ and ↓ move, ↩ runs, Esc closes, and a 28 px footer under
// a hairline lists just those keys.
Popup {
    id: sheet
    required property var ui
    required property var workspace
    required property var library
    property string mode: "notes"        // "notes" or "commands"
    property var commands: []            // [{ id, title, shortcut, enabled }]
    property int containerWidth: 1280
    property int containerHeight: 820
    signal openUrl(url url)
    signal commandTriggered(string id)
    signal createNote(string title)

    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    width: Math.min(ui.s(560), containerWidth - ui.s(48))
    height: Math.min(naturalHeight, containerHeight - y - ui.s(24))
    readonly property real naturalHeight: field.height + 1 + Math.min(list.contentHeight + ui.s(12), ui.rowHeight * 11) + 1 + ui.rowHeight
    x: Math.round((containerWidth - width) / 2)
    y: Math.round(containerHeight * 0.14)

    Overlay.modal: Rectangle { color: sheet.ui.scrim }
    enter: Transition {}
    exit: Transition {}

    function show(newMode) {
        mode = newMode;
        field.text = "";
        refresh();
        open();
    }

    // Letters in order, earlier and adjacent matches scoring higher, as a
    // quick switcher is expected to rank. -1 when the letters aren't there.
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

    property var rows: []
    // The icon each command shows in the list; one not named here shows the
    // command line glyph.
    readonly property var commandIcons: ({
        "new-note": "file-plus", "daily": "calendar", "new-tab": "plus", "open": "folder-open",
        "save": "save", "save-as": "save", "close-tab": "close", "search-notes": "search",
        "find": "search", "replace": "replace", "pin": "pin", "rename": "edit", "trash": "trash",
        "new-folder": "folder-plus", "choose-folder": "folder", "sidebar": "sidebar",
        "inspector": "panel-right", "focus": "focus", "typewriter": "typewriter",
        "fullscreen": "fullscreen", "export-html": "export", "export-pdf": "export", "print": "print",
        "copy-html": "copy", "font": "font", "bigger": "zoom-in", "smaller": "zoom-out",
        "reset-size": "text-size", "new-window": "window", "shortcuts": "keyboard", "quit": "quit"
    })
    function commandIcon(id) { return commandIcons[id] !== undefined ? commandIcons[id] : "command"; }
    function refresh() {
        const q = field.text.trim();
        let out = [];
        if (mode === "commands") {
            out = commands.map(function(c) { return { kind: "command", id: c.id, title: c.title, detail: c.shortcut || "", enabled: c.enabled !== false, score: fuzzyScore(c.title, q) }; })
                          .filter(function(r) { return r.score >= 0; });
            if (q !== "") out.sort(function(a, b) { return b.score - a.score; });
        } else if (library) {
            library.quickQuery = q;
            const results = library.quickResults;
            for (let i = 0; i < results.count && i < 50; ++i) {
                const r = results.get(i);
                out.push({ kind: "note", url: r.url, title: r.title, detail: r.folder, enabled: true });
            }
        } else {
            const files = workspace.files;
            for (let i = 0; i < files.length; ++i) {
                const f = files[i];
                if (f.directory) continue;
                const score = fuzzyScore(f.name, q);
                if (score >= 0) out.push({ kind: "note", url: f.url, title: f.name.replace(/\.(md|markdown)$/i, ""), detail: "", enabled: true, score: score });
            }
            if (q !== "") out.sort(function(a, b) { return b.score - a.score; });
        }
        if (mode === "notes" && q !== "" && workspace.folder.toString() !== ""
                && !out.some(function(r) { return r.title.toLowerCase() === q.toLowerCase(); }))
            out.push({ kind: "create", title: qsTr("Create “%1”").arg(q), detail: qsTr("New note"), enabled: true, name: q });
        rows = out;
        list.currentIndex = out.length > 0 ? 0 : -1;
    }
    Connections {
        target: sheet.library
        ignoreUnknownSignals: true
        enabled: sheet.opened && sheet.mode === "notes"
        function onQuickQueryChanged() { Qt.callLater(sheet.refreshFromLibrary); }
    }
    Connections {
        target: sheet.library ? sheet.library.quickResults : null
        ignoreUnknownSignals: true
        enabled: sheet.opened && sheet.mode === "notes"
        function onCountChanged() { Qt.callLater(sheet.refreshFromLibrary); }
        // The order can change while the count stays the same.
        function onModelReset() { Qt.callLater(sheet.refreshFromLibrary); }
    }
    // Results can land after the query changed; rebuild the rows without
    // touching the query, so the library isn't asked again in a loop.
    function refreshFromLibrary() {
        if (!library || mode !== "notes") return;
        const results = library.quickResults;
        let out = [];
        for (let i = 0; i < results.count && i < 50; ++i) {
            const r = results.get(i);
            out.push({ kind: "note", url: r.url, title: r.title, detail: r.folder, enabled: true });
        }
        const q = field.text.trim();
        if (q !== "" && workspace.folder.toString() !== ""
                && !out.some(function(r) { return r.title.toLowerCase() === q.toLowerCase(); }))
            out.push({ kind: "create", title: qsTr("Create “%1”").arg(q), detail: qsTr("New note"), enabled: true, name: q });
        const keep = list.currentIndex;
        rows = out;
        list.currentIndex = out.length === 0 ? -1 : Math.min(Math.max(0, keep), out.length - 1);
    }

    function activate(index) {
        const row = rows[index];
        if (!row || !row.enabled) return;
        close();
        if (row.kind === "note") openUrl(row.url);
        else if (row.kind === "create") createNote(row.name);
        else commandTriggered(row.id);
    }

    background: Rectangle {
        color: sheet.ui.floating
        radius: sheet.ui.radiusCard
        border.color: sheet.ui.outline
        border.width: 1
    }

    contentItem: ColumnLayout {
        spacing: 0
        // A popup doesn't inherit the window's mirroring; its content does.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        TextInput {
            id: field
            Layout.fillWidth: true
            Layout.preferredHeight: sheet.ui.s(46)
            leftPadding: sheet.ui.s(16)
            rightPadding: sheet.ui.s(16)
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            color: sheet.ui.text
            selectionColor: sheet.ui.accent
            selectedTextColor: sheet.ui.accentForeground
            font.family: sheet.ui.uiFont
            font.pixelSize: sheet.ui.s(15)
            clip: true
            Accessible.name: placeholder.text
            onTextChanged: sheet.refresh()
            Keys.onUpPressed: list.currentIndex = Math.max(0, list.currentIndex - 1)
            Keys.onDownPressed: list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
            Keys.onReturnPressed: sheet.activate(list.currentIndex)
            Keys.onEnterPressed: sheet.activate(list.currentIndex)
            Label {
                id: placeholder
                x: field.leftPadding
                width: field.width - field.leftPadding - field.rightPadding
                horizontalAlignment: Text.AlignLeft
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text.length === 0
                text: sheet.mode === "commands" ? qsTr("Type a command") : qsTr("Go to note")
                color: sheet.ui.muted
                font: field.font
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: sheet.ui.hairline }

        ListView {
            id: list
            objectName: "paletteList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: sheet.ui.s(6)
            Layout.bottomMargin: sheet.ui.s(6)
            clip: true
            model: sheet.rows
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool isCurrent: ListView.isCurrentItem
                width: list.width
                height: sheet.ui.rowHeight
                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: sheet.ui.s(6); anchors.rightMargin: sheet.ui.s(6)
                    radius: sheet.ui.radiusSmall
                    color: row.isCurrent ? sheet.ui.accent : rowMouse.containsMouse ? sheet.ui.hover : "transparent"
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: sheet.ui.s(16)
                    anchors.rightMargin: sheet.ui.s(16)
                    spacing: sheet.ui.s(8)
                    OutlineIcon {
                        Layout.preferredWidth: sheet.ui.s(16)
                        Layout.preferredHeight: sheet.ui.s(16)
                        name: row.modelData.kind === "note" ? "file" : row.modelData.kind === "create" ? "file-plus" : sheet.commandIcon(row.modelData.id)
                        color: row.isCurrent ? sheet.ui.accentForeground : sheet.ui.text
                        opacity: row.isCurrent ? 1 : 0.55
                    }
                    Label {
                        horizontalAlignment: Text.AlignLeft
                        Layout.fillWidth: true
                        text: row.modelData.title
                        color: row.isCurrent ? sheet.ui.accentForeground : sheet.ui.text
                        opacity: row.modelData.enabled ? 1 : 0.45
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.body
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Label {
                        horizontalAlignment: Text.AlignLeft
                        visible: text !== ""
                        text: row.modelData.detail
                        color: row.isCurrent ? sheet.ui.accentForeground : sheet.ui.muted
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.caption
                        textFormat: Text.PlainText
                        elide: Text.ElideLeft
                        Layout.maximumWidth: list.width * 0.4
                    }
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: sheet.activate(row.index)
                }
            }
            Label {
                anchors.centerIn: parent
                visible: list.count === 0
                text: sheet.mode === "commands" ? qsTr("No matching commands") : (sheet.workspace.folder.toString() === "" ? qsTr("Choose a notes folder to switch between notes") : qsTr("No matching notes"))
                color: sheet.ui.muted
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.small
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: sheet.ui.hairline }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: sheet.ui.rowHeight
            Layout.leftMargin: sheet.ui.s(16)
            Layout.rightMargin: sheet.ui.s(16)
            spacing: sheet.ui.s(6)
            Repeater {
                model: [
                    { key: "↑↓", label: qsTr("Move") },
                    { key: "↩", label: sheet.mode === "commands" ? qsTr("Run") : qsTr("Open") },
                    { key: "Esc", label: qsTr("Close") }
                ]
                delegate: Row {
                    required property var modelData
                    spacing: sheet.ui.s(5)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: keyLabel.implicitWidth + sheet.ui.s(10)
                        height: sheet.ui.s(16)
                        radius: sheet.ui.radiusSmall
                        color: sheet.ui.hover
                        Label {
                            id: keyLabel
                            anchors.centerIn: parent
                            text: modelData.key
                            color: sheet.ui.text
                            font.family: sheet.ui.uiFont
                            font.pixelSize: sheet.ui.caption
                        }
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: sheet.ui.s(8)
                        text: modelData.label
                        color: sheet.ui.muted
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.caption
                    }
                }
            }
            Item { Layout.fillWidth: true }
        }
    }
}
