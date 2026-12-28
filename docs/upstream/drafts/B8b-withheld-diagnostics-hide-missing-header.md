<!--
Filing note (not part of the text to post).
Closest existing issue: #8827 "[ui] Windows builds fail with Clang 16 and 17, and the error does not
explain why" (open). Same message, different cause (an unsupported `-std=c23`). Its second proposal is
"make the build error identify an unsupported compiler version without exposing the withheld
diagnostics". Nothing found for the missing-header case or for Linux.
Either post this as a new feature request and link #8827, or as a comment on #8827. The text below is
written as a new request.
Title:
[compiler] A missing C header in a fetched package is reported only as "clang failed without a verifiable depfile; compiler diagnostics withheld"
In the output, $W is the working directory and <hash> the package hash; nothing else was changed.
-->

**Problem**
When a fetched package with C sources fails to compile because a development header is not installed, Blood prints neither the header's name nor anything else to act on. Found while building an application on the `ui` package: with one `-dev` package missing, the header had to be found by running Clang by hand on the cached source.

Version: blood 0.0.25 (store vintage #e480e909). Platform: Linux x86_64 (Ubuntu 24.04), Ubuntu clang 20.1.2.

Reproduction: a project that depends on `ui` as `pkg/ui/README.md` describes,

```blood
Package {
    name: "counter"
    entry: "counter.main"
    deps: [
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
    ]
}
```

with the README's "A first app" as `main.blood`, built on a machine where every header `ui` needs is present except `xcb/render.h` (part of `libxcb-render0-dev`; here the file was removed from an otherwise complete header directory):

```
$ blood build counter.main -o counter-out
error: native link failed for counter.main -> counter-out
refused external package `ui` ($HOME/.cache/blood/v1/pkgs/<hash>/linux/shell_linux.c): clang failed without a verifiable depfile; compiler diagnostics withheld to prevent leaking files outside the package root: errno 1
```

With the header back, the same command prints `ok: built counter.main -> counter-out`. Running Clang by hand on the file named in the message, with the same wrapper, shows what was withheld:

```
In file included from $HOME/.cache/blood/v1/pkgs/<hash>/linux/shell_linux.c:18:
$W/tc2/include/xcb/randr.h:17:10: fatal error: 'render.h' file not found
   17 | #include "render.h"
      |          ^~~~~~~~~~
```

What gets in the way: the message says "refused", "depfile" and "leaking files", which reads as a sandbox or cache problem; nothing says that the C compiler simply could not find a header. `errno 1` adds to that impression. #8827 reports the same message hiding a different cause on Windows.

Why it happens, from the 0.0.25 sources: after a failed compile of an external package's source, `np_check_external_depfile_on_error` (`compiler/emit/native/probe/external.blood:1152-1171`) shows Clang's output only if Clang left a depfile whose every entry is inside the package or a trusted header root, "so raw compiler stderr is withheld and cannot leak host-file contents". On a fatal "file not found", Clang writes no depfile at all, so this, the most common failure, always takes the withheld branch (`external.blood:1123-1129`). The rule is reasonable; the result is that the one diagnostic that carries no host-file content is hidden too. Unchanged on `dev` at `d91143d1` (read, not run).

**Proposed behavior**
Keep withholding Clang's output, and add what can be said safely:

1. Name the headers that did not resolve. `clang -M -MG <same flags> file.c` exits 0 when a header is missing and lists it in the dependency output as a bare relative name, while every header that was found is listed with its absolute path. Checked with clang 20.1.2:

   ```
   $ printf '#include <stdio.h>\n#include <xcb/render.h>\n#include "local_missing.h"\nint main(void){return 0;}\n' > t.c
   $ clang -c -MD -MF t.d t.c
   t.c:2:10: fatal error: 'xcb/render.h' file not found
       2 | #include <xcb/render.h>
         |          ^~~~~~~~~~~~~~
   1 error generated.
   $ ls t.d
   ls: cannot access 't.d': No such file or directory
   $ clang -M -MG t.c | tr -d '\\' | tr ' ' '\n' | grep -v '^/' | grep .
   t.o:
   t.c
   xcb/render.h
   local_missing.h
   ```

   Those names are the spellings in `#include` lines, either in the package's own sources, which `package.lock` pins, or in a header under a root that is already trusted (above, `xcb/randr.h` asking for `"render.h"`). Printing a name that was not found shows no file content from the host. The message could then read: ``refused external package `ui` (linux/shell_linux.c): the C compiler could not find the header `render.h`; install the development package that provides it``. This step is a suggestion: the Clang behaviour above was run, the change to Blood was not written or tested.
2. Otherwise say plainly that the C compiler exited with an error and how to see it, for example the exact `clang` command to run by hand, instead of leading with the depfile.
3. Drop `: errno 1` from this message, or say "permission" in words; it is the refusal's own code, not something the system returned.

**Alternatives**
- A `blood doctor`-style check, or a section in `pkg/ui/README.md`, that lists the headers and libraries `ui` needs on Linux and reports which are missing. Useful for `ui`, but every other package with C sources would still fail the same silent way.
- An opt-in flag or environment variable that shows the withheld output for a package the user has already granted `allow_ffi: true`. Simple, but it gives up the protection exactly when something has gone wrong.
- Workaround today: read the path in the message and run `clang -fsyntax-only` on that file by hand with the include directories from the package manifest.
