This is a user-local edition of Omawrite with document tabs, a notes folder sidebar, and Markdown formatting controls.

Build with `./bin/build`, then run `./install-local.sh` to update the user-local executable and launcher. The installed binary is `~/.local/bin/omawrite`; the launcher override is `~/.local/share/applications/omawrite.desktop`. The packaged `/usr/bin/omawrite` stays available.

To return to the packaged version, remove the two user-local files (or restore their timestamped backups if they existed before this installation), then run `update-desktop-database ~/.local/share/applications`.

The chosen folder is remembered. Open tabs are currently retained while the app is running; closing and reopening starts a new tab. Unsaved drafts use Omawrite's existing recovery mechanism, and files remain standard Markdown documents.
