<!--
Filing note (not part of the text to post).
Do not open a new issue: this is already filed.
  #5959  "[ui] Linux wgpu-native BLOOD_CC wrapper in pkg/ui/README.md is rejected for external .Blood
          consumers" (open; another user confirmed it on 0.0.25). This is our claim exactly.
  Same rule, other locations: #5432 (wrapper around a non-default LLVM prefix), #2922 (Homebrew on
  Linux), #1775 (NixOS), #10443 (Debian cross headers and a `--sysroot` wrapper). Open PR #4675 would
  ask Clang for its header directories.
  #10683 also contains the words "outside its package" but is about `unloaded:` paths. Unrelated.
What is new below and not in #5959: a layout that works today without root, the reason the README's own
check passes, and the exact list of what is trusted on Linux. Post as a comment on #5959.
In the output, $W is the working directory, $LLVM the Clang prefix, $LIBS a folder of library link
names and <hash> the package hash; nothing else was changed.
-->

Confirming on 0.0.25, Linux x86_64 (Ubuntu 24.04, clang 20.1.2), with two things that may help until #4675 or a design decision lands: a layout that works today without root, and why the README's own check does not catch this. Found while building an application.

**Minimal reproduction**
A downstream project made exactly as the README says ("A first app" for `main.blood`, "Add it to a project" for the manifest):

```blood
Package {
    name: "counter"
    entry: "counter.main"
    deps: [
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
    ]
}
```

`blood pkg lock`, then `blood build counter.main -o counter-out` with four wrappers that differ only in where the headers and the wrapper itself are. `$W/tc` is a directory shaped like a compiler prefix: `$W/tc/bin/` holds the wrappers, `$W/tc/include/` the desktop development headers, `$W/tc/lib/clang` Clang's own headers.

| Wrapper | Where it is saved | Where `webgpu/webgpu.h` is, and the flag | Result |
|---|---|---|---|
| t0 | `$W/tc/bin/cc-t0` | `$W/tc/include/wgpu-native/`, `-isystem` | **builds** |
| t1 (the README's) | `$W/tc/bin/cc-t1` | `$W/wgpu-native/include/`, `-I"$prefix/include"` | refused |
| t2 | `$W/tc/bin/cc-t2` | `$W/wgpu-native/include/`, `-isystem "$prefix/include"` | refused |
| t3 (t0's flags) | `$W/wgpu-cc`, not in a `bin/` beside the headers | `$W/tc/include/wgpu-native/`, `-isystem` | refused, on Clang's own header |

The README wrapper, as run (t1):

```sh
#!/bin/sh
P="$W/tc"
prefix="$W/wgpu-native"
exec "$LLVM/bin/clang" -DUI_LINUX_HAS_WGPU=1 -I"$prefix/include" -L"$prefix/lib" -Wl,-rpath,"$prefix/lib" \
  -isystem "$P/include" -isystem "$P/include/freetype2" -isystem "$P/include/harfbuzz" -isystem "$P/include/dbus-1.0" \
  -L"$LIBS" "$@"
```

(`$LIBS` holds link names for the desktop libraries; the second line is only there because this machine has no system development packages.)

**Command and output**

```
$ BLOOD_CC=$W/tc/bin/cc-t0 blood build counter.main -o counter-out
ok: built counter.main -> counter-out

$ BLOOD_CC=$W/tc/bin/cc-t1 blood build counter.main -o counter-out
error: native link failed for counter.main -> counter-out
refused external package `ui` ($HOME/.cache/blood/v1/pkgs/<hash>/linux/wayland_stubs.c): `$W/wgpu-native/include/webgpu/webgpu.h` is outside package root `$HOME/.cache/blood/v1/pkgs/<hash>`: errno 1

$ BLOOD_CC=$W/tc/bin/cc-t2 blood build counter.main -o counter-out
error: native link failed for counter.main -> counter-out
refused external package `ui` ($HOME/.cache/blood/v1/pkgs/<hash>/linux/wayland_stubs.c): `$W/wgpu-native/include/webgpu/webgpu.h` is outside package root `$HOME/.cache/blood/v1/pkgs/<hash>`: errno 1

$ BLOOD_CC=$W/wgpu-cc blood build counter.main -o counter-out
error: native link failed for counter.main -> counter-out
refused external package `ui` ($HOME/.cache/blood/v1/pkgs/<hash>/linux/wayland_stubs.c): `$LLVM/lib/clang/20/include/__stddef_header_macro.h` is outside package root `$HOME/.cache/blood/v1/pkgs/<hash>`: errno 1
```

On this machine Clang is not under `/usr` (it is the distribution's clang-20 packages unpacked into a user directory, `$LLVM`), which is why t3 stops on Clang's own header; that part is #5432. With Clang in `/usr/lib/llvm-N` the first refusal for a wrapper saved anywhere would be `webgpu.h`, as in t1.

**A layout that works today, without root**
t0 is accepted because of `np_push_cc_prefix_headers` (`compiler/emit/native/probe/paths.blood:1085-1093`, called at line 1341): when the directory that holds `BLOOD_CC` is named `bin`, its parent is taken as the compiler's prefix, and `<prefix>/include`, `<prefix>/lib/clang` and `<prefix>/lib64/clang` become trusted header roots. The prefix comes from the path given in `BLOOD_CC`, so it is the wrapper's own location that counts, not the real Clang's.

So the README's wrapper is accepted, unchanged, if it is saved inside the wgpu-native prefix it already uses:

```sh
mkdir -p "$HOME/.local/wgpu-native/bin"
# save the README's script as $HOME/.local/wgpu-native/bin/wgpu-clang, then
BLOOD_CC="$HOME/.local/wgpu-native/bin/wgpu-clang" blood build counter.main -o counter
```

because its `-I"$prefix/include"` is then `<prefix>/include` of the compiler as Blood sees it. That exact command was not run here (this machine has no system Clang or system development headers to complete it); what was run is t0 against t1 to t3 above, which differ only in those locations.

**Why the README's check passes**
The README says to test "from the repository root" with `blood build ui.smoke.main`. There `ui` is a workspace member, and the header check is applied only to external packages: `NativeSource.external` comes from `u.is_external` (`compiler/emit/native.blood:526`; flat workspace sources get `external: false` at line 531), and the depfile check runs under `if m.external` (`compiler/emit/native/probe.blood:492-493`). So the documented check cannot fail for this reason, and a downstream project is the first place it does. (Read from source; the repository-root build was not run here.)

**What is trusted on Linux in 0.0.25**
From `np_system_header_roots` (`paths.blood:1263-1352`) and `np_is_system_header_path_for` (`paths.blood:1369-1389`), for a glibc target:

- the package's own root;
- `/usr/include`, `/usr/local/include`, `/usr/lib/linux/uapi`, `/usr/lib/clang`, `/usr/lib64/clang`, `/usr/lib/gcc`, `/usr/lib64/gcc`, `/opt/homebrew/include`;
- anything under `/usr/lib`, `/usr/lib64` or `/usr/local/lib` with an `include` or `include-fixed` path segment;
- `/opt/homebrew/Cellar` and `/usr/local/Cellar` include and framework directories;
- `<prefix>/include`, `<prefix>/lib/clang`, `<prefix>/lib64/clang`, where `<prefix>/bin/` holds the file named by `BLOOD_CC`;
- `<sysroot>/usr/include`, `<sysroot>/usr/local/include`, `<sysroot>/include` for a `--sysroot`/`-isysroot` that Blood itself puts in the compile flags (not one added inside a wrapper).

Not trusted: any directory reached only through `-I` or `-isystem` inside a `BLOOD_CC` wrapper, anything under `$HOME` or `/opt` other than the cases above, and no environment variable adds a root on Linux (`SDKROOT`/`DEVELOPER_DIR` are macOS, `INCLUDE` is Windows, `BLOOD_MUSL_SYSROOT` is musl). None of this is in `pkg/ui/README.md`, `docs/guide/ffi.md`, `docs/guide/packages.md` or `docs/blood-defaults.md`; the only place the rule is written down is the doc comment above `np_system_header_roots`.

**Possible fix for the README, independent of #4675**
In "Linux: install wgpu-native outside the system search paths", say to save the wrapper as `$prefix/bin/wgpu-clang`, state in one sentence that a fetched package may only read headers from its own folder, the system include directories, and `include/` and `lib/clang/` beside the `bin/` that holds `BLOOD_CC`, and replace the check with one run from a downstream project (the "A first app" example), since `ui.smoke.main` from the repository root is not subject to the rule.

`dev` at `d91143d1` (read, not run): the trusted roots are unchanged, and the README now names the wrapper `wgpu-clang` but still saves it outside the prefix and still tests from the repository root.
