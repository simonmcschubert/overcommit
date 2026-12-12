#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/Overcommit
touch build/.gdignore
engine=${GODOT:-godot}
"$engine" --headless --import
"$engine" --headless --export-release Linux build/Overcommit/overcommit
install -m 644 art/sun_gate_base.png build/Overcommit/icon.png
install -m 755 linux/install.sh build/Overcommit/install.sh
tar -C build -czf build/Overcommit-linux-x86_64.tar.gz Overcommit/overcommit Overcommit/install.sh Overcommit/icon.png
