import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

// Settings (redesign spec §5.11): one sheet, 720 × 560, a 180 px list of
// pages on the left and the chosen page on the right, one setting per row
// with its control at the end. Every change is written at once and shows at
// once; there is no Apply.
//
// Keys: ↑↓ move between pages while the list has focus, Tab walks the page's
// controls, ←→ change a segmented choice, Space flips a switch, Esc closes.
// On Hotkeys, a click on a key cap (or ↩ on a focused row) records a new key:
// the next key pressed with Ctrl, Alt or Super becomes the command's key,
// Backspace removes it, Esc stops recording. A key another command uses
// asks first, and ↩ takes it over.
Popup {
    id: sheet
    objectName: "settingsSheet"
    required property var ui
    // SettingsStore: the values every page edits.
    required property var store
    property var registry: null
    property var host: null
    property var workspace: null
    property int containerWidth: 1280
    property int containerHeight: 820

    property string page: "editor"
    readonly property var pages: [
        { id: "editor", title: qsTr("Editor") },
        { id: "files", title: qsTr("Files & links") },
        { id: "appearance", title: qsTr("Appearance") },
        { id: "daily", title: qsTr("Daily & templates") },
        { id: "hotkeys", title: qsTr("Hotkeys") },
        { id: "about", title: qsTr("About") }
    ]
    readonly property int pageIndex: Math.max(0, pages.findIndex(function(p) { return p.id === page; }))
    readonly property var current: host ? host.current : (typeof backend !== "undefined" ? backend : null)

    function show(pageId) {
        if (pageId) page = pageId;
        if (!opened) open();
        nav.forceActiveFocus();
    }

    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    width: Math.min(ui.s(720), containerWidth - ui.s(48))
    height: Math.min(ui.s(560), containerHeight - ui.s(48))
    x: Math.round((containerWidth - width) / 2)
    y: Math.round((containerHeight - height) / 2)
    onClosed: stopRecording()

    Overlay.modal: Rectangle { color: sheet.ui.scrim }
    // Sheets are the one thing that moves: in 200 ms, out in 150 (§7.4).
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: sheet.ui.enterDuration; easing.type: Easing.OutQuint } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: sheet.ui.exitDuration; easing.type: Easing.OutQuint } }

    background: Item {
        RectangularShadow {
            anchors.fill: parent
            offset.y: sheet.ui.shadowSheet.y
            blur: sheet.ui.shadowSheet.blur
            spread: sheet.ui.shadowSheet.spread
            radius: sheet.ui.radiusCard
            color: Qt.rgba(0, 0, 0, sheet.ui.shadowSheet.opacity)
        }
        Rectangle {
            anchors.fill: parent
            color: sheet.ui.floating
            radius: sheet.ui.radiusCard
            border.color: sheet.ui.outline
            border.width: 1
        }
    }

    // ---- Hotkey recording -------------------------------------------------
    property string recordingId: ""
    property int recordingIndex: -1
    property string pendingSequence: ""
    property string conflictId: ""
    property string recordingHint: ""
    readonly property string conflictTitle: {
        const e = registry && conflictId !== "" ? registry.entry(conflictId) : null;
        return e ? e.title : "";
    }
    function beginRecording(id, index) {
        recordingId = id;
        recordingIndex = index;
        pendingSequence = "";
        conflictId = "";
        recordingHint = "";
        recorder.forceActiveFocus();
    }
    function stopRecording() {
        const wasRecording = recordingId !== "";
        recordingId = "";
        recordingIndex = -1;
        pendingSequence = "";
        conflictId = "";
        recordingHint = "";
        return wasRecording;
    }
    function normalize(sequence) {
        const parts = sequence.endsWith("++") ? sequence.slice(0, -2).split("+").concat(["+"]) : sequence.split("+");
        const key = parts.pop();
        return parts.map(function(p) { return p.toLowerCase(); }).sort().concat([key.toLowerCase()]).join("+");
    }
    // The other command a sequence already belongs to, or "".
    function ownerOf(sequence, exceptId) {
        if (!registry) return "";
        const n = normalize(sequence);
        const list = registry.entries;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].id === exceptId) continue;
            if (list[i].keys.some(function(k) { return normalize(k) === n; })) return list[i].id;
        }
        return "";
    }
    // Sequences more than one command has, so the list can mark them.
    readonly property var clashes: {
        const seen = {}, out = {};
        if (!registry) return out;
        registry.entries.forEach(function(e) {
            e.keys.forEach(function(k) {
                const n = sheet.normalize(k);
                if (seen[n] !== undefined && seen[n] !== e.id) out[n] = true;
                seen[n] = e.id;
            });
        });
        return out;
    }
    function sequenceFor(event) {
        const k = event.key;
        if ([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_AltGr, Qt.Key_Super_L, Qt.Key_Super_R,
             Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_unknown].indexOf(k) >= 0)
            return "";
        const names = {};
        names[Qt.Key_Left] = "Left"; names[Qt.Key_Right] = "Right"; names[Qt.Key_Up] = "Up"; names[Qt.Key_Down] = "Down";
        names[Qt.Key_Home] = "Home"; names[Qt.Key_End] = "End"; names[Qt.Key_PageUp] = "PgUp"; names[Qt.Key_PageDown] = "PgDown";
        names[Qt.Key_Tab] = "Tab"; names[Qt.Key_Backtab] = "Tab"; names[Qt.Key_Backspace] = "Backspace";
        names[Qt.Key_Delete] = "Del"; names[Qt.Key_Insert] = "Ins"; names[Qt.Key_Space] = "Space";
        names[Qt.Key_Return] = "Return"; names[Qt.Key_Enter] = "Enter"; names[Qt.Key_Escape] = "Esc";
        let name = names[k];
        if (!name) {
            if (k >= Qt.Key_F1 && k <= Qt.Key_F35) name = "F" + (k - Qt.Key_F1 + 1);
            else if (k >= 0x21 && k <= 0x7e) name = String.fromCharCode(k).toUpperCase();
            else return "";
        }
        const parts = [];
        if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl");
        if (event.modifiers & Qt.AltModifier) parts.push("Alt");
        if ((event.modifiers & Qt.ShiftModifier) && k !== Qt.Key_Backtab || k === Qt.Key_Backtab) parts.push("Shift");
        if (event.modifiers & Qt.MetaModifier) parts.push("Meta");
        return parts.concat([name]).join("+");
    }
    // Takes a recorded sequence: straight in when it's free, else asks.
    function record(sequence) {
        const other = ownerOf(sequence, recordingId);
        pendingSequence = sequence;
        conflictId = other;
        if (other === "") commitRecording();
    }
    function commitRecording() {
        if (recordingId === "" || pendingSequence === "") return;
        if (conflictId !== "") {
            const n = normalize(pendingSequence);
            store.setKeys(conflictId, registry.keysFor(conflictId).filter(function(k) { return normalize(k) !== n; }));
        }
        const keys = registry.keysFor(recordingId).slice();
        if (recordingIndex >= 0 && recordingIndex < keys.length) keys[recordingIndex] = pendingSequence;
        else keys.push(pendingSequence);
        store.setKeys(recordingId, keys);
        stopRecording();
        hotkeyFocus();
    }
    function removeRecorded() {
        const keys = registry.keysFor(recordingId).slice();
        if (recordingIndex >= 0 && recordingIndex < keys.length) {
            keys.splice(recordingIndex, 1);
            store.setKeys(recordingId, keys);
        }
        stopRecording();
        hotkeyFocus();
    }
    function hotkeyFocus() { if (pageLoader.item && pageLoader.item.list) pageLoader.item.list.forceActiveFocus(); }

    // Holds the keyboard while a key is recorded: it takes every key before
    // the window's shortcuts and the sheet's own Esc can.
    Item {
        id: recorder
        objectName: "hotkeyRecorder"
        parent: sheet.contentItem
        width: 0
        height: 0
        Keys.onShortcutOverride: function(event) { event.accepted = sheet.recordingId !== ""; }
        Keys.onPressed: function(event) {
            if (sheet.recordingId === "") return;
            event.accepted = true;
            const bare = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0;
            if (event.key === Qt.Key_Escape && bare) { sheet.stopRecording(); sheet.hotkeyFocus(); return; }
            if (sheet.conflictId !== "" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && bare) {
                sheet.commitRecording();
                return;
            }
            if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) && bare) { sheet.removeRecorded(); return; }
            const sequence = sheet.sequenceFor(event);
            if (sequence === "") return;
            if (bare && !(event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35)) {
                sheet.recordingHint = qsTr("Add Ctrl, Alt or Super: plain keys type text.");
                return;
            }
            sheet.recordingHint = "";
            sheet.record(sequence);
        }
    }

    // ---- Layout -------------------------------------------------------------
    contentItem: RowLayout {
        spacing: 0
        // A popup doesn't inherit the window's mirroring; its content does.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        // The page list: "you are here" is a 0.14 fill with the accent edge
        // mark; with the keys here it takes the Omarchy selection.
        ColumnLayout {
            Layout.preferredWidth: sheet.ui.s(180)
            Layout.maximumWidth: sheet.ui.s(180)
            Layout.fillWidth: false
            Layout.fillHeight: true
            spacing: 0
            Text {
                Layout.preferredHeight: sheet.ui.barHeight
                Layout.leftMargin: sheet.ui.gap16
                verticalAlignment: Text.AlignVCenter
                text: qsTr("Settings")
                color: sheet.ui.text
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.title
                font.weight: Font.DemiBold
            }
            ListView {
                id: nav
                objectName: "settingsPages"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: sheet.ui.gap8
                Layout.rightMargin: sheet.ui.gap8
                spacing: sheet.ui.gap2
                model: sheet.pages
                currentIndex: sheet.pageIndex
                activeFocusOnTab: true
                interactive: false
                keyNavigationEnabled: false
                Keys.onUpPressed: sheet.page = sheet.pages[Math.max(0, sheet.pageIndex - 1)].id
                Keys.onDownPressed: sheet.page = sheet.pages[Math.min(sheet.pages.length - 1, sheet.pageIndex + 1)].id
                delegate: Rectangle {
                    id: navRow
                    required property var modelData
                    required property int index
                    readonly property bool here: index === sheet.pageIndex
                    readonly property bool keys: here && nav.activeFocus
                    objectName: "settingsPage:" + modelData.id
                    width: nav.width
                    height: sheet.ui.rowHeight
                    radius: sheet.ui.radiusSmall
                    color: keys ? sheet.ui.selection : here ? sheet.ui.selected : navHover.containsMouse ? sheet.ui.hover : "transparent"
                    border.width: keys ? 1 : 0
                    border.color: sheet.ui.selectionOutline
                    Rectangle {
                        visible: navRow.here
                        width: 2
                        height: parent.height
                        radius: 1
                        color: sheet.ui.accent
                    }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: sheet.ui.gap8 + 2
                        anchors.rightMargin: sheet.ui.gap8
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                        text: navRow.modelData.title
                        color: navRow.here ? sheet.ui.text : sheet.ui.muted
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.body
                    }
                    MouseArea {
                        id: navHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { sheet.page = navRow.modelData.id; nav.forceActiveFocus(Qt.MouseFocusReason); }
                    }
                }
            }
        }
        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: sheet.ui.hairline }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: sheet.ui.barHeight
                Layout.leftMargin: sheet.ui.gap24
                Layout.rightMargin: sheet.ui.gap8
                Text {
                    Layout.fillWidth: true
                    text: sheet.pages[sheet.pageIndex].title
                    color: sheet.ui.text
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.title
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignLeft
                }
                IconButton {
                    objectName: "closeSettings"
                    iconName: "close"
                    tooltip: qsTr("Close (Esc)")
                    onClicked: sheet.close()
                }
            }
            Loader {
                id: pageLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: ({ editor: editorPage, files: filesPage, appearance: appearancePage,
                                    daily: dailyPage, hotkeys: hotkeysPage, about: aboutPage })[sheet.page] || editorPage
            }
        }
    }

    FontPicker {
        id: fontPicker
        objectName: "fontPicker"
        parent: sheet.contentItem
        x: Math.round((sheet.width - width) / 2)
        y: Math.round((sheet.height - height) / 2)
        width: Math.min(sheet.width - sheet.ui.s(32), sheet.ui.s(320))
        maximumHeight: sheet.height - sheet.ui.s(48)
        fonts: typeof backend !== "undefined" ? backend.availableFonts : []
        currentFont: sheet.store.editorFont
        defaultFont: sheet.store.monoFont
        darkMode: sheet.ui.dark
        surfaceColor: sheet.ui.floating
        outlineColor: sheet.ui.outline
        cornerRadius: sheet.ui.radiusCard
        textScale: sheet.ui.textScale
        textColor: sheet.ui.text
        mutedColor: sheet.ui.muted
        highlightColor: sheet.ui.accent
        onFontChosen: function(family) { if (typeof backend !== "undefined") backend.editorFont = family; }
    }
    function chooseFont() { fontPicker.open(); }

    component IconButton: OutlineIconButton {
        iconColor: sheet.ui.text
        radius: sheet.ui.radiusSmall
        fillScale: sheet.ui.dark ? 1 : 0.7
        implicitWidth: sheet.ui.iconButton
        implicitHeight: sheet.ui.iconButton
        iconSize: sheet.ui.iconSize
    }

    // A scrolling page of setting rows, 24 px from the sheet's edges.
    component PageColumn: Flickable {
        id: flick
        default property alias rows: column.data
        contentWidth: width
        contentHeight: column.implicitHeight + column.anchors.topMargin * 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: flick.width > 0 ? Math.round(flick.width * 0.045) : 0
            anchors.rightMargin: anchors.leftMargin
            anchors.topMargin: 0
            spacing: 0
        }
    }

    // ---- Editor -------------------------------------------------------------
    Component {
        id: editorPage
        PageColumn {
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Font")
                description: qsTr("Mono, Sans and Serif set their own text size and line spacing.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "fontPreset"
                    value: sheet.store.fontPreset
                    options: [{ value: "mono", label: qsTr("Mono") }, { value: "sans", label: qsTr("Sans") },
                              { value: "serif", label: qsTr("Serif") }, { value: "custom", label: qsTr("Other…") }]
                    onPicked: function(v) { if (v === "custom") sheet.chooseFont(); else sheet.store.setFontPreset(v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Font family")
                description: sheet.store.editorFont
                DialogButton {
                    ui: sheet.ui
                    objectName: "chooseFont"
                    text: qsTr("Choose…")
                    onClicked: sheet.chooseFont()
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Text size")
                description: qsTr("Also Ctrl+= and Ctrl+-. The interface follows the desktop's text size.")
                Row {
                    spacing: sheet.ui.gap4
                    IconButton {
                        iconName: "zoom-out"; tooltip: qsTr("Smaller")
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: if (sheet.current) sheet.current.decreaseTextSize()
                    }
                    Text {
                        objectName: "textSizeValue"
                        anchors.verticalCenter: parent.verticalCenter
                        width: sheet.ui.s(44)
                        horizontalAlignment: Text.AlignHCenter
                        text: sheet.current && sheet.current.desktopTextScale > 0
                              ? Math.round(sheet.current.textScale / sheet.current.desktopTextScale * 100) + "%" : "100%"
                        color: sheet.ui.text
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.small
                        font.features: sheet.ui.tabularNumbers
                    }
                    IconButton {
                        iconName: "zoom-in"; tooltip: qsTr("Larger")
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: if (sheet.current) sheet.current.increaseTextSize()
                    }
                    DialogButton {
                        ui: sheet.ui
                        text: qsTr("Reset")
                        onClicked: if (sheet.current) sheet.current.resetTextSize()
                    }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Line width")
                description: qsTr("Characters per line. Full uses the whole window.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "measure"
                    value: sheet.store.measure
                    options: [{ value: 60, label: "60" }, { value: 72, label: "72" },
                              { value: 88, label: "88" }, { value: 0, label: qsTr("Full") }]
                    onPicked: function(v) { sheet.store.set("measure", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Open notes in")
                description: qsTr("The view a new window starts in.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "defaultViewMode"
                    value: sheet.store.defaultViewMode
                    options: [{ value: "last", label: qsTr("Last used") }, { value: "live", label: qsTr("Live") },
                              { value: "source", label: qsTr("Source") }, { value: "read", label: qsTr("Read") }]
                    onPicked: function(v) { sheet.store.set("defaultViewMode", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Tab key")
                description: qsTr("What Tab types outside a list. In a list it nests the item.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "indent"
                    value: sheet.store.indent
                    options: [{ value: "tab", label: qsTr("Tab") }, { value: "2", label: qsTr("2 spaces") },
                              { value: "4", label: qsTr("4 spaces") }]
                    onPicked: function(v) { sheet.store.set("indent", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                visible: sheet.host !== null && sheet.host.focusDimming !== undefined
                label: qsTr("Focus mode")
                description: qsTr("Everything but the paragraph or sentence you're in fades in focus mode (Ctrl+Shift+Return).")
                SettingsSegmented {
                    objectName: "focusDimming"
                    ui: sheet.ui
                    value: sheet.host ? sheet.host.focusDimming : "paragraph"
                    options: [{ value: "paragraph", label: qsTr("Paragraph") },
                              { value: "sentence", label: qsTr("Sentence") }, { value: "off", label: qsTr("Off") }]
                    onPicked: function(v) { sheet.host.focusDimming = v; }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Show created and edited dates")
                description: qsTr("A line under the note's title.")
                SettingsSwitch {
                    ui: sheet.ui
                    objectName: "showMetaLine"
                    checked: sheet.store.showMetaLine
                    onToggled: function(on) { sheet.store.set("showMetaLine", on); }
                }
            }
        }
    }

    // ---- Files & links -------------------------------------------------------
    Component {
        id: filesPage
        PageColumn {
            SettingsRow {
                ui: sheet.ui
                label: qsTr("New notes go in")
                description: qsTr("Where a note made from the palette or New note lands.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "newNoteLocation"
                    value: sheet.store.newNoteLocation
                    options: [{ value: "root", label: qsTr("Vault") }, { value: "current", label: qsTr("Current folder") },
                              { value: "folder", label: qsTr("A folder") }]
                    onPicked: function(v) { sheet.store.set("newNoteLocation", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                visible: sheet.store.newNoteLocation === "folder"
                label: qsTr("Folder for new notes")
                description: qsTr("Inside your notes folder. Created when needed.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "newNoteFolder"
                    text: sheet.store.newNoteFolder
                    placeholder: qsTr("Inbox")
                    onCommitted: function(t) { sheet.store.set("newNoteFolder", t); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Attachments folder")
                description: qsTr("Where pasted and dropped images are saved, inside your notes folder.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "attachmentsFolder"
                    text: sheet.store.attachmentsFolder
                    placeholder: "attachments"
                    onCommitted: function(t) { sheet.store.set("attachmentsFolder", t === "" ? "attachments" : t); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Links")
                description: sheet.store.linkStyle === "wiki" ? "[[Roadmap]]" : "[Roadmap](Roadmap.md)"
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "linkStyle"
                    value: sheet.store.linkStyle
                    options: [{ value: "wiki", label: qsTr("Wiki links") }, { value: "markdown", label: qsTr("Markdown links") }]
                    onPicked: function(v) { sheet.store.set("linkStyle", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Link path")
                description: sheet.store.linkFormat === "shortest" ? qsTr("The shortest name that finds the note.")
                           : sheet.store.linkFormat === "relative" ? qsTr("The path from the note you're writing in.")
                           : qsTr("The path from your notes folder.")
                SettingsSegmented {
                    ui: sheet.ui
                    objectName: "linkFormat"
                    value: sheet.store.linkFormat
                    options: [{ value: "shortest", label: qsTr("Shortest") }, { value: "relative", label: qsTr("Relative") },
                              { value: "absolute", label: qsTr("From vault") }]
                    onPicked: function(v) { sheet.store.set("linkFormat", v); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Update links when renaming")
                description: qsTr("Rewrites links in other notes when a note gets a new name.")
                SettingsSwitch {
                    ui: sheet.ui
                    objectName: "updateLinksOnRename"
                    checked: sheet.store.updateLinksOnRename
                    onToggled: function(on) { sheet.store.set("updateLinksOnRename", on); }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Ask before moving to the trash")
                description: qsTr("Notes go to the desktop's trash either way, where you can restore them.")
                SettingsSwitch {
                    ui: sheet.ui
                    objectName: "confirmTrash"
                    checked: sheet.store.confirmTrash
                    onToggled: function(on) { sheet.store.set("confirmTrash", on); }
                }
            }
        }
    }

    // ---- Appearance (read-only: the theme decides) -----------------------------
    Component {
        id: appearancePage
        PageColumn {
            Text {
                Layout.fillWidth: true
                Layout.topMargin: sheet.ui.gap8
                Layout.bottomMargin: sheet.ui.gap8
                text: qsTr("Omawrite follows your Omarchy theme and changes with it. Pick a theme from the Omarchy menu.")
                color: sheet.ui.muted
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.small
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignLeft
            }
            // A small preview of the theme: the page, ink, accent and palette.
            Rectangle {
                objectName: "themePreview"
                Layout.fillWidth: true
                Layout.preferredHeight: sheet.ui.s(96)
                Layout.bottomMargin: sheet.ui.gap8
                radius: sheet.ui.radiusCard
                color: sheet.ui.background
                border.color: sheet.ui.outline
                Column {
                    anchors.fill: parent
                    anchors.margins: sheet.ui.gap16
                    spacing: sheet.ui.gap6
                    Text {
                        text: qsTr("Roadmap")
                        color: sheet.ui.text
                        font.family: sheet.store.editorFont
                        font.pixelSize: sheet.ui.s(18)
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: qsTr("Links back to <font color=\"%1\">Field notes</font>.").arg(sheet.ui.accent)
                        textFormat: Text.StyledText
                        color: sheet.ui.text
                        font.family: sheet.store.editorFont
                        font.pixelSize: sheet.ui.s(13)
                    }
                    Row {
                        spacing: sheet.ui.gap4
                        Repeater {
                            model: {
                                const colors = typeof backend !== "undefined" && backend.themeColors ? backend.themeColors : ({});
                                return ["color1", "color2", "color3", "color4", "color5", "color6"]
                                    .map(function(k) { return colors[k]; }).filter(function(c) { return !!c; });
                            }
                            delegate: Rectangle {
                                required property var modelData
                                width: sheet.ui.s(14); height: width; radius: width / 2
                                color: modelData
                            }
                        }
                    }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Light or dark")
                description: qsTr("Comes from the theme.")
                Text {
                    text: sheet.ui.dark ? qsTr("Dark") : qsTr("Light")
                    color: sheet.ui.muted
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.small
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Accent")
                description: qsTr("The theme's accent marks links, the caret and focus.")
                Row {
                    spacing: sheet.ui.gap8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: sheet.ui.s(16); height: width; radius: width / 2
                        color: sheet.ui.accent
                        border.color: sheet.ui.outline
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: sheet.ui.accent.toString().toUpperCase()
                        color: sheet.ui.muted
                        font.family: sheet.ui.uiFont
                        font.pixelSize: sheet.ui.small
                    }
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Interface text")
                description: qsTr("Follows the desktop's text size, set with omarchy display text size.")
                Text {
                    text: Math.round(sheet.ui.textScale * 100) + "%"
                    color: sheet.ui.muted
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.small
                    font.features: sheet.ui.tabularNumbers
                }
            }
        }
    }

    // ---- Daily notes & templates (W2-E's per-vault settings on workspace) -------
    Component {
        id: dailyPage
        PageColumn {
            id: daily
            readonly property bool available: sheet.workspace !== null && sheet.workspace.dailyFolder !== undefined
            Text {
                visible: !daily.available
                Layout.fillWidth: true
                Layout.topMargin: sheet.ui.gap8
                text: qsTr("Open a notes folder to set up daily notes and templates.")
                color: sheet.ui.muted
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.small
                wrapMode: Text.Wrap
            }
            SettingsRow {
                ui: sheet.ui
                visible: daily.available
                label: qsTr("Daily note folder")
                description: qsTr("Today's note is made here, in this notes folder.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "dailyFolder"
                    text: sheet.workspace && sheet.workspace.dailyFolder !== undefined ? sheet.workspace.dailyFolder : ""
                    placeholder: "Daily"
                    onCommitted: function(t) { sheet.workspace.dailyFolder = t; }
                }
            }
            SettingsRow {
                ui: sheet.ui
                visible: daily.available
                label: qsTr("Date format")
                description: qsTr("Names each daily note, as in YYYY-MM-DD.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "dailyFormat"
                    text: sheet.workspace && sheet.workspace.dailyFormat !== undefined ? sheet.workspace.dailyFormat : ""
                    placeholder: "YYYY-MM-DD"
                    onCommitted: function(t) { sheet.workspace.dailyFormat = t; }
                }
            }
            SettingsRow {
                ui: sheet.ui
                visible: daily.available
                label: qsTr("Daily note template")
                description: qsTr("A note in the templates folder each new day starts from. Leave empty for none.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "dailyTemplate"
                    text: sheet.workspace && sheet.workspace.dailyTemplate !== undefined ? sheet.workspace.dailyTemplate : ""
                    placeholder: "Daily.md"
                    onCommitted: function(t) { sheet.workspace.dailyTemplate = t; }
                }
            }
            SettingsRow {
                ui: sheet.ui
                visible: daily.available
                label: qsTr("Templates folder")
                description: qsTr("Notes here are offered by Insert template.")
                SettingsField {
                    ui: sheet.ui
                    objectName: "templateFolder"
                    text: sheet.workspace && sheet.workspace.templateFolder !== undefined ? sheet.workspace.templateFolder : ""
                    placeholder: "Templates"
                    onCommitted: function(t) { sheet.workspace.templateFolder = t; }
                }
            }
        }
    }

    // ---- Hotkeys ---------------------------------------------------------------
    Component {
        id: hotkeysPage
        ColumnLayout {
            id: hotkeys
            property alias list: list
            spacing: 0
            readonly property var rows: {
                if (!sheet.registry) return [];
                const q = search.currentText.trim().toLowerCase();
                return sheet.registry.entries.filter(function(e) {
                    return q === "" || (e.title + " " + e.keys.join(" ")).toLowerCase().indexOf(q) >= 0;
                });
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: sheet.ui.gap24
                Layout.rightMargin: sheet.ui.gap24
                Layout.bottomMargin: sheet.ui.gap8
                spacing: sheet.ui.gap8
                SettingsField {
                    ui: sheet.ui
                    id: search
                    objectName: "hotkeySearch"
                    Layout.fillWidth: true
                    placeholder: qsTr("Search commands or keys")
                }
                DialogButton {
                    ui: sheet.ui
                    objectName: "resetAllKeys"
                    text: qsTr("Reset all")
                    enabled: sheet.registry && Object.keys(sheet.registry.keyOverrides).length > 0
                    onClicked: sheet.store.resetAllKeys()
                }
            }
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: sheet.ui.gap24
                Layout.rightMargin: sheet.ui.gap24
                Layout.bottomMargin: sheet.ui.gap4
                text: sheet.recordingId === ""
                      ? qsTr("Click a key to change it, or + to add one.")
                      : sheet.conflictId !== ""
                        ? qsTr("%1 is used by “%2”. ↩ Use it here instead · Esc Cancel").arg(sheet.pendingSequence).arg(sheet.conflictTitle)
                        : sheet.recordingHint !== "" ? sheet.recordingHint
                        : qsTr("Press the new keys. Backspace removes, Esc cancels.")
                objectName: "hotkeyHint"
                color: sheet.conflictId !== "" ? sheet.ui.danger : sheet.ui.muted
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.caption
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignLeft
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: sheet.ui.hairline }
            ListView {
                id: list
                objectName: "hotkeyList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: hotkeys.rows
                activeFocusOnTab: true
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Keys.onReturnPressed: if (currentItem) currentItem.recordFirst()
                Keys.onEnterPressed: if (currentItem) currentItem.recordFirst()
                Keys.onDeletePressed: if (currentItem && currentItem.overridden) sheet.store.resetKeys(currentItem.modelData.id)
                delegate: Item {
                    id: keyRow
                    required property var modelData
                    required property int index
                    readonly property var definition: sheet.registry.definition(modelData.id)
                    readonly property bool editable: definition && definition.owner !== "editor"
                    readonly property bool overridden: sheet.registry.keyOverrides[modelData.id] !== undefined
                    readonly property bool recording: sheet.recordingId === modelData.id
                    readonly property bool keysHere: ListView.isCurrentItem && list.activeFocus
                    function recordFirst() { if (editable) sheet.beginRecording(modelData.id, 0); }
                    objectName: "hotkey:" + modelData.id
                    width: list.width
                    height: sheet.ui.s(36)
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: sheet.ui.gap16
                        anchors.rightMargin: sheet.ui.gap16
                        radius: sheet.ui.radiusSmall
                        color: keyRow.keysHere ? sheet.ui.selection : rowHover.containsMouse ? sheet.ui.hover : "transparent"
                        border.width: keyRow.keysHere ? 1 : 0
                        border.color: sheet.ui.selectionOutline
                    }
                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: list.currentIndex = keyRow.index
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: sheet.ui.gap24
                        anchors.rightMargin: sheet.ui.gap24
                        spacing: sheet.ui.gap8
                        Text {
                            Layout.fillWidth: true
                            text: keyRow.modelData.title
                            color: sheet.ui.text
                            font.family: sheet.ui.uiFont
                            font.pixelSize: sheet.ui.body
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignLeft
                        }
                        Text {
                            visible: !keyRow.editable
                            text: qsTr("Editor key")
                            color: sheet.ui.faint
                            font.family: sheet.ui.uiFont
                            font.pixelSize: sheet.ui.caption
                        }
                        // One cap group per sequence; the one being recorded
                        // shows the keys pressed so far, outlined in accent.
                        Repeater {
                            model: keyRow.recording && sheet.recordingIndex >= keyRow.modelData.keys.length
                                   ? keyRow.modelData.keys.concat([""]) : keyRow.modelData.keys
                            delegate: Rectangle {
                                id: capGroup
                                required property string modelData
                                required property int index
                                readonly property bool live: keyRow.recording && sheet.recordingIndex === index
                                readonly property bool clash: modelData !== "" && sheet.clashes[sheet.normalize(modelData)] === true
                                objectName: "keycap:" + keyRow.modelData.id + ":" + index
                                Layout.preferredHeight: sheet.ui.s(22)
                                Layout.preferredWidth: caps.implicitWidth + sheet.ui.gap8
                                radius: sheet.ui.radiusSmall
                                color: capHover.containsMouse && keyRow.editable ? sheet.ui.hover : "transparent"
                                border.width: live ? 1 : 0
                                border.color: sheet.conflictId !== "" && live ? sheet.ui.danger : sheet.ui.accent
                                Row {
                                    id: caps
                                    anchors.centerIn: parent
                                    spacing: sheet.ui.gap2
                                    Repeater {
                                        model: capGroup.live
                                               ? (sheet.pendingSequence !== "" ? sheet.keyParts(sheet.pendingSequence) : [qsTr("Press keys…")])
                                               : sheet.keyParts(capGroup.modelData)
                                        delegate: Rectangle {
                                            required property string modelData
                                            height: sheet.ui.s(16)
                                            width: Math.max(height, capText.implicitWidth + sheet.ui.gap4 * 2)
                                            radius: sheet.ui.radiusSmall
                                            color: capGroup.clash ? sheet.ui.withAlpha(sheet.ui.danger, 0.14) : sheet.ui.rest
                                            Text {
                                                id: capText
                                                anchors.centerIn: parent
                                                text: parent.modelData
                                                color: capGroup.clash ? sheet.ui.danger : sheet.ui.muted
                                                font.family: sheet.ui.uiFont
                                                font.pixelSize: sheet.ui.caption
                                            }
                                        }
                                    }
                                }
                                MouseArea {
                                    id: capHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: keyRow.editable
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { list.currentIndex = keyRow.index; sheet.beginRecording(keyRow.modelData.id, capGroup.index); }
                                }
                                ToolTip.visible: capHover.containsMouse && capGroup.clash
                                ToolTip.text: qsTr("Another command uses these keys too")
                            }
                        }
                        IconButton {
                            objectName: "addKey:" + keyRow.modelData.id
                            visible: keyRow.editable
                            iconName: "plus"
                            tooltip: qsTr("Add keys")
                            onClicked: { list.currentIndex = keyRow.index; sheet.beginRecording(keyRow.modelData.id, keyRow.modelData.keys.length); }
                        }
                        IconButton {
                            objectName: "resetKeys:" + keyRow.modelData.id
                            opacity: keyRow.overridden ? 1 : 0
                            enabled: keyRow.overridden
                            iconName: "undo"
                            tooltip: qsTr("Reset to default")
                            onClicked: sheet.store.resetKeys(keyRow.modelData.id)
                        }
                    }
                }
            }
        }
    }
    function keyParts(sequence) {
        const parts = sequence.endsWith("++") ? sequence.slice(0, -2).split("+").concat(["+"]) : sequence.split("+");
        return parts.map(function(p) { return p === "Meta" ? "Super" : p; });
    }

    // ---- About -------------------------------------------------------------------
    Component {
        id: aboutPage
        PageColumn {
            Text {
                Layout.topMargin: sheet.ui.gap8
                text: "Omawrite"
                color: sheet.ui.text
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.title
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                Layout.bottomMargin: sheet.ui.gap8
                text: qsTr("Markdown notes for Omarchy, kept as plain files in a folder.")
                color: sheet.ui.muted
                font.family: sheet.ui.uiFont
                font.pixelSize: sheet.ui.small
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignLeft
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Version")
                Text {
                    objectName: "aboutVersion"
                    text: Qt.application.version
                    color: sheet.ui.muted
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.small
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("License")
                description: qsTr("Free to use, change and share.")
                Text {
                    text: "MIT"
                    color: sheet.ui.muted
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.small
                }
            }
            SettingsRow {
                ui: sheet.ui
                label: qsTr("Icons")
                description: qsTr("Hugeicons Stroke Rounded, under the MIT license.")
                Text {
                    text: "hugeicons.com"
                    color: sheet.ui.muted
                    font.family: sheet.ui.uiFont
                    font.pixelSize: sheet.ui.small
                }
            }
        }
    }
}
