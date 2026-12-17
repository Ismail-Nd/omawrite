#!/bin/bash
set -euo pipefail
cd /home/ismail/Work/omawrite
stamp=$(date +%Y%m%d-%H%M%S)
for target in "$HOME/.local/bin/omawrite" "$HOME/.local/share/applications/omawrite.desktop"; do
  if [[ -e "$target" || -L "$target" ]]; then cp -a "$target" "$target.bak-$stamp"; fi
done
# Replace atomically so an open editor can keep running safely.
install -Dm755 build/omawrite "$HOME/.local/bin/.omawrite-new-$$"
mv -f "$HOME/.local/bin/.omawrite-new-$$" "$HOME/.local/bin/omawrite"
mkdir -p "$HOME/.local/share/applications"
sed "s|^Exec=.*|Exec=$HOME/.local/bin/omawrite %f|" /usr/share/applications/omawrite.desktop > "$HOME/.local/share/applications/omawrite.desktop"
update-desktop-database "$HOME/.local/share/applications"
echo 'Installed custom Omawrite for this user.'
