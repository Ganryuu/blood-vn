<!--
Filing note (not part of the text to post).
Low priority, documentation only. The behaviour is by design and fully described in the doc comment
of `std.sys.Fs.write` (`blood show --docs std.sys.Fs.write`); only the guides are silent.
No existing issue found for the guide note. Related, different: #10024 "Allow syncing AtomicFile
contents without forcing per-file directory sync" (open), #9862 "Skip atomic replacement when generated
file bytes are unchanged" (open).
New feature request (docs).
Title:
[docs] `blood guide std` and `blood guide perf` do not say that `Fs.write` / `write_text` sync to disk on every call
-->

**Problem**
`std.sys.Fs.write` and `std.sys.write_text` are the file-writing calls a newcomer meets first: they are the only ones in `blood guide std` (`write(str,Vec<u8>) std.sys.write_text(str,str)`). Both replace the file atomically *and* flush it and its directory to stable storage. That is a good default and the API doc says so, but neither guide does, and a program that writes many small files is an order of magnitude slower than it needs to be until someone reads the doc comment of `write`. Found while building an application.

Version: blood 0.0.25 (store vintage #e480e909). Platform: Linux x86_64 (Ubuntu 24.04), ext4 on NVMe.

Measured with a program that writes 2,000 files of 200 bytes each way (`blood new fsbench`, the `main.blood` below, `blood build fsbench.main -o fsbench && ./fsbench`; three runs, medians):

| Call | 2,000 files | per file |
|---|---|---|
| `std.sys.Fs.write(path, bytes)` | 1,236 ms | 618 µs |
| `std.sys.write_text(path, text)` | 1,222 ms | 611 µs |
| `std.sys.Fs.write_atomic(path, bytes)` | 88 ms | 44 µs |
| `Fs.open(path, .Truncate)` + `Fs.write_all` + `Fs.close` | 42 ms | 21 µs |

<details><summary>main.blood</summary>

```blood
namespace fsbench

const COUNT: u64 = 2000

priv fn payload() -> Vec<u8> {
    let out: Vec<u8> = []
    for i in 0u64..200 { out.push((65 + i % 26).to_u8()) }
    out
}

priv fn report(label: str, started: u64) needs { std.sys.Clock, std.sys.Stdio } fails { std.sys.IoError } {
    let ns = std.sys.Clock.now() - started
    let total_ms = ns / 1000000
    let each_us = ns / COUNT / 1000
    std.sys.Stdio.write_out("$label: $COUNT files in $total_ms ms ($each_us us per file)\n")?
}

pub fn main() needs { std.sys.Fs, std.sys.Clock, std.sys.Stdio } fails { std.sys.IoError } {
    let dir = "out"
    std.sys.Fs.make_dir_all("$dir/write")?
    std.sys.Fs.make_dir_all("$dir/write_text")?
    std.sys.Fs.make_dir_all("$dir/write_atomic")?
    std.sys.Fs.make_dir_all("$dir/open_write_all")?
    let bytes = payload()
    let text = std.text.from_utf8(bytes.clone()) catch { _ => "" }

    let t0 = std.sys.Clock.now()
    for i in 0..COUNT { std.sys.Fs.write("$dir/write/$i.txt", bytes.clone())? }
    report("Fs.write            ", t0)?

    let t1 = std.sys.Clock.now()
    for i in 0..COUNT { std.sys.write_text("$dir/write_text/$i.txt", text)? }
    report("std.sys.write_text  ", t1)?

    let t2 = std.sys.Clock.now()
    for i in 0..COUNT { std.sys.Fs.write_atomic("$dir/write_atomic/$i.txt", bytes)? }
    report("Fs.write_atomic     ", t2)?

    let t3 = std.sys.Clock.now()
    for i in 0..COUNT {
        let fd = std.sys.Fs.open("$dir/open_write_all/$i.txt", .Truncate)?
        let wrote = try std.sys.Fs.write_all(fd, bytes)
        std.sys.Fs.close(move fd)?
        wrote?
    }
    report("open + write_all    ", t3)?
}
```

</details>

`strace -c` on the same run counts 8,000 `fsync` calls for the 4,000 files written by the first two rows (the file, then its directory) and none for the other two. On a slower disk the gap is larger.

Where it is documented today: the doc comment of `Fs.write` in `std/sys/fs.blood:133-143` ("flushes file data to stable storage (`fsync` or its platform equivalent), atomically renames it over `path`, and syncs the parent directory ... `write_atomic` ... omits `fsync`"). Where it is not: `blood guide std` (`compiler/drive/cli_guide.blood:129`), `blood guide perf` ("Files and sockets" mentions `std.os.SyncMode` but not which calls sync), `blood guide traps`. Unchanged on `dev` at `d91143d1` (read, not run).

A second difference that is easy to miss, also in those doc comments: a new file from `Fs.write` or `write_text` gets mode `0600`, one from `write_atomic` gets `0644`, both less the umask (`stat` on the benchmark's output shows `600` and `644` with umask `0002`).

**Proposed behavior**
Two short additions:

- `blood guide std`, the `std.sys.Fs` line: `write(str,Vec<u8>)` → `write(str,Vec<u8>) (atomic + fsync; write_atomic(str,[u8]) skips the fsync)`.
- `blood guide perf`, "Files and sockets": one bullet, for example "`std.sys.Fs.write` and `std.sys.write_text` sync the file and its directory on every call (about 0.6 ms each on NVMe). For many small files that need not survive a power cut, use `Fs.write_atomic` (atomic rename, no sync) or `Fs.open` + `Fs.write_all`; `Fs.write_durable` picks the `SyncMode`."

**Alternatives**
- Leave it to `blood show --docs std.sys.Fs.write`, which is complete. The cost is that the slow path is the documented default and looks like the only one.
- A lint or `blood profile` finding for `Fs.write` in a loop. More work, and the default is defensible.
