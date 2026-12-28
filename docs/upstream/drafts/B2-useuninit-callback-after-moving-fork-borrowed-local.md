<!--
Filing note (not part of the text to post).
This belongs to an existing family of open reports: #8017 (move after a closure read the value, then a
callback parameter is called; no fork), #569 (callback parameter after a loop of forks; PR #723 in
review) and merged PR #1689 (isolated callback parameters). None of them has this exact shape.
Suggested route: post it as a comment on #8017 and link #569/#723, as one more regression case.
If a separate issue is preferred, the text below already follows the compiler-bug template.
Title if filed separately:
[compiler] A callback parameter called after moving a local that a `fork` borrowed is refused with `UseUninit`, although `blood check` passes
-->

**Version**
blood 0.0.25 (store vintage #e480e909). Not run on `dev`; see "Status on dev" below.

**Platform**
Linux x86_64 (Ubuntu 24.04), Ubuntu clang 20.1.2.

**Minimal reproduction**
Found while building an application. `blood new repro`, then `main.blood`:

```blood
namespace repro

/// `f` is an ordinary callback parameter. It has nothing to do with `data`.
pub fn run(f: (u64) -> bool) -> bool needs { std.tasks.Tasks } {
    let data: Vec<u64> = [1, 2, 3]
    scope {
        let w = fork { data.len() }   // the forked task borrows `data`
        let _ = w.join_ok()
    }
    let gone = move data              // after the scope, `data` is moved
    f(gone.len())                     // line 11: lowering refuses this call
}

pub fn main() -> u8 {
    provide { std.tasks.PoolTasks } {
        let ok = run() { n => n == 3 }
        if ok { 0 } else { 1 }
    }
}

test "callback after moving what a fork borrowed" {
    provide { std.tasks.PoolTasks } {
        assert run() { n => n == 3 }
    }
}
```

**Command**
```sh
blood check
blood lint
blood test
blood build repro.main -o repro
```

**Expected vs actual**
- Expected: the program builds and exits 0. The task is joined and the scope has ended before `data` is moved, and `f` never sees `data`.
- Actual: `check` and `lint` accept it; `test`, `build`, `build --dev`, `run` and `test --engine vm` refuse it at lowering.

```
$ blood check
ok: check
$ blood lint
ok: 0 lint findings
$ blood test
query-v2 test scope=workspace
repro.callback after moving what a fork borrowed (depth 0, Direct) unprepared
refused repro.callback after moving what a fork borrowed: [lower] unsupported ownership: BIR ownership rule UseUninit: reading from an uninitialized or already-moved slot (repro:repro.run) at main.blood:11:5 (expr 18)
  --> main.blood:11:5
   |
11 |     f(gone.len())                     // line 11: lowering refuses this call
listed=0 picked=1 executed=0 passed=0 failed=0 skipped=0 refused=1
$ blood build repro.main -o repro
[lower] unsupported ownership: BIR ownership rule UseUninit: reading from an uninitialized or already-moved slot (repro:repro.run) at main.blood:11:5 (expr 18)
  --> main.blood:11:5
   |
11 |     f(gone.len())                     // line 11: lowering refuses this call
error: 1 definition(s) refused
```

Each of these changes, alone, makes it build and pass (all run on 0.0.25):

| Change | Result |
|---|---|
| Call `f` before `let gone = move data` | builds, exits 0 |
| Do not move `data` after the scope (let it drop at the end) | builds, passes |
| Move a different local that the fork did not borrow | builds, passes |
| Replace the `scope`/`fork` with an ordinary closure call that reads `data`, `apply() { v => data.len() > v }` | builds, passes |
| Remove the call to `f` (or any use of a callback parameter after the move) | builds |

It does not depend on the value being a `Vec`. The same refusal appears when the fork borrows a linear value that must be consumed after the scope, which is the usual shape of scoped workers sharing state:

```blood
pub fn run(f: (u64) -> bool) -> u64 needs { std.tasks.Tasks } {
    let flag: std.sync.Atomic<bool> = std.sync.Atomic.new(false)
    scope {
        let w = fork { flag.store(true, .Release) }
        w.join_ok()
    }
    let _ = std.sync.Atomic.into_inner(move flag)   // a linear value has to be consumed
    let _ = f(1)                                     // refused: UseUninit
    0
}
```

Also refused with `std.sync.Mutex` + `Mutex.into_inner(move m)` and with `std.sync.Channel` + `Channel.release(move ch)`, and when `f` is not called but passed on (`helper(f)`). A linear value cannot be left unconsumed, so there the "do not move it" way out does not exist.

**Kind**
- Rejected code that should be accepted, or a misleading diagnostic (`blood check` accepts it; lowering refuses it)

**Cause**
Read from the 0.0.25 sources, not confirmed by a debugger.

- The refusal comes from the BIR ownership verifier, `compiler/prove/verify_bir_own.blood` (`OwnRule.UseUninit`), not from the front-end ownership check, which is why `blood check` passes.
- `vb_cap_map_with_defs` (`compiler/prove/bir/effects.blood:964`) collects every `MakeStackFn` by-place capture in the function, here the fork closure's capture of `data`. A callable whose origin is unknown is treated as possibly touching all of them.
- `CaptureFlow.solve_param_seed` (`compiler/prove/bir/effects.blood:932-962`, from #1689) is what normally proves that a bare incoming callback parameter cannot be one of this activation's stack closures. Its doc comment lists when the proof bails: "no relay through a call, non-local store, indirect write, ...". With an ordinary closure passed to a local function the proof holds (the fourth row of the table). With `fork` it apparently bails, so `f` stays "unknown" and calling it counts as a use of the captured slot `data`, which is `Uninit` after `move data`.
- `compiler/own/plan/s2_analysis.blood:709-714` and `s2_prune.blood:759-775` describe the same hazard for scope-end drops and prune them so that "an opaque callable invoked after a stack-captured local's `Op.ScopeEnd` never trips `OwnRule.UseUninit`". An explicit `move` written by the user cannot be pruned, so this case is left over.

The forked closure's lifetime ended at the end of the `scope` block, before the move. A capture of a closure that can no longer run should not count as touched by later calls.

**Status on dev**
Read, not run. At `d91143d1` the fork lowering has changed (`BirOp.Fork`, `compiler/prove/bir/fork.blood`), while `vb_cap_map_with_defs` and `solve_param_seed` themselves are unchanged (`effects.blood` differs by one unrelated line), so it may or may not still reproduce there. The reproductions in #569 and #8017 both still fail on 0.0.25. PR #723 describes marking a capture "broken" when its root is moved at or after `MakeStackFn`; it is not obvious from its description that it accepts this program, so it may be worth adding as a test case there.

**Workaround**
Both run on 0.0.25: call the callback before moving or consuming anything a fork borrowed, or put the `scope { .. fork .. }` block in a function of its own that borrows the value (`work(data)`), so the caller holds no fork closure.
