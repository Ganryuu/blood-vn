<!-- Compiler / Language Bug template (kind: std/ or pkg/ bug). Suggested title: -->
# [kv] `SstSink.install` returns an `OpenTable` that code outside `pkg/kv` cannot consume, so `SstSink` cannot be used

<!-- Checked before writing: no existing issue mentions SstSink or OpenTable
     (search `SstReader OR SstSink OR OpenTable OR SstBuilder` returns only #7505, which is about read speed). -->

**Version**

`blood 0.0.25 (store vintage #e480e909)`. The same refusal with `pkg/kv` at `dev` d91143d1
(fetched as a `.Git` dependency and checked with the 0.0.25 compiler).

**Platform**

Linux x86_64. No codegen involved: `blood check` refuses the program.

**Minimal reproduction**

`kv.SstSink` is public (`new`, `open`, `add`, `install`, `install_if_entries`, `close`) and is the
only public way to write a table file with bounded memory. The program below streams two rows
and installs the table. The sink itself is closed on every path.

```sh
blood new repro && cd repro
blood pkg add kv --caps Fs
```

```blood
namespace repro

// Streams two rows into one table file with kv.SstSink and installs it in DIR.
pub fn main() fails { std.sys.IoError, kv.Error } {
    provide { std.sys.Host } {
        let a = std.os.args()
        let dir = a[0]
        std.sys.Fs.make_dir_all(dir)?
        let sink = kv.SstSink.new()
        let built: std.Result<(kv.SstFileMeta, kv.OpenTable), kv.Error> = try {
            sink.open(dir, 1u32, kv.SstOptions {}, 4096u64, 2u64, 4u64 * 1024u64 * 1024u64)?
            sink.add(b"apple", 1u64, kv.ValueKind.Put, b"red")?
            sink.add(b"pear", 2u64, kv.ValueKind.Put, b"green")?
            .Ok(sink.install(dir, 1u32, 0u8)?)
        } catch { e => .Err(e) }
        sink.close()
        match built {
            .Ok((meta, table)) => {
                std.sys.Stdio.write_out("installed ${meta.entries} entries, table id ${table.id}\n")?
            }
            .Err(e) => fail e,
        }
    }
}
```

**Command**

```sh
blood check
```

**Expected vs actual**

- Expected: some public way to finish. Either `install` hands back only what an outside caller
  can hold (the `SstFileMeta`), or there is a public function that closes an `OpenTable`.
- Actual:

```
[access] rejected linear_not_consumed: a `linear` value must be consumed exactly once: pass it on to the function that consumes it (`close(move x)`, `send(move x)`), or return it (repro:repro.main) at main.blood:17:9 (expr 74)
  --> main.blood:17:9
   |
17 |         match built {
18 |             .Ok((meta, table)) => {
19 |                 std.sys.Stdio.write_out("installed ${meta.entries} entries, table id ${table.id}\n")?
20 |             }
21 |             .Err(e) => fail e,
22 |         }
 at main.blood:17:9 (expr 74): `table` bound here
  --> main.blood:17:9
   |
17 |         match built {
18 |             .Ok((meta, table)) => {
19 |                 std.sys.Stdio.write_out("installed ${meta.entries} entries, table id ${table.id}\n")?
20 |             }
21 |             .Err(e) => fail e,
22 |         }
error: 1 definition(s) refused
```

The compiler is right. `OpenTable` is a `pub struct` whose `backing` field is a private linear
`TableBacking` (`pkg/kv/config.blood:72-86`, `pkg/kv/backing.blood:17`), and the only code that
closes one is private (`close_all_tables`, `pkg/kv/db/open.blood:43-48`). The three things an
outside caller can try all fail:

| Attempt | Result |
|---|---|
| `let kv.OpenTable { backing, .. } = move table` | `privacy_violation: priv struct pattern is sealed to its own package and namespace` |
| `let _ = move table` | `linear_not_consumed: linear value 'table' must be consumed before scope exit` |
| return it from `main` | not possible; and any caller further up has the same problem |

Source: `SstSink.install` and `install_if_entries` at `pkg/kv/sst/builder.blood:568-585`
(`:582` at `dev` d91143d1, unchanged in shape).

**Kind**

- `std/` or `pkg/` bug

**Notes**

- Inside `pkg/kv` this is fine: flush, compaction and blob GC push the `OpenTable` into the
  database's table list. The problem is only that the type is public and its consumer is not.
- Two ways out, either would do:
  1. make it usable: `pub fn OpenTable.close(move t: OpenTable) needs { std.sys.Fs } fails { Error }`,
     or an `SstSink.finish(mut s, dir, id) -> SstFileMeta` that seals, installs and closes;
  2. make it internal: move `SstSink` (and `OpenTable`) under `kv.internal`, like
     `kv.internal.poison`, so it leaves the public signature index.
- Why it matters outside the package: `kv.SstBuilder` is public and works, but only in memory
  (`finish_vec`). Its streaming mode is private (`sst_builder_streaming`,
  `sst_builder_note_written`, `pkg/kv/sst/builder.blood:149`, `:293`), so a caller that writes
  table files for a read-only data set has to hold each whole table in memory, where `SstSink`
  would bound it.
- Found while building an application that writes table files for a read-only lookup table.
