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
