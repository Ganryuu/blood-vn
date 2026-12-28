<!--
Filing note (not part of the text to post).
No existing issue found: searches for "panic unreachable unbound_name hint" and "panic in:title" both
returned 0 results. Related but different: #2651 (closed; `Stdio.println` hint), merged PRs #1219 and
#4287 (name the right `std` operation for a common guess), #5817 (operators from other languages).
Low priority; a small addition to an existing table. New feature request.
Title:
[compiler] `panic("..")`, `unreachable()`, `todo()` and `assert(cond, "msg")` get no hint, although the names for stopping a test with a message exist
-->

**Problem**
Coming from Rust, Go or Zig, the first thing one writes to stop on an impossible case, or to fail a test with an explanation, is `panic("...")`, `unreachable()` or an `assert` with a message. Blood answers most habits like this with a hint that names what to write (`println("hi")` gets "print with `std.sys.Stdio.write_out(\"hi\\n\")?` ...", `"ABC".to_lower()` gets "use `s.lower()` ..."). These get none, so the right names are not found; we concluded for a while that Blood had no way to fail a test with a message. Found while building an application.

Version: blood 0.0.25 (store vintage #e480e909). Platform: Linux x86_64.

`blood new r`, then the body of one function in `main.blood`:

```blood
namespace r

pub fn f(n: u64) -> u64 {
    if n > 3 { panic("boom") }
    n
}
```

`blood check`, with the fourth line replaced in turn:

| Line 4 | Output |
|---|---|
| `if n > 3 { panic("boom") }` | `[load] rejected unbound_name: panic (main.blood) at main.blood:4:16`, no hint |
| `if n > 3 { unreachable() }` | `[load] rejected unbound_name: unreachable ...`, no hint |
| `if n > 3 { todo() }` | `[load] rejected unbound_name: todo ...`, no hint |
| `if n > 3 { unimplemented() }` | `[load] rejected unbound_name: unimplemented ...`, no hint |
| `if n > 3 { std.panic("boom") }` | `[load] rejected unbound_name: std.panic ...`, no hint |
| `if n > 3 { panic!("boom") }` | ``[load] rejected syntax_error: Blood has no macros: `panic` must be a function, or a `@derive` on a type`` |
| `if n > 3 { assert(false, "boom") }` | ``[check] rejected type_mismatch: expected `bool`, found `(bool, str)` `` |
| `if n > 3 { assert false, "boom" }` | `[load] rejected syntax_error: expected a newline or ';'` |
| `if n > 3 { std.process.exit(1) }` (for comparison) | `unbound_name: std.process.exit` with ``hint: end the program with `std.sys.Process.exit(2)` `` |

The `panic!` message is the unlucky one: it says `panic` "must be a function", and writing it as a function gives the bare `unbound_name`.

What exists, all run on 0.0.25:

- In a test, `std.test.fail_msg("n should have been 4, was $n")` stops the test there and prints the text under the failure; `std.test.assert_msg(ok, "label")` and `std.test.assert_eq(label, got, want)` do the same for a condition. `blood guide testing` lists them in one line ("Helpers: ...").
- Outside tests, `assert cond` traps with `blood trap: assertion_failed in r:r.pick at main.blood:34` and a backtrace, with no text of the caller's; an expected failure is a typed `fail E { .. }`.

**Proposed behavior**
Add the missing names to the tables that already do this, `foreign_macro` and the guessed-name match in `compiler/syntax/parse_foreign.blood` (around lines 372-380 and 560-620 in 0.0.25; `dev` at `d91143d1` has no entry for these names either, read not run):

- `panic`, `unreachable`, `todo`, `unimplemented`, `std.panic`, `abort`, and the macro forms `panic!`, `unreachable!`, `todo!`, `unimplemented!`: for example "Blood has no `panic`: for a case that cannot happen write `assert false` (it traps, with the place); for a failure the caller should handle write `fail MyError { .. }`; in a test, `std.test.fail_msg(\"why\")` stops with a message".
- `assert(cond, "msg")` and `assert cond, "msg"`: "`assert` takes only the condition; in a test use `std.test.assert_msg(cond, \"msg\")`".

The wording is a suggestion; the hints were not implemented or tested by us.

**Alternatives**
- An `assert cond, "message"` form, or a `std.trap(msg)` that works outside tests, so that a trap can say why. That is a language or `std` decision and a larger change than a hint.
- A line in `blood guide traps` under "what Blood does not have yet". It helps a reader of the guide, not someone reading a compiler message.
