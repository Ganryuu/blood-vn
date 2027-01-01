#!/bin/sh
# From any directory, using sh on Linux/macOS or Git Bash on Windows.
set -eu
cd "$(dirname "$0")/.."
version=$(awk -F '"' '/^[[:space:]]*toolchain:/ {print $2}' workspace.blood)
base="https://raw.githubusercontent.com/anomalyco/blood/v$version/tools/install"
name=blood-vn
fail() { printf 'setup: %s\n' "$*" >&2; exit 1; }
fetch_installer() {
    temp=$(mktemp -d)
    trap 'rm -rf "$temp"' EXIT
    curl -fsSL "$base/install.$1" -o "$temp/install.$1"
    if command -v sha256sum >/dev/null; then hash=sha256sum; else hash='shasum -a 256'; fi
    printf '%s  %s\n' "$2" "$temp/install.$1" | $hash -c - || fail 'Blood installer checksum mismatch'
}
. ./env.sh
case "$(uname -s)" in
    Linux)
        if [ ! -x "$BLOOD_VN_LLVM/bin/blood-cc" ] && [ -z "${BLOOD_CC:-}" ]; then
            sh scripts/setup-linux.sh
            . ./env.sh
        fi
        ;;
    Darwin)
        xcode-select -p >/dev/null || fail 'Install the Xcode Command Line Tools: xcode-select --install'
        if ! command -v blood >/dev/null; then
            fetch_installer sh 274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3
            sh "$temp/install.sh" --version "$version"
        fi
        ;;
    MINGW*|MSYS*)
        name=blood-vn.exe
        export PATH="$(cygpath -u "$LOCALAPPDATA")/Programs/Blood/bin:$PATH"
        if ! command -v blood >/dev/null; then
            fetch_installer ps1 d9d321a1b85fa34f6dd2ba8ebcf2ab4229d657381c043e84cebd7d6b281574df
            powershell.exe -NoProfile -File "$(cygpath -w "$temp/install.ps1")" -Version "$version"
        fi
        if ! command -v mpv >/dev/null && ! command -v ffplay >/dev/null; then
            echo 'For sound install mpv or ffplay and add it to PATH.' >&2
        fi
        ;;
    *) fail 'Use macOS, Linux or Git Bash on Windows.' ;;
esac
case "$(blood --version)" in
    "blood $version "*) ;;
    *) fail "Install Blood $version and put it first on PATH." ;;
esac
blood pkg fetch --frozen
mkdir -p bin
blood build studio.main --frozen -o "bin/$name"
printf 'Library: bin/%s\nTry the example: bin/%s fixtures/last-sky\n' "$name" "$name"
if [ "$(uname -s)" = Linux ]; then echo 'Add it to your applications: sh scripts/install-launcher.sh'; fi
