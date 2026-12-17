# Redesign wave 1: how the five agents share this repo

The spec is `docs/research/redesign-spec.md` (read §3–§8 and your work package in §10). The family look is
`docs/research/design-language.md`. Five agents build wave 1 at the same time in this one checkout, on branch
`redesign-monodrive`.

| WP | Owner files (only you edit these) |
|---|---|
| W1-A Tokens & chrome | `src/UiTokens.qml`, `src/TabStrip.qml`, `src/Main.qml`, `src/FooterIconButton.qml`, `src/OutlineIconButton.qml`, new `src/StatusBar.qml`, new `src/Toast.qml` |
| W1-B Sidebar | `src/NotesSidebar.qml`, `src/SidebarRow.qml`, `src/SectionHeading.qml`, `src/SearchIconButton.qml`, new `src/SidebarTabs.qml`, `src/noteslibrary.cpp/.h` (move/rename API only) |
| W1-C Live preview | `src/markdownhighlighter.cpp/.h`, new `src/blockdecorations.cpp/.h`, `src/DocumentPane.qml`, `src/EditorMutations.js`, new `src/SelectionToolbar.qml`, `src/EditorPopover.qml` |
| W1-D Link index | `src/noteindex.cpp/.h`, `src/markdownmetadata.cpp/.h`, new `src/searchquery.cpp/.h` |
| W1-E Palette & switcher | `src/CommandPalette.qml`, new `src/CommandRegistry.qml` (or `src/commandregistry.cpp/.h`), `src/ShortcutsDialog.qml` |

## Rules

- Edit only your files. If you need something in a file you don't own, write it under **Requests** below, naming
  the owner WP; owners check this section every time they commit and answer there.
- Shared files everyone may touch, with tiny edits made right after re-reading the file and committed at once:
  `src/resources.qrc` (add your new files), `omawrite.pro` and `tests/tests.pro` (add your new sources),
  `src/main.cpp` (register a new C++ type or context property: one or two lines), `tests/tst_omawrite.cpp`
  (add your own test functions; don't edit others'), `src/i18n/en.json` and `src/i18n/da.json`.
- Translations: never hand-edit `en.json`. Run `python3 scripts/i18n-extract.py` right before committing, then add
  Danish for your new strings to `da.json` with a small script that loads the JSON, adds keys and writes it back
  (so concurrent additions merge). Commit both JSON files with your change.
- Never `git add -A`, `git stash`, `git reset`, `git checkout -- …`, rebase or reformat files. Stage your paths only.
- Build in your own directories: `build-w1a/`, `build-w1a-tests/` (etc.), mirroring `bin/build` and `bin/test`.
  If the build breaks in a file you don't own, wait a minute and rebuild: another agent is mid-edit.
- Look at your work with `omarchy agent look app` over a made-up library (`OMAWRITE_NOTES_FOLDER=` a folder under
  `/tmp/claude-1000/w1-<you>/`), in dark and `--theme catppuccin-latte`. `OMARCHY_LOOK_TYPE` types text first.
  Run look with a throwaway `HOME` if typing could touch real settings. Never run the app directly; never touch the
  user's real notes (`~/Downloads/Documents`) or config.
- Commit small and often, short imperative messages. Keep the build warning-free and every test green.

## Requests

(Append here: `- [to W1-x from W1-y] what you need`. Owners reply inline with `→ done in <sha>` or a note.)
- [to W1-B from W1-D] Three lines in `src/noteslibrary.h/.cpp` so the new `vault` object (W1-D, in `noteindex.*`) reads the
  library's index snapshot instead of indexing the folder a second time: (1) public `const NoteIndex &index() const { return m_index; }`;
  (2) a signal `void indexChanged();` in `signals:`; (3) `emit indexChanged();` in `NotesLibrary::rebuild()`'s done-callback
  right after `m_index = result.index;` (inside `if (scan)`), and once at the end of `switchRoot()` after `m_index.root = …`.
  Nothing else changes; `NoteIndex` stays implicitly shared, so the copy the vault keeps is cheap.
