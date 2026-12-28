<!-- Feature request (performance). Suggested title: -->
# [kv] `SstReader.get_into` checksums the block on every read; let a caller keep "already verified" as `KvDb` does

<!-- Checked before writing: no existing issue found (search `SstReader OR SstSink OR OpenTable OR SstBuilder`
     returns only #7505, closed, which is about `KvDb.get_into` on Pread tables). Related: #7809 (Bloom filters
     across tables). Depends on whether `SstReader` is meant as public API: it is in the signature index but
     not in the README's API table. -->

**Problem**

Found while building an application that reads immutable table files directly with
`kv.SstReader.open_mapped` (a read-only lookup table shared by several processes, which `KvDb`
cannot open twice). A point read through `SstReader.get_into` costs 3 to 10 times what the same read
costs through `KvDb.get_into` on the same rows, and most of the difference is the block checksum,
which the standalone reader recomputes on every call.

This is how the source describes it, so it is not a bug: `SstReader.get_into` goes through
`sst_get_into_hashed`, documented as "Carries no verified bitset, so every block it reads is
checksummed" (`pkg/kv/sst.blood:453-459`; `:465-471` at `dev` d91143d1). It passes an empty bitset,
and `bit_set` on an empty bitset is a no-op "which keeps every read unverified"
(`pkg/kv/sst/verify.blood:14-20`). `KvDb` keeps one bit per block in `db.verified`
(`pkg/kv/db.blood:73`, `:381`), which is what the README means by "Per-block XXH64 success is
cached ... verified-once covers only `Mapped`/`Mem`". The same call also passes an empty block
index (`sst.blood:449-450`), so the standalone reader searches the on-disk index each time, where
`KvDb` uses the per-table prefix index it builds at open.

Measurement (Blood 0.0.25, Linux x86_64, AMD Ryzen 7 7700X, default `blood build`; one table of
200,000 rows with 12-byte keys and 24-byte values; 1,000,000 random hits a pass in one process,
best of 5 passes; the `KvDb` is opened with `open_mapped` over one flushed table holding the same
rows). Per read:

| Block size | `SstReader.get_into` | `KvDb.get_into` | XXH64 of one block alone |
|---|---|---|---|
| 1 KiB | 266 ns | 80 ns | 52 ns |
| 4 KiB (default) | 379 ns | 82 ns | 193 ns |
| 16 KiB | 944 ns | 93 ns | 754 ns |

Raw output:

```
200000 rows, 1000000 random hits a pass, best of 5 passes; making the key costs 10.6 ns of each figure
block 1024: table 7985384 bytes, 7144 blocks | SstReader.get_into 265.8 ns (1000000 hits) | KvDb.get_into first pass 81.1 ns, later 79.8 ns (1000000 hits) | xxh64 of 1024 bytes 51.7 ns
block 4096: table 7584224 bytes, 1771 blocks | SstReader.get_into 378.8 ns (1000000 hits) | KvDb.get_into first pass 82.5 ns, later 81.8 ns (1000000 hits) | xxh64 of 4096 bytes 193.0 ns
block 16384: table 7492456 bytes, 440 blocks | SstReader.get_into 944.1 ns (1000000 hits) | KvDb.get_into first pass 93.1 ns, later 92.8 ns (1000000 hits) | xxh64 of 16384 bytes 754.0 ns
```

(The same numbers, within 1%, with `pkg/kv` at `dev` d91143d1 built by the 0.0.25 compiler.)
The checksum is about a fifth of the standalone read at 1 KiB, half at 4 KiB and four fifths at
16 KiB. The consequence for a caller is that the block size has to be chosen for the checksum
and not for the data: we write 1 KiB blocks, at about 4% more disk, only because of this.

<details>
<summary>The program (<code>blood new repro</code>, <code>blood pkg add kv --caps Fs</code>, <code>blood build repro.main -o repro && ./repro /tmp/kv-bench</code>)</summary>

```blood
namespace repro

// usage: repro WORKDIR
// One table of 200,000 rows, read three ways with the same 1,000,000 random hits:
//   kv.SstReader.get_into on a mapped table   (checksums the block on every read)
//   kv.KvDb.get_into after KvDb.open_mapped   (checksums a block the first time it is read)
// at block sizes 1 KiB, 4 KiB (the default) and 16 KiB, plus the bare cost of XXH64 over one block.

const ROWS: u64 = 200000
const LOOKUPS: u64 = 1000000
const PASSES: u64 = 5

fn key_into(i: u64, mut k: std.bytes.Bytes) {
    k.clear()
    k.push_str("key-")
    let d: u64 = 10000000
    while d > 0 { k.push_byte(48u8 + ((i / d) % 10).to_u8()); d = d / 10 }
}

fn next(s0: u64) -> u64 {
    let a = s0 ^ (s0 << 13)
    let b = a ^ (a >> 7)
    b ^ (b << 17)
}

fn ns_per(total_ns: u64, n: u64) -> str {
    let x = total_ns * 10 / n
    "${x / 10}.${x % 10}"
}

fn build_table(path: str, block_size: u64) -> u64 needs { std.sys.Fs } fails { kv.Error, std.sys.IoError } {
    let b = kv.SstBuilder.new(kv.SstOptions { block_size })?
    let k = std.bytes.Bytes.new()
    for i in 0..ROWS {
        key_into(i, mut k)
        b.add(k.view_of(), i + 1, kv.ValueKind.Put, b"twenty-four bytes value.")?
    }
    let bytes = b.finish_vec()
    let n = bytes.len()
    std.sys.Fs.write(path, bytes)?
    n
}

fn time_reader(path: str) -> (u64, u64, u32) needs { std.sys.Fs } fails { kv.Error } {
    let r = kv.SstReader.open_mapped(path, kv.VerifyMode.Fast)?
    let blocks = r.meta().block_count
    let timed = try {
        let k = std.bytes.Bytes.new()
        let scratch = std.bytes.Bytes.new()
        let out = std.bytes.Bytes.new()
        let best: u64 = std.u64.MAX
        let hits: u64 = 0
        for _ in 0..PASSES {
            let s: u64 = 0x9e3779b97f4a7c15
            hits = 0
            let t0 = std.perf.now_ns()
            for _ in 0..LOOKUPS {
                s = next(s)
                key_into(s % ROWS, mut k)
                if r.get_into(k.view_of(), kv.MAX_SEQ, mut scratch, mut out)? is kv.LookupHit.Put { .. } { hits += 1 }
            }
            let t = std.perf.now_ns() - t0
            if t < best { best = t }
        }
        (best, hits, blocks)
    }
    r.close()?
    timed?
}

fn make_db(dir: str, block_size: u64) needs { std.sys.Fs } fails { kv.Error } {
    let db = kv.KvDb.open_with(dir, kv.Config { block_size, auto_compact: false, memtable_bytes: 256u64 * 1024u64 * 1024u64, durability: kv.Durability.Async })?
    let wrote = try {
        let k = std.bytes.Bytes.new()
        for i in 0..ROWS {
            key_into(i, mut k)
            db.put(k.view_of(), b"twenty-four bytes value.")?
        }
        db.flush()?
    }
    db.close()?
    wrote?
}

fn time_db(dir: str, block_size: u64) -> (u64, u64, u64) needs { std.sys.Fs } fails { kv.Error } {
    let db = kv.KvDb.open_mapped(dir, kv.Config { block_size, auto_compact: false })?
    let timed = try {
        let k = std.bytes.Bytes.new()
        let out = std.bytes.Bytes.new()
        let best: u64 = std.u64.MAX
        let first: u64 = 0
        let hits: u64 = 0
        for pass in 0..PASSES + 1 {
            let s: u64 = 0x9e3779b97f4a7c15
            hits = 0
            let t0 = std.perf.now_ns()
            for _ in 0..LOOKUPS {
                s = next(s)
                key_into(s % ROWS, mut k)
                if db.get_into(k.view_of(), mut out)? { hits += 1 }
            }
            let t = std.perf.now_ns() - t0
            if pass == 0 { first = t } else if t < best { best = t }
        }
        (first, best, hits)
    }
    db.close()?
    timed?
}

fn time_keys_only() -> u64 {
    let k = std.bytes.Bytes.new()
    let best: u64 = std.u64.MAX
    for _ in 0..PASSES {
        let s: u64 = 0x9e3779b97f4a7c15
        let acc: u64 = 0
        let t0 = std.perf.now_ns()
        for _ in 0..LOOKUPS {
            s = next(s)
            key_into(s % ROWS, mut k)
            acc = acc.wrapping_add(k.view_of()[11].to_u64())
        }
        let t = std.perf.now_ns() - t0
        let _ = acc.black_box()
        if t < best { best = t }
    }
    best
}

fn time_xxh64(len: u64) -> u64 {
    let buf: Vec<u8> = Vec.filled(len, 7u8)
    let best: u64 = std.u64.MAX
    for _ in 0..PASSES {
        let acc: u64 = 0
        let t0 = std.perf.now_ns()
        for i in 0..LOOKUPS { acc = acc ^ std.hash.xxh64(buf, i) }
        let t = std.perf.now_ns() - t0
        let _ = acc.black_box()
        if t < best { best = t }
    }
    best
}

pub fn main() fails { std.sys.IoError, kv.Error } {
    provide { std.sys.Host } {
        let a = std.os.args()
        let work = a[0]
        std.sys.Fs.make_dir_all(work)?
        let keys = time_keys_only()
        std.sys.Stdio.write_out("${ROWS} rows, ${LOOKUPS} random hits a pass, best of ${PASSES} passes; making the key costs ${ns_per(keys, LOOKUPS)} ns of each figure\n")?
        for bs in [1024u64, 4096u64, 16384u64] {
            let path = "${work}/t-${bs}.sst"
            let size = build_table(path, bs)?
            let (best, hits, blocks) = time_reader(path)?
            let dir = "${work}/db-${bs}"
            make_db(dir, bs)?
            let (first, warm, db_hits) = time_db(dir, bs)?
            let x = time_xxh64(bs)
            std.sys.Stdio.write_out("block ${bs}: table ${size} bytes, ${blocks} blocks | SstReader.get_into ${ns_per(best, LOOKUPS)} ns (${hits} hits) | KvDb.get_into first pass ${ns_per(first, LOOKUPS)} ns, later ${ns_per(warm, LOOKUPS)} ns (${db_hits} hits) | xxh64 of ${bs} bytes ${ns_per(x, LOOKUPS)} ns\n")?
        }
    }
}
```

</details>

**Proposed behavior**

Let the caller of `SstReader` hold the "verified" memory, since the reader is borrowed immutably
and may be shared. One shape that needs no interior mutability:

```blood
let seen = kv.SstVerified.for_reader(reader)      // one bit per block, all clear
let hit = reader.get_into_verified(key, kv.MAX_SEQ, mut seen, mut scratch, mut out)?
```

with the same rule the engine uses: a block of a `Mapped` or `Mem` table is hashed the first time
it is read and never again while the reader stays open; a `Pread` block is hashed on every read.
The existing `get_into` keeps its meaning (always checks). Building the per-table prefix index at
open, as `KvDb` does for its tables, would close most of the rest of the gap.

**Alternatives**

- `SstReader.open_mapped(path, .Full)` followed by a `get_into` that trusts the mapping: simpler,
  but it makes opening a large table expensive, and a process that reads three keys pays for the
  whole file.
- Smaller blocks, which is what we do today.
- A read-only `KvDb` open that several processes can share (separate request) would remove our
  need for `SstReader` altogether; if `SstReader` is not meant to be public API, that is the
  better fix and this request can be closed.
