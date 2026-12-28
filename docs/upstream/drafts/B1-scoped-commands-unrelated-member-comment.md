<!--
Filing note (not part of the text to post).
Do not open a new issue: this is already filed twice.
  #9515  "[compiler] Allow `blood check` and `blood test` to scope loading to a target package and its
          transitive dependencies in a workspace" (open, filed against 0.0.25): the same request as ours.
  #5673  "[drive] blood build fails on a syntax error in an unrelated workspace member (unlike check/test)"
          (open, in progress); a comment there adds `lint`.
  #1578 / PR #1768 (merged before 0.0.25) is the existing retry for `check` and `test`.
What is new below, and worth one comment on #9515 (with a link from #5673): the exact matrix on 0.0.25,
the two cases the existing retry does not cover (a non-parse load fault; tests written inline), and the
source lines that decide each. Post as a comment, not as an issue.
-->

Some measurements on 0.0.25 that may help scope this (and #5673). Found while building an application with several people editing different members at once.

**Version**
blood 0.0.25 (store vintage #e480e909). `dev` read at `d91143d1`, not run.

**Platform**
Linux x86_64 (Ubuntu 24.04).

**Minimal reproduction**
The layout from #5673, plus one test:

```sh
mkdir -p ws/a/src ws/b/src && cd ws
printf 'Workspace { members: ["a", "b"] }\n' > workspace.blood
printf 'Package { name: "a", entry: "a.main" }\n' > a/package.blood
printf 'Package { name: "b" }\n' > b/package.blood
printf 'namespace a\npub fn main() {}\npub fn two() -> u64 { 2 }\n' > a/src/a.blood
printf 'namespace a\ntest "two is two" { assert two() == 2 }\n' > a/src/a_tests.blood
```

`a` never mentions `b`. Then `b/src/b.blood` is given one of three faults:

```sh
printf 'namespace b\npub fn broken( { @@@\n' > b/src/b.blood                           # 1. does not parse
printf 'namespace b\npub fn later() -> u64 { not_written_yet() }\n' > b/src/b.blood   # 2. undefined name
printf 'namespace b\npub fn later() -> u64 { "text" }\n' > b/src/b.blood              # 3. type error
```

**Command and result**

| Command | 1. `b` does not parse | 2. `b` calls an undefined name | 3. `b` has a type error |
|---|---|---|---|
| `blood check a` | ok | **refused** | ok |
| `blood test a` (tests in `a_tests.blood`) | ok, 1 passed | **refused** | ok, 1 passed |
| `blood test a/src/a_tests.blood` | ok, 1 passed | **refused** | not run |
| `blood test a` (the same test written inline in `a.blood`, no `a_tests.blood`) | **refused** | not run | not run |
| `blood test a.two`, `blood test 'two is two'` | **refused** | not run | not run |
| `blood lint a` | **refused** | **refused** | runs |
| `blood build a.main -o out` | **refused** | **refused** | ok |
| `blood run a.main` | **refused** | not run | ok |
| `cd a && blood check` (no operand) | **refused** | not run | not run |
| `cd a && blood check .` | ok | not run | not run |

A refusal is always the diagnostic for `b`, for example:

```
$ blood check a
[load] rejected unbound_name: not_written_yet (b/src/b.blood) at b/src/b.blood:2:25
 --> b/src/b.blood:2:25
  |
2 | pub fn later() -> u64 { not_written_yet() }
$ blood test a          # test written inline in a/src/a.blood, b does not parse
query-v2 test scope=workspace
refused request: [load] rejected syntax_error: expected an unescaped identifier (1 to 128 bytes) (b/src/b.blood) at b/src/b.blood:2:16
 --> b/src/b.blood:2:16
  |
2 | pub fn broken( { @@@

listed=0 picked=0 executed=0 passed=0 failed=0 skipped=0 refused=1
```

A `duplicate_definition` in `b` (`pub fn dup()` declared twice) behaves like column 2: `blood check a`, `blood test a`, `blood lint a` and `blood build a.main` are all refused with `[load] rejected duplicate_definition: b.dup ...`.

**Expected vs actual**
- Expected (the request in this issue): a command that names member `a` is not stopped by a fault in a member that `a` does not use.
- Actual: that holds for `check` and for directly selected tests when the other member fails to *parse*, and for every command when it only fails to *type-check*. It does not hold for the commonest half-written state, a call to a function that does not exist yet, or for tests written inline in a source file, which is the layout `blood new` generates (`main.blood` with `test "greets"` in it).

**Cause**
From the 0.0.25 sources:

- `qv2_check_retry` (`compiler/drive/qv2/capture.blood:1043-1054`) enables the retry only for `Command.Check` with path operands, which is why `lint`, `build` and `run` have none (#5673), and why `blood check` with no operand from inside `a/` has none either.
- `qv2_path_selection` (`capture.blood:998-1028`) retries only when every fault is a whole-file parse error: `if !qv2_is_whole_file_parse(f) { return [] }` at line 1007, with the comment "An unbound sibling may also declare a public name the target uses. Without a complete binding for that file, even a suspected cascade must fail closed." So `unbound_name` and `duplicate_definition` in an unrelated member stop everything by design.
- For `test`, `qv2_test_retry` (`compiler/drive/session/edit.blood:381-390`) does enable the retry, and the import succeeds, but `k2_select` (`compiler/drive/test_run/select.blood:362-367`) then gives the original refusal back unless the selection is direct: "A projected checkout can answer only direct path selections. Neither a name lookup nor a reverse walk ... is complete without every member." A path that holds a non-test file with tests in it needs the reverse walk, so inline tests are refused.

One fact that bears on "load only the target and its transitive deps": in 0.0.25 a workspace member can call another member's public functions with no `Dep` between them (`a` calling `b.greet()` passes `blood check` with no `deps` entry). The comment above `qv2_path_selection` says the same: "Manifest edges can prove a target is blocked, but their absence says nothing about callers: any member can use a public namespace". Scoping by `deps` would therefore need manifest edges between members to become required first, or the loader to fall back to the current behaviour when the target fails to bind without the files it left out, which is what the existing retry already does for parse errors.

**Possible first step**
Treat a file whose only faults are `unbound_name` the way a file that does not parse is treated now: leave it out, retry, and keep the original refusal if the target then fails to bind. That reuses `qv2_import_checkout`'s existing second attempt and would cover the half-written-sibling case for `check` and directly selected tests without a design change. Not implemented or tested by us.

`dev` at `d91143d1` (read, not run): `qv2_check_retry`, `qv2_path_selection` and `qv2_test_retry` are unchanged.
