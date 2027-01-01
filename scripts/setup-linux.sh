#!/bin/sh
# Sets up everything this workspace needs to build on Debian or Ubuntu (x86_64), without root:
#
#   1. the Blood toolchain, in ~/.blood (the official installer, pinned to the version in
#      workspace.blood);
#   2. Clang and lld, unpacked from the distribution's own packages;
#   3. what Blood's `ui` package needs to open a window: wgpu-native v29 and the Wayland, XCB,
#      xkbcommon, FreeType, HarfBuzz, Fontconfig and D-Bus development headers.
#
# Items 2 and 3 go under one folder (default ~/.local/opt/clang-20) and nothing outside it is
# touched, so removing that folder undoes them. Run it again at any time; it starts that folder
# afresh. Afterwards:  . ./env.sh && blood pkg fetch && blood test
#
# Why not just `apt install` the headers? That works too (see README.md). This route needs no
# password, and it is the one this project was developed with.
set -eu

BLOOD_VERSION=$(awk -F '"' '/^[[:space:]]*toolchain:/ {print $2}' "$(dirname "$0")/../workspace.blood")
LLVM=20
WGPU_URL=https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-x86_64-release.zip
WGPU_SHA256=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a

PREFIX="${BLOOD_VN_TOOLCHAIN:-$HOME/.local/opt/clang-$LLVM}"
L="$PREFIX/usr/lib/llvm-$LLVM"      # Clang's own prefix; Blood trusts headers under $L/include
U="$PREFIX/usr/lib/blood-ui"        # libraries the desktop app links against

say() { printf '\n== %s\n' "$*"; }
die() { printf 'setup-linux: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "this needs \`$1\` ($2)"; }

# The names of the files in the zip archive $1, one a line.
zip_names() {
    case $UNZIP in
        unzip) unzip -Z1 "$1" ;;
        # busybox prints a table (size, date, time, name) with `/` and `..` already taken off the
        # front of a name, and says what it took off: that counts as a name here too.
        busybox) busybox unzip -l "$1" 2>&1 | sed -n \
            -e "s/^unzip: removing leading '\(.*\)' from member names\$/\1/p" \
            -e 's/^ *[0-9][0-9]* *[0-9][0-9-]* *[0-9][0-9]:[0-9][0-9] *//p' ;;
        bsdtar) bsdtar -tf "$1" ;;
    esac
}

# Unpacks the zip archive $1 into the folder $2, after checking that no file in it is named
# with an absolute path or a `..`, which would put it outside that folder.
unpack_zip() {
    names=$(zip_names "$1") && [ -n "$names" ] || die "$UNZIP could not list $1"
    outside=$(printf '%s\n' "$names" | grep -E '^/|(^|/)\.\.(/|$)' | head -n 1) || true
    [ -z "$outside" ] || die "$1 names a file outside the folder it is unpacked into: $outside"
    case $UNZIP in
        unzip) unzip -q -o "$1" -d "$2" ;;
        busybox) busybox unzip -q -o "$1" -d "$2" ;;
        bsdtar) bsdtar -xf "$1" -C "$2" ;;
    esac || die "$UNZIP could not unpack $1"
}

[ "$(uname -s)" = Linux ] || die "this script is for Linux; see README.md for other systems"
[ "$(uname -m)" = x86_64 ] || die "this script only knows x86_64; see README.md for what to install by hand"
need apt-get "it unpacks Debian/Ubuntu packages; on another distribution see README.md"
need dpkg "it unpacks Debian/Ubuntu packages"
need curl "sudo apt install curl"
need sha256sum "part of coreutils"
# wgpu-native comes as a zip archive; any one of these unpacks it.
if command -v unzip >/dev/null 2>&1; then
    UNZIP=unzip
elif command -v busybox >/dev/null 2>&1 && busybox --list 2>/dev/null | grep -qx unzip; then
    UNZIP=busybox
elif command -v bsdtar >/dev/null 2>&1; then
    UNZIP=bsdtar
else
    die "this needs a program that unpacks zip archives: sudo apt install unzip (busybox or bsdtar, from libarchive-tools, will also do)"
fi
[ -f /usr/include/stdio.h ] && ls /usr/lib/gcc/x86_64-linux-gnu/*/crtbegin.o >/dev/null 2>&1 ||
    die "the C library headers and startup files are missing: sudo apt install build-essential"

# --- 1. Blood ------------------------------------------------------------------------------
if [ -x "$HOME/.blood/bin/blood" ]; then
    say "Blood is already installed: $("$HOME/.blood/bin/blood" --version 2>/dev/null | head -1)"
else
    say "Installing Blood $BLOOD_VERSION into ~/.blood"
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/install.sh" "https://raw.githubusercontent.com/anomalyco/blood/v$BLOOD_VERSION/tools/install/install.sh"
    echo "274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3  $tmp/install.sh" | sha256sum -c -
    sh "$tmp/install.sh" --version "$BLOOD_VERSION"
    rm -rf "$tmp"
fi

# --- 2. Clang and lld ----------------------------------------------------------------------
say "Unpacking Clang $LLVM into $PREFIX"
# Only ever replace a folder this script made.
if [ -e "$PREFIX" ] && [ ! -d "$L" ] && [ -n "$(ls -A "$PREFIX" 2>/dev/null)" ]; then
    die "$PREFIX exists and is not a toolchain this script made; move it away or set BLOOD_VN_TOOLCHAIN"
fi
rm -rf "$PREFIX"
mkdir -p "$PREFIX/debs" "$PREFIX/sysroot" "$U"
cd "$PREFIX/debs"
apt-get download \
    "clang-$LLVM" "lld-$LLVM" "libllvm$LLVM" "libclang-cpp$LLVM" "libclang1-$LLVM" \
    "libclang-common-$LLVM-dev" "llvm-$LLVM-linker-tools" >/dev/null ||
    die "apt could not fetch clang-$LLVM. Try \`sudo apt update\`; if this release has no clang-$LLVM package, see README.md"
for deb in *.deb; do dpkg -x "$deb" "$PREFIX"; done
rm -f ./*.deb
# libLLVM unpacks into the multiarch folder, which the unpacked clang does not search.
for so in "$PREFIX"/usr/lib/x86_64-linux-gnu/libLLVM*.so*; do
    [ -e "$L/lib/$(basename "$so")" ] || ln -s "../../x86_64-linux-gnu/$(basename "$so")" "$L/lib/"
done
absent=$(ldd "$L/bin/clang" "$L/bin/ld.lld" | awk '/not found/ { print $1 }' | sort -u | tr '\n' ' ')
[ -z "$absent" ] || die "the unpacked clang needs system libraries that are not installed: $absent"
"$L/bin/clang" --version | head -1

# --- 3. Development headers for the desktop app ----------------------------------------------
say "Fetching the desktop development headers"
apt-get download \
    libwayland-dev libxkbcommon-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev \
    libxcb1-dev libxcb-randr0-dev libxcb-render0-dev libdbus-1-dev libpng-dev libbrotli-dev >/dev/null ||
    die "apt could not fetch the development packages. Try \`sudo apt update\`"
for deb in *.deb; do dpkg -x "$deb" "$PREFIX/sysroot"; done
cd "$PREFIX"
rm -rf "$PREFIX/debs"
mkdir -p "$L/include"
cp -a "$PREFIX/sysroot/usr/include/." "$L/include/"
# D-Bus keeps one header beside its library instead of under include/.
find "$PREFIX/sysroot/usr/lib" -name dbus-arch-deps.h -exec cp {} "$L/include/dbus-1.0/dbus/" \;
[ -f "$L/include/dbus-1.0/dbus/dbus-arch-deps.h" ] || die "dbus-arch-deps.h was not in libdbus-1-dev"
rm -rf "$PREFIX/sysroot"

# --- wgpu-native -----------------------------------------------------------------------------
say "Fetching wgpu-native v29"
mkdir -p "$PREFIX/wgpu"
curl -fsSL -o "$PREFIX/wgpu/wgpu.zip" "$WGPU_URL"
echo "$WGPU_SHA256  $PREFIX/wgpu/wgpu.zip" | sha256sum -c - >/dev/null ||
    die "the wgpu-native download does not match its expected checksum"
unpack_zip "$PREFIX/wgpu/wgpu.zip" "$PREFIX/wgpu"
cp -a "$PREFIX/wgpu/include/webgpu" "$L/include/"
cp "$PREFIX/wgpu/lib/libwgpu_native.so" "$U/"
rm -rf "$PREFIX/wgpu"

# --- link names for the libraries the system already has --------------------------------------
# The app links against the copies every desktop install carries; the linker only needs to find
# them under their plain names, which normally come with the -dev packages.
missing=""
for lib in wayland-client xkbcommon xcb xcb-randr harfbuzz fontconfig freetype dbus-1; do
    real=$(ldconfig -p | awk -v n="lib$lib.so." 'index($1, n) == 1 && /x86-64/ { print $NF; exit }')
    if [ -n "$real" ]; then ln -sfn "$real" "$U/lib$lib.so"; else missing="$missing lib$lib"; fi
done
[ -z "$missing" ] || die "these libraries are not installed on this system:$missing"

# --- the compiler wrapper Blood is pointed at ---------------------------------------------------
# It sits beside the real clang on purpose: for fetched packages such as `ui`, Blood only trusts
# headers under <prefix>/include and <prefix>/lib/clang of the compiler it is given.
cat > "$L/bin/blood-cc" <<'EOF'
#!/bin/sh
# Clang wrapper for Blood native builds, written by scripts/setup-linux.sh.
# ../include holds wgpu-native v29 and the desktop development headers; ../../blood-ui holds the
# libraries to link against.
L=$(cd "$(dirname "$0")/.." && pwd)
U=$(cd "$L/../blood-ui" && pwd)
exec "$L/bin/clang" -DUI_LINUX_HAS_WGPU=1 \
  -isystem "$L/include" \
  -isystem "$L/include/freetype2" \
  -isystem "$L/include/harfbuzz" \
  -isystem "$L/include/dbus-1.0" \
  -L"$U" -Wl,-rpath,"$U" "$@"
EOF
chmod +x "$L/bin/blood-cc"

# --- things only the system can provide -------------------------------------------------------
say "Checking the rest"
warned=0
if ! fc-list 2>/dev/null | grep -q "Noto Sans CJK JP"; then
    echo "!  The font \"Noto Sans CJK JP\" is not installed, so Japanese will show as boxes."
    echo "   sudo apt install fonts-noto-cjk"
    warned=1
fi
if ! ls /usr/share/vulkan/icd.d/*.json >/dev/null 2>&1 && ! ls /etc/vulkan/icd.d/*.json >/dev/null 2>&1; then
    echo "!  No Vulkan driver was found, so the window cannot open."
    echo "   sudo apt install mesa-vulkan-drivers"
    warned=1
fi
[ "$warned" = 1 ] || echo "Font and Vulkan driver: found."

say "Done. Next:"
cat <<EOF
  . ./env.sh
  blood pkg fetch
  blood test
  blood build studio.main -o bin/blood-vn
  bin/blood-vn
EOF
