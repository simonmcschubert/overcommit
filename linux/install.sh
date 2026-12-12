#!/bin/sh
# Install the unpacked Linux build in the current user's data directory.
set -eu
cd "$(dirname "$0")"
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
dest="$data/overcommit"
apps="$data/applications"
mkdir -p "$dest" "$apps"
install -m 755 overcommit "$dest/overcommit"
install -m 644 icon.png "$dest/icon.png"
cat > "$apps/overcommit.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Overcommit
Comment=Defend your sanctuary on the salt flats
Exec="$dest/overcommit"
Icon=$dest/icon.png
Terminal=false
Categories=Game;StrategyGame;
EOF
printf 'Installed Overcommit in %s\n' "$dest"
