<!-- Feature request. Suggested title: -->
# [kv] Open a store read-only, so several processes can read it at once

<!-- Checked before writing: no existing issue found for a read-only or shared open
     (searched `KvDb`, `[kv]` in titles, `kv "LOCK" process`, `kv read-only`). Related but different:
     #7505 (closed, Pread vs Mapped read speed), #5762 (snapshot-pinned streaming scans). -->

**Problem**

Found while building an application: a desktop program and a command-line tool both need to *read*
the same store (a dictionary that is written once, at import, and never changed afterwards). The
second process to open it fails with `kv.Error.Locked`, even though neither writes.

Every way of opening a `KvDb` takes the exclusive lock and opens the write-ahead log for writing.
`open_mapped` maps the tables read-only, but it is still a writer's handle. This is what
`pkg/kv/README.md` describes ("One `KvDb` owns a directory", "`open`/`open_with` take exclusive
`LOCK`", "one writer per directory"), so this is a request, not a bug report. The README says
nothing about readers.

Reproduction (Blood 0.0.25, Linux x86_64; the same result with `pkg/kv` at `dev` d91143d1 built by
the 0.0.25 compiler):

```sh
blood new repro && cd repro
blood pkg add kv --caps Fs
# main.blood as below
blood build repro.main -o repro
./repro init /tmp/kv-ro
./repro read /tmp/kv-ro 1500 A & sleep 0.3; ./repro read /tmp/kv-ro 0 B; wait
```

```blood
namespace repro

// repro init DIR         create a store with one key, flush it to a table file, close
// repro read DIR MS WHO  open it only to read (open_mapped), get the key, wait MS milliseconds, close

fn init(dir: str) needs { std.sys.Fs } fails { kv.Error } {
    let db = kv.KvDb.open(dir)?
    let wrote = try { db.put(b"apple", b"red")?; db.flush()? }
    db.close()?
    wrote?
}

fn read(dir: str, wait: u64) -> Option<Vec<u8>> needs { std.sys.Fs, std.sys.Clock, std.sys.Stdio } fails { kv.Error } {
    let db = kv.KvDb.open_mapped(dir, kv.Config {})?
    let value = try db.get(b"apple")
    if wait > 0 {
        std.sys.Stdio.eprintln("  (holding the store open for ${wait} ms)")
        std.time.sleep(std.time.millis(wait.to_i64()))
    }
    db.close()?
    value?
}

pub fn main() fails { std.sys.IoError, std.Malformed, std.Overflow } {
    provide { std.sys.Host } {
        let a = std.os.args()
        if a[0] == "init" {
            let line = try { init(a[1])?; "init: wrote 1 key and flushed\n" } catch { e => "init failed: kv.Error.$e\n" }
            std.sys.Stdio.write_out(line)?
            return
        }
        let wait: u64 = if a.len() > 2 { std.num.parse_u64(a[2])? } else { 0 }
        let who = if a.len() > 3 { a[3].clone() } else { "reader" }
        let line = try {
            let got = read(a[1], wait)?
            if got is .Some(v) { "${who}: apple = ${std.text.from_utf8(v)?}\n" } else { "${who}: apple not found\n" }
        } catch {
            kv.Error.Locked => "${who}: open_mapped failed: kv.Error.Locked\n",
            kv.Error.Io => "${who}: open_mapped failed: kv.Error.Io\n",
            _ => "${who}: open_mapped failed with another error\n",
        }
        std.sys.Stdio.write_out(line)?
    }
}
```

Output:

```
init: wrote 1 key and flushed
  (holding the store open for 1500 ms)
B: open_mapped failed: kv.Error.Locked
A: apple = red
```

What one such "read" does to the directory, from `strace` (paths shortened to `DIR`):

```
openat(AT_FDCWD, "DIR/LOCK", O_RDWR|O_NOFOLLOW|O_CLOEXEC) = 3
flock(3, LOCK_EX|LOCK_NB)               = 0
openat(AT_FDCWD, "DIR/CURRENT", O_RDONLY|O_NONBLOCK|O_NOFOLLOW|O_CLOEXEC) = 4
openat(AT_FDCWD, "DIR/MANIFEST-00000006", O_RDONLY|O_NONBLOCK|O_NOFOLLOW|O_CLOEXEC) = 4
openat(AT_FDCWD, "DIR/sst-00000004.sst", O_RDONLY|O_NONBLOCK|O_NOFOLLOW|O_CLOEXEC) = 4
mmap(NULL, 1289, PROT_READ, MAP_PRIVATE, 4, 0) = 0x7ddb38189000
openat(AT_FDCWD, "DIR/wal-00000005.log", O_RDONLY|O_NONBLOCK|O_NOFOLLOW|O_CLOEXEC) = 4
openat(AT_FDCWD, "DIR", O_RDONLY|O_CLOEXEC|O_DIRECTORY) = 4
fsync(4)                                = 0
openat(AT_FDCWD, "DIR/wal-00000005.log", O_RDWR|O_NOFOLLOW|O_CLOEXEC) = 4
```

Nothing is written on a clean store (file sizes and modification times are unchanged afterwards),
but the open needs write permission: with the store's files made read-only (`chmod -R a-w DIR`)
the same `read` prints `open_mapped failed: kv.Error.Io`. So a store on read-only media, or one
owned by another user, cannot be opened at all.

Where this comes from in the source (v0.0.25): `KvDb.open_with` and `KvDb.open_mapped` both start
with `lock_manifest` (`pkg/kv/db.blood:332-336`, `:590-594`), which calls `lock_dir_acquire`
(`db.blood:261`; `Locked` is raised at `pkg/kv/db/open.blood:16`), and both end in `KvDbTail.load`,
which syncs the directory and opens the log writer (`db.blood:313-317`).

**Proposed behavior**

A read-only open, for example `kv.KvDb.open_read_only(dir, config)` (or `Config { read_only: true }`):

- takes the `LOCK` shared (`flock(LOCK_SH)` on POSIX), so any number of read-only handles can
  coexist, and a writer's exclusive open fails `Locked` while they exist (and the reverse);
- maps the tables and blobs as `open_mapped` does, replays the log into the memtable without
  opening it for writing, creates nothing and syncs nothing, and works without write permission;
- `put`, `delete`, `write_batch`, `flush`, `compact`, `blob_gc` and `begin` fail with `Error.Usage`.

That keeps "one writer per directory" exactly as it is and adds "or many readers".

**Alternatives**

- What we do today: skip `KvDb` for the read path and read the table files directly with
  `kv.SstReader.open_mapped` (no lock, no log). It works for a store that never changes, but
  `SstReader` is not in the README's API table, the caller has to keep its own list of tables in
  place of the manifest, and its point reads are slower than `KvDb`'s (separate request).
- Copying the store per process, or putting one process in front of it as a server: both are a
  lot of machinery for a read-only lookup table.
- If `SstReader` is the intended answer for read-only data, saying so in the README would settle
  this.
