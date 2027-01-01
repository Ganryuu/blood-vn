#!/bin/sh
# Adds blood-vn to a Linux desktop's applications, for this user only. The desktop also takes the
# window's icon from here. Run again after moving the checkout; --remove undoes it.
set -eu
cd "$(dirname "$0")/.."
here=$(pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}"
entry="$data/applications/blood-vn.desktop"
icon="$data/icons/hicolor/scalable/apps/blood-vn.svg"
refresh() {
    if command -v update-desktop-database >/dev/null; then update-desktop-database -q "$data/applications" || true; fi
    if command -v gtk-update-icon-cache >/dev/null; then gtk-update-icon-cache -qtf "$data/icons/hicolor" || true; fi
}
if [ "${1:-}" = --remove ]; then
    rm -f "$entry" "$icon"
    refresh
    echo 'Removed blood-vn from your applications.'
    exit 0
fi
[ -x bin/blood-vn ] || { echo 'Build it first: sh scripts/setup.sh' >&2; exit 1; }
case "$here" in
    *[\"\`\$\\%]*) echo "This folder's name has a character a launcher cannot hold: $here" >&2; exit 1 ;;
esac
mkdir -p "$data/applications" "$(dirname "$icon")"
cp studio/icon.svg "$icon"
# Path: a checkout with a stories folder keeps its library there.
cat > "$entry" <<END
[Desktop Entry]
Type=Application
Name=blood-vn
GenericName=Visual novel reader
Comment=Visual novels written for your Japanese level
Exec="$here/bin/blood-vn"
Path=$here
Icon=blood-vn
Terminal=false
Categories=Education;Languages;
Keywords=Japanese;JLPT;novel;
StartupWMClass=blood-vn
END
refresh
echo 'Added blood-vn to your applications.'
