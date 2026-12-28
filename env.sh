# Source this before running `blood` in this workspace:  . ./env.sh
#
# Blood needs Clang 16+ (19+ for the native UI), and its `ui` package needs wgpu-native v29 and
# the desktop development headers. scripts/setup-linux.sh puts all of that under
# ~/.local/opt/clang-20 without root; `blood-cc` there is the Clang wrapper that adds them.
# Where that folder is absent (a system-wide install, or macOS), Blood finds Clang by itself.
KATARIBE_LLVM="${KATARIBE_TOOLCHAIN:-$HOME/.local/opt/clang-20}/usr/lib/llvm-20"
if [ -x "$KATARIBE_LLVM/bin/blood-cc" ]; then
    export PATH="$HOME/.blood/bin:$KATARIBE_LLVM/bin:$PATH"
    export BLOOD_CC="$KATARIBE_LLVM/bin/blood-cc"
else
    export PATH="$HOME/.blood/bin:$PATH"
fi
