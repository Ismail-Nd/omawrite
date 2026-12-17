# Omawrite notes API

The global QML context property `notes` follows `backend.workspace()` automatically, including folder changes, tab switches, saves and renames. Choose the root with `workspace.folder = selectedFolder`. Use local filesystem paths for strings, or the note's `url` with `workspace.openFile(url)`. Folder arguments accept absolute paths inside the root, root-relative folders, or `""` for the root. All positions are zero-based UTF-16 offsets.

## State

| Property | QML example | Meaning |
|---|---|---|
| string rootPath | `enabled: notes.rootPath !== ""` | Absolute root, empty until chosen |
| bool indexing | `running: notes.indexing` | Background index in progress |
| int noteCount | `text: notes.noteCount` | Total Markdown files |
| string currentPath | `text: notes.currentPath` | Active file or empty |
| bool currentPinned | `checked: notes.currentPinned` | Active file is pinned |
| string currentFolder | `notes.currentFolder = model.folder` | Writable, direct children only. Default `"*"` shows all folders |
| string currentTag | `notes.currentTag = model.tag` | Writable, intersects currentFolder. Empty clears it |
| string sortBy | `notes.sortBy = "title"` | Writable, "modified" (newest first, default) or "title" |
| string searchQuery | `onTextChanged: notes.searchQuery = text` | Writable, full text across library, empty clears results |
| string quickQuery | `onTextChanged: notes.quickQuery = text` | Writable, fuzzy title and path, empty shows recent first |
| string error | `text: notes.error` | Last library error |

Each property has its own `<property>Changed()` signal. Model objects are constant, with notifying `count` and `get(index)` returning a role map, e.g. `workspace.openFile(notes.quickResults.get(0).url)`.

## Models

| ListView binding | Roles |
|---|---|
| `model: notes.folders` | string name, path (absolute), folder (relative), int depth (top level 0), noteCount (direct children). Root omitted |
| `model: notes.tags` | string tag (without #), int noteCount |
| `model: notes.noteList` | Common note roles, filtered and sorted as above |
| `model: notes.searchResults` | Common roles plus int matchStart (document), matchLength, matchCount and list matchRanges of {start, length} relative to snippet |
| `model: notes.quickResults` | Common roles plus int score |
| `model: notes.backlinks` | Common roles for notes linking to currentPath |
| `model: notes.pinned` | Common roles, persisted per library |
| `model: notes.recent` | Common roles, up to 30 most recently activated notes, persisted per library |
| `model: notes.templates` | Common roles for notes under Templates/ (case insensitive) |

Common roles are string `path` (absolute), url `url`, string `relativePath`, `folder` (relative), `fileName` (with extension), `title` (first heading or file stem), `snippet`, date `modified`, int `wordCount`, string lists `tags` and `links`, bool `pinned`.

```qml
ListView {
    model: notes.noteList
    delegate: ItemDelegate {
        required property var model
        text: model.title
        onClicked: workspace.openFile(model.url)
    }
}
```

## Actions and signals

File actions return void. Creation and daily notes open automatically in the workspace. Rename and move preserve open tabs. Confirm trash in the UI first. File changes refresh the models automatically. Listen for completion and errors instead of assuming synchronous results.

| QML example | Effect |
|---|---|
| `notes.createNote("Projects", "Plan")` | Creates missing folders and Plan.md with a title heading, choosing a unique name |
| `notes.createFolder("", "Projects")` | Creates a child folder, including missing parents |
| `notes.renameNote(model.path, "Design", true)` | Renames the file. Optional final bool defaults to false and enables rewriting wiki targets in other notes. Heading stays intact |
| `notes.moveNote(model.path, "Archive")` | Moves into an existing folder |
| `notes.trashNote(model.path)` | Moves to desktop trash. Refuses unsaved edits |
| `notes.setPinned(model.path, !model.pinned)` | Pins or unpins |
| `notes.openDailyNote()` | Opens or creates Daily/YYYY-MM-DD.md using Templates/Daily.md if present |
| `notes.createFromTemplate(model.path, "", "Plan")` | Creates a note using the template, expanding {{title}} and {{date}} |
| `const path = notes.resolveWikiLink("Plan")` | Returns absolute path or empty string. Supports aliases and anchors |
| `notes.openNote(path)` | Opens a library note via the workspace |
| `notes.exportHtml(selectedFile.toString())` | Exports active buffer, including edits, to a local .html file |
| `notes.exportPdf(selectedFile.toString())` | Same for PDF. Exports accept absolute paths or file URLs |
| `notes.refresh()` | Requests a full rescan |

```qml
Connections {
    target: notes
    function onFailed(message) { errorLabel.text = message }
    function onCompleted(action, path) { console.log(action, path) }
    function onNoteCountChanged() { console.log(notes.noteCount) }
}
```

`completed(string action, string path)` uses the file action method name and resulting absolute path (old path for trash). `failed(string message)` reports failures, including partial link updates.

## Live editor statistics

Use the active Backend, `workspace.activeBackend`, or a pane's own document backend. No need to push editor text into the library.

| Property | Example |
|---|---|
| int wordCount | `text: current.wordCount` |
| int characterCount | `text: current.characterCount` |
| int readingMinutes | `text: current.readingMinutes` (200 words/min, rounded up) |
| list outline | `model: current.outline`, then `text: modelData.title`, `leftPadding: modelData.level * 12`, `onClicked: editor.cursorPosition = modelData.position` |

Word count and reading time notify via `wordCountChanged()`, character count and outline via `statisticsChanged()`.

## Editing helpers

| QML example | Effect |
|---|---|
| `current.wikiLinkAt(editor.cursorPosition)` | Target of the `[[link]]` at or against the position (alias dropped), or `""`. Fenced code has none |
| `current.toggleTask(position, onBoxOnly)` | Ticks or clears the `- [ ]` box on the position's line as one undo step; with `onBoxOnly` only a position on the box counts. Returns whether it toggled |
| `backend.uiState("sidebarVisible", true)` / `backend.setUiState(key, value)` | Window state kept across restarts under `ui/` in the settings. The fallback's type decides the value's, so a bool reads back as a bool. Writes are skipped while `OMARCHY_LOOK_SCREENSHOT` is set |

Wiki links whose target no note resolves to are drawn quieter with a dashed underline. The library hands each open document a resolver and restyles only lines holding `[[` when the index changes. Live preview hides a heading's `#`s off the caret's line, and inline markers, backticks, link destinations and a wiki link's brackets (and `target|` before an alias) off the caret's span. It is formatting only: the saved bytes are the loaded ones, non-breaking spaces and line separators included.

## Desktop integration

Use `radius: backend.themeRadius` (int, default 0, themeRadiusChanged), `color: backend.themeColors.red || backend.themeAccent` (map, themeColorsChanged) and `text: translator.language` (string, changed). The translator watches the Omarchy language and reads `:/i18n/<code>.json`. Flat English keys map to translated strings or plural objects such as `{"one":"%n note","other":"%n notes"}`. Use `qsTr("%n notes", "", count)`.

For chrome that follows only the desktop scale, bind to `backend.desktopTextScale` (real, `textScaleChanged`). Use `backend.textScale` for the editor including zoom.

Set `OMAWRITE_NOTES_FOLDER` to an existing local directory for a session-only root in the app or CLI. An offscreen capture uses `OMARCHY_LOOK_SIZE` (for example `1200x800`), ignores maximized state and leaves saved geometry and note history alone. Example with a sample folder:

```sh
OMAWRITE_NOTES_FOLDER=/tmp/sample-notes OMARCHY_LOOK_SIZE=1200x800 \
  OMARCHY_LOOK_KEYS=Ctrl+P OMARCHY_LOOK_SCREENSHOT=/tmp/notes.png ./build/omawrite
```

## Requests from UI

### From the UI agent (2026-12-17)

1. **Wire `notes` into QML** in `main.cpp` (`setContextProperty("notes", …)`) and into the test harness that loads `qrc:/Main.qml`. Until it lands the UI guards with `typeof notes !== "undefined"`.
2. **Window rounding**: `backend.themeRadius` (int, NOTIFY) from Hyprland's `decoration:rounding`, re-read on `configreloaded` as in the omarchy-make-app `Theme` template. The UI caps small elements at `Math.min(4, radius)`. 0 when Hyprland isn't running.
3. **Translations**: there is no translation mechanism yet. The UI now writes every string as `qsTr(...)`. Please add the template `Translator` (reads `~/.config/omarchy/language`, loads `:/i18n/<code>.json`, installs itself so `qsTr` resolves, emits a change that triggers `engine.retranslate()`), exposed as `translator` with a `language` property. I (UI) own `src/i18n/*.json` and `resources.qrc`; I'll add `src/i18n/en.json` listing every string once you confirm the loader's expected format (template: flat `{ "English": "Translation" }`, plural forms as `{ "one": …, "other": … }`).
4. **Theme palette extras** (nice to have): `backend.themeMuted` isn't needed — the UI derives greys from foreground at fixed alphas — but `backend.themeColors` (QVariantMap of every key in colors.toml, NOTIFY themeColorsChanged) would let the UI use `red` for destructive actions.
5. **Look harness `--language`** works only once (3) lands; nothing else needed there.

### Backend integration status

All five UI requests are implemented. The app and test harness both expose `notes` and `translator`. For the quick switcher, listen for `onModelReset()` on `notes.quickResults` as the order can change with the same count.

### From the UI agent, round 2 (2026-12-17)

6. **Chrome scale without the user's zoom**: please expose `backend.desktopTextScale` (qreal, NOTIFY textScaleChanged) — the desktop's factor alone, without the Ctrl+=/− zoom. The sidebar, tabs and status bar follow it; only the writing follows `textScale`. (With the user's saved zoom of 0.75 the chrome otherwise drops to 9 px.) The UI falls back to `max(0.9, textScale)` until it lands.
7. **Look harness size**: `OMARCHY_LOOK_SIZE` loses to the saved geometry, because `Main.qml` calls `showMaximized()` from `backend.windowGeometry()` after main.cpp resizes. Could `windowGeometry()` report `maximized: false` and the requested size while `OMARCHY_LOOK_SCREENSHOT` is set (or main.cpp resize after load and `showNormal()`)? Screenshots currently come out 796×796.
8. **Look harness folder** (nice to have): an env var such as `OMAWRITE_NOTES_FOLDER` that overrides the saved workspace folder for a session (not persisted), so screenshots can use a sample library instead of the user's real notes.

### From the UI agent, round 3 (2026-12-17)

9. **Window tests for the new UI** (tests are yours): objectNames to drive — `commandPalette` (Popup; `show("notes"|"commands")`, list `paletteList`), `notesSidebar` (`focusSearch()`, field `sidebarSearchField`), `inspector`, `sidebarToggle`, `inspectorToggle`, `paletteButton`, `newNoteButton`, `dailyNoteButton`, `createDialog` (field `noteDialogField`), `toast`, `statusBar`, `wordCountLabel`. Worth covering: Ctrl+P opens the switcher and Enter opens the top row; Ctrl+Shift+P runs a command; Ctrl+Shift+F hides `notesSidebar` and `statusBar` and Esc restores them; the inspector's outline follows `current.outline`.
10. **Look harness keys with `sequences:`**: `OMARCHY_LOOK_KEYS=F1` doesn't open the shortcuts dialog because that Shortcut uses `sequences: ["Ctrl+?", "Ctrl+/", "F1"]`; matching against `sequences` too would let screenshots open it.
11. **Shortcut changes for the user's notes**: `Ctrl+P` is now the quick switcher (print moved to `Ctrl+Alt+P`), `Ctrl+Q` quits through the close path, `Ctrl+K` stays Insert Link (a test relies on it), so the palette is `Ctrl+Shift+P` only.

### Backend integration status, rounds 2 and 3

6–8. Done: `backend.desktopTextScale` (NOTIFY `textScaleChanged`); `windowGeometry()` reports the requested size and `maximized: false` while `OMARCHY_LOOK_SCREENSHOT` is set, and doesn't save geometry then; `OMAWRITE_NOTES_FOLDER` overrides the workspace folder for the session without being saved. Covered by `keepsSessionOverridesOutOfWorkspacePreferences`.

9. Done: `drivesTheNotesWindowFromTheKeyboard` loads the real `Main.qml` over a temp notes folder (`OMAWRITE_NOTES_FOLDER`) with the test's temp settings. Ctrl+P opens the switcher and Enter opens the top row, Ctrl+Shift+P runs "Show inspector", the inspector's `outline` follows the current note and its edits, and Ctrl+Shift+F hides `notesSidebar`, `statusBar` and `inspector` until Esc. Any QML warning fails it.

10. Done: the look harness presses keys through every `Shortcut` in the window, Repeater delegates included, matching `sequence` or any of `sequences`, so `--keys F1` opens the shortcuts dialog.

11. Noted; the window test relies on Ctrl+P being the switcher and Ctrl+Shift+P the palette.

Translations: `scripts/i18n-extract.py` now reads `tr()` in the C++ sources as well as `qsTr()` in QML, skipping comments, so `en.json` gains the library's error messages. `englishCatalogListsEveryString` and `catalogsMatchTheEnglishOne` (from the omarchy-make-app template) keep `en.json` and every catalog in step with the sources. `src/i18n/da.json` translates every string, and `danishCatalogTranslatesEveryString` keeps it complete. Backend status messages (for example "Opened %1") and the workspace's errors go through `tr()` too and are in both catalogs. A status already shown keeps its language until the next one replaces it.
