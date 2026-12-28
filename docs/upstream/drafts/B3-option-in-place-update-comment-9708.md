<!--
Filing note (not part of the text to post).
Do not open a new issue: the language proposal is already filed as
  #9708  "[std/lang] Support in-place mutation in Map (get_mut / entry) and mut pattern bindings"
         (open, labelled needs-decision; filed against 0.0.25). It asks for
         `if state.cache is .Some(mut c) { c.update(item) }`.
What it does not mention is a library-only route for `Option`, which needs no language decision.
Post the text below as a comment on #9708.
-->

A data point for the `Option` half of this, from building an application on 0.0.25 (Linux x86_64): the take-and-put-back pattern was needed six times in one package of about 1,600 lines.

What was tried on 0.0.25, on `struct Holder { job: Option<Job> }`:

| Form | Result |
|---|---|
| `if h.job is .Some(v) { v.tries = 5 }` | `cannot_mutate_immutable_borrow: pattern binding in is holds a copy of the scrutinee ...` |
| `if h.job is .Some(mut v) { .. }` | `syntax_error: pattern bindings cannot be marked mut ...` |
| `match mut h.job { .. }`, `if mut h.job is .Some(v)` | `syntax_error: mut can't start this expression ...` |
| `match h.job { .Some(v) => v.tries = 5 .. }` | `cannot_mutate_immutable_borrow` |
| `for v in mut h.job { .. }` | `type_mismatch: ... for x in mut xs walks a Vec, an array or a slice` |
| `h.job?.tries = 5` | `invalid_place` |
| `if h.job is .Some(v) { bump(mut v) }` | `cannot_mutate_immutable_borrow` |
| `match move h.job { .Some(v) => { v.tries = 5; h.job = .Some(v) } .None => { h.job = .None } }` | works |
| `if h.job.take() is .Some(v) { v.tries = 5; h.job = .Some(v) }` | works |

So the two forms the diagnostics recommend are the only ones, and both are three lines for a one-field change. The messages are clear about that; this is about the amount of code, not about a wrong diagnostic.

`std` already has the closure form for the other containers: `Map.modify(k) { mut v => .. } -> bool`, `Arena.update(id) { mut v => .. }`, `SlotMap.update(key) { mut v => .. }`. `Option` has `take`, `map`, `and_then`, `filter`, `get`, `unwrap_or`, `ok_or`, and nothing that takes `(mut T)`. The same method for `Option` can be written today with no compiler change; this compiles and its test passes on 0.0.25:

```blood
/// In the style of `std.Map.modify`: runs `f` on the payload in place. True when there was one.
pub fn modify<T: std.Storable>(mut o: Option<T>, f: (mut T) -> ()) -> bool {
    if o.take() is .Some(v) {
        f(mut v)
        o = .Some(v)
        return true
    }
    false
}

test "modify changes the payload in place" {
    let h = Holder { job: .Some(Job { name: "a" }) }
    assert modify(mut h.job) { mut j => j.tries = 5 }
    assert (h.job ?? Job {}).tries == 5
}
```

As `std.Option.modify` (with `fails E` forwarded, as `Map.modify` does) the call site becomes `h.job.modify { mut j => j.tries = 5 }`. That would cover the `Option` case in this issue while `is .Some(mut v)` waits for a decision. Not checked: a linear `T`, where `take` leaves `.None` behind if `f` fails, and whether `T: std.Storable` (required by `Option.take`) is too narrow a bound for `std`.

`dev` at `d91143d1` (read, not run): `std/option.blood` and `std/option_ops.blood` have gained `Option.cloned` only.
