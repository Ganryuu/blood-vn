<!-- NOT a new issue. C9 is already filed as #2093 "[zip] List entries and read one member from a seekable
     source" (open, Backlog, opened 2026-12-23), which describes the per-entry copy made at parse time and
     asks for a read-only interface over a source that supports reads at an offset. It has no measurements.
     This is a comment the owner may add there. The 128 MiB default of `max_inflated_bytes` is documented
     in the README's Limits table and is raised through `zip.Options`, so that half of our note is the
     package working as described; the comment only points out how it interacts with reading one entry
     at a time. -->

Two measurements for this, from importing a dictionary archive (56 JSON files, read one at a time).

1. Opening costs a second copy of the archive. `Archive.from_bytes_with` allocated 14.9 MiB for a
   15.7 MB archive and 76.9 MiB for an 80.7 MB one: every entry's compressed bytes
   (`zip_copy(data[start..entry_end])`, `pkg/zip/zip.blood:242`), while the caller still holds the
   input. Peak resident memory was 32,540 KiB and 159,260 KiB, about twice the archive in both cases.
2. The aggregate budget is charged at open for entries that are never held together. With the
   default `Options` the dictionary is refused before anything is read, although the importer
   inflates one 4 MiB entry at a time:

```
archive: 15710347 bytes (14.9 MiB)
default Options: refused: Error.AggregateTooLarge { used: 133619851, size: 2831712, limit: 134217728 }
max_inflated_bytes raised: 56 entries, 14.9 MiB compressed, 164.2 MiB once inflated
  opening allocated 14.9 MiB in 59 allocations (the input buffer is not counted)
  reading the largest entry (4.0 MiB) returned 4231143 bytes and allocated 4.0 MiB
```

   Raising `max_inflated_bytes` is the documented answer and works. For the reader proposed here,
   a budget on what is inflated per call (which `max_inflate_bytes` already is) fits better than a
   budget on the sum of declared sizes.

A stand-in archive anyone can make (60 entries of 3 MiB of JSON-like text, 180 MiB once inflated)
gives the same picture:

```sh
awk 'function n(m) { x = (x * 48271) % 2147483647; return x % m }
function w() { return sprintf("%06x", n(5000) * 3355) }
BEGIN {
    x = 3
    for (i = 1; i <= 60; i++) {
        f = "term_bank_" i ".json"; size = 0; sep = "["
        while (size < 3 * 1024 * 1024) {
            r = sep "[\"" w() "\",\"" w() "\",\"\"," n(10) ",[\"" w() " " w() " " w() "\"]," n(1000000) ",\"\"]"
            printf "%s", r > f; size += length(r); sep = ","
        }
        printf "]" > f; close(f)
    }
}'
zip -q -6 synthetic.zip term_bank_*.json        # Info-ZIP 3.0
```

```
archive: 80671444 bytes (76.9 MiB)
default Options: refused: Error.AggregateTooLarge { used: 132121869, size: 3145771, limit: 134217728 }
max_inflated_bytes raised: 60 entries, 76.9 MiB compressed, 180.0 MiB once inflated
  opening allocated 76.9 MiB in 63 allocations (the input buffer is not counted)
  reading the largest entry (3.0 MiB) returned 3145787 bytes and allocated 3.0 MiB
```

Blood 0.0.25, Linux x86_64; allocation figures are `std.perf.heap_bytes()` around the call, peak
resident memory is `/usr/bin/time`. `pkg/zip/zip.blood` is unchanged at `dev` d91143d1 (the
changes since 0.0.25 are in `zip/directory.blood`, for trailing zero padding, #3152).
