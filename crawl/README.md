# crawl

A web crawler written in [Blood](https://github.com/anomalyco/blood), for the agents that write
stories for blood-vn. An agent points it at a site and gets back, for every page, what the page
links to, which pictures, sounds and films it carries, and any sign that they are free to use.
It is a library (namespace `crawl`) and a program (`blood-vn-crawl`), in one 2.4 MB file that
needs nothing but libc.

On this machine it crawls a local site of 50,000 pages at 31,000 pages a second over one
connection and 238,000 a second over 256, in 7 to 16 MB of memory. `wget --mirror` takes 8.1
seconds for the same site; this takes 0.24. [The numbers](#measured), and how they were taken,
are below.

## Use it

```sh
. ./env.sh
blood build crawl.main -o bin/blood-vn-crawl

bin/blood-vn-crawl crawl https://commons.wikimedia.org/wiki/Main_Page --max-pages 20 --delay 1000
bin/blood-vn-crawl fetch https://upload.wikimedia.org/wikipedia/commons/a/a9/Example.jpg -o example.jpg
bin/blood-vn-crawl --help
```

`crawl` writes one JSON object per page, one per line, as each page is known. One of them, with
most of its links and media left out and line breaks added:

```json
{"url":"http://127.0.0.1:8930/p/7.html","final_url":"http://127.0.0.1:8930/p/7.html","status":200,
 "content_type":"text/html; charset=utf-8","bytes":1440,"fetch_ms":0,"depth":4,
 "title":"Page 7 of the test site",
 "links":["http://127.0.0.1:8930/p/8.html","https://creativecommons.org/publicdomain/zero/1.0/"],
 "media":[{"url":"http://127.0.0.1:8930/img/bg-7.jpg","kind":"image","via":"img","alt":"street at dusk 7"},
          {"url":"http://127.0.0.1:8930/audio/theme-7.ogg","kind":"audio","via":"source"}],
 "hints":[{"kind":"rel-license","value":"https://creativecommons.org/publicdomain/zero/1.0/"},
          {"kind":"words","value":"CC0"}]}
```

- `url` is the address as asked for and `final_url` where it was after redirects. A redirect
  that is followed gives one line, not two.
- `status` is 0 and `error` says why when no answer came. `error` also appears when a redirect
  was not followed, or a seed may not be fetched. `truncated` appears when a page was longer
  than `--max-bytes` and was cut there.
- `media[].kind` is `image`, `audio` or `video`; `via` is where it was written: `img`, `srcset`,
  `data-src`, `audio`, `video`, `poster`, `source`, or `a` for a link straight to a file.
- `hints[].kind` is `rel-license` (a link marked `rel="license"`), `cc-link` (a link to
  creativecommons.org) or `words` (licence words in the visible text: "CC0", "public domain",
  "CC BY-SA 4.0", "Creative Commons ...", パブリックドメイン, 著作権フリー, フリー素材, 商用利用).
  A hint is a reason to read the page, not a licence.

A sentence about the whole crawl goes to stderr; `--summary` also ends the output with it as
`{"summary":{..}}`. The exit status is 0 when at least one page was fetched, 1 when none was,
2 when the command line was wrong.

`fetch` downloads one file, whatever it is, follows its redirects, prints the same JSON line and
writes the body to `-o FILE` (readable by its owner only). It writes nothing when the answer is
not a 2xx or is longer than `--max-bytes` (64 MiB unless said).

### It is polite unless told otherwise

| Option | Default | |
|---|---|---|
| `--max-pages N` | 100 | Stop after N pages |
| `--max-depth N` | 3 | Links to follow away from the seeds |
| `--max-bytes N` | 4 MiB | Most of one page that is read |
| `--delay MS` | 250 | Between two requests to one host, which then also gets one at a time |
| `--per-host N` | 2 | Requests at once to one host, when `--delay` is 0 |
| `--concurrency N` | 16 | Requests at once over all hosts |
| `--allow HOST`, `--any-host` | seeds' hosts only | Where links may lead; `.example.com` takes in all of example.com |
| `--timeout MS`, `--connect-timeout MS` | 30000, 10000 | |
| `--no-robots` | obeyed | |
| `--allow-private` | refused | Connect to loopback and private addresses |
| `--threads N` | one per 32 of `--concurrency` | |
| `--user-agent TEXT` | `blood-vn-crawl/0.1` | |

- `robots.txt` is fetched once per site before anything else and obeyed (RFC 9309: the group
  that names `blood-vn-crawl`, else `*`; longest match wins; `*` and `$`; redirects followed five
  deep). A `Crawl-delay` longer than `--delay` wins, up to 30 seconds. A site whose `robots.txt`
  answers 5xx or cannot be reached is left alone.
- The delay is kept per host name, so `http://` and `https://` on one host share it.
- Links whose extension says picture, sound, film, archive or document are reported and not
  fetched. A wiki's page about a file (`/wiki/File:Cat.jpg`) is a page and is fetched.
- Private and loopback addresses are refused unless asked for, so a page on the internet cannot
  send the crawler into the network it runs in. A NAT64 address (`64:ff9b::/96`), which some
  networks give for a host that has only IPv4, is taken as the IPv4 address inside it.

## From Blood

```blood
let config = crawl.Config { seeds: ["https://example.com/"], max_pages: 50 }
let summary = crawl.run(config) { move page =>
    use(page.title, page.media, page.hints)
    true                                   // false stops the crawl
}
let (pages, summary) = crawl.collect(config)                       // or all at once
let file = crawl.fetch("https://example.com/a.ogg", crawl.Config { seeds: [], max_body: 8 << 20 })
```

All three need `{ std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots,
http.HostLookup, std.tasks.Tasks }`: in a `main`, `provide { std.tasks.PoolTasks, http.DnsLookup }`
around the call, as `crawl/main.blood` does. A package that depends on `crawl` grants it its
capabilities on the `Dep` line, as for any package in this workspace that has `caps`.

A key or token that one site gave the caller goes in `Config.headers`, tied to that site:

```blood
let config = crawl.Config {
    seeds: ["https://api.example.org/search?q=robots"]
    headers: [crawl.OriginHeader { origin: "https://api.example.org", name: "Authorization", value: "Bearer $token" }]
}
```

It is sent with requests to that origin (scheme, host and port) and with no other, so a
redirect that leaves the site goes on without it. A value that cannot be a header fails the
request instead of being sent in pieces. The many seeds of one `run` are fetched side by side,
which is how the app reads up on a request: five lookups on four sites took 1.4 seconds
(`scout/README.md`).

The parts are usable alone and touch nothing outside the program:

| File | What is in it |
|---|---|
| `scan.blood` | `scan_into(page, mut scan)`: one pass over page bytes, no tree, no copies; finds are spans into the page |
| `page.blood` | `Extractor.extract(page, url) -> Found`: the scan made into absolute, normalised, deduplicated links, media and hints |
| `url.blood` | `Url.parse`, `Url.join`, `normalize`, `host_of`, `origin_of`: RFC 3986 resolution and one spelling per address |
| `robots.blood` | `Robots.parse(text, agent)`, `Robots.allows(target)` |
| `frontier.blood` | `Frontier`: scope, depth, budget, seen-set, per-host pacing and `robots.txt` state, with the time passed in |
| `crawl.blood`, `shard.blood` | `Config`, `Page`, `Summary`, `run`, `collect`, `fetch`, and the fetching threads |
| `json.blood` | `Page.push_json`, `Summary.push_json` |
| `main.blood` | The `blood-vn-crawl` program |
| `benchsite.blood`, `bench.blood` | The test site's generator and server, and the micro-benchmarks, used under [Measured](#measured) |

## How it works

**No lock while bytes move.** A crawl is a few threads (Blood tasks on `std.tasks.PoolTasks`).
Each owns one `http.ClientReactorCore`: its own poller, timers and pool of kept-alive
connections. The loop is: handle what the reactor reports, visit the frontier once, send the new
requests, sleep in the poller. A response head decides whether the body is worth reading (only
HTML is, unless a body is asked for); a finished body is scanned on the thread that fetched it.

**One lock, once per turn.** The threads share only the frontier. Each turn of a thread's loop
takes its mutex once, to report every page finished that turn, offer their links, and take new
addresses. Offering a page's 13 links costs 0.8 µs.

**Nothing is parsed into a tree.** The scanner jumps from `<` to `<` with `std.bytes.find_byte`,
reads attributes only on the dozen tags that matter and steps over comments, scripts and styles.
Its output is spans, and one `Scan` is reused for every page, so scanning allocates nothing.
Addresses are resolved and normalised straight into one buffer.

**Memory is bounded by what was asked for.** The frontier keeps a 128-bit hash of each address
it has seen, not the address, and a queued page is its path and depth (32 bytes when the path is
short). Nothing is admitted past `max_pages`, so the frontier is at most that long. A body is
read up to `max_body` and no further, and pages leave through a bounded channel, so a slow
reader slows the crawl instead of filling memory.

**Redirects go back through the frontier**, so the address they lead to is checked for scope,
`robots.txt` and repeats like any other, and waits its host's turn. When a seed redirects, the
host it leads to joins the scope.

## Measured

Machine: AMD Ryzen 7 7700X (8 cores, 16 threads), 30 GB, Linux 7.0, Blood 0.0.25, default
`blood build`. It was not idle: other builds ran on it throughout. The load average was 4 to 5
during the runs reported here, and every figure is the median of five. The same runs came out
about 5% higher when it was 3 (on a build that differed by one unused function), and 10 to 40%
lower when it was 7 to 8.

The site: 50,000 generated pages and an index, 73 MB in all, each about 1.4 kB with 13 links, 4
media and a licence line. It is served from memory on 127.0.0.1 by a small server written with
Blood's `http` package, eight threads, 87 MB resident, on the same machine as the crawler.

```sh
blood build crawl.benchsite.main -o bin/blood-vn-crawl-benchsite
bin/blood-vn-crawl-benchsite gen $SITE --pages 50000
bin/blood-vn-crawl-benchsite serve $SITE --port 8930 --threads 8 &

/usr/bin/time -v bin/blood-vn-crawl crawl http://127.0.0.1:8930/ --allow-private \
    --max-pages 1000000 --max-depth 1000000 --delay 0 \
    --per-host $C --concurrency $C --threads $T -o $OUT/out.jsonl
```

Every run fetched all 50,001 pages and `robots.txt`, scanned each page, and wrote 62 MB of JSON
lines to a file. Pages a second and MB a second are the crawler's own summary; wall time and
peak memory are from `/usr/bin/time -v` and include starting the program.

| Connections | Threads | Pages/s | MB/s | Wall | Peak memory |
|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 30,827 | 42.9 | 1.66 s | 7.3 MB |
| 8 | 1 | 50,557 | 70.4 | 1.02 s | 7.7 MB |
| 32 | 1 | 51,178 | 71.2 | 1.01 s | 8.1 MB |
| 64 | 2 | 94,879 | 132.0 | 0.55 s | 8.8 MB |
| 128 | 4 | 166,670 | 232.0 | 0.33 s | 10.7 MB |
| 256 | 8 | 238,100 | 331.4 | 0.24 s | 16.4 MB |
| 512 | 16 | 219,303 | 305.2 | 0.26 s | 23.3 MB |

The same site, same server, with what else is on this machine:

| Tool | What it did | Wall | Per second | Peak memory |
|---|---|---:|---:|---:|
| `wget -q --mirror http://127.0.0.1:8930/` (1.21.4) | crawled it, saving 50,002 files | 8.08 s | 6,188 | 31 MB |
| `curl -s -Z --parallel-max 1 -K urls.txt` (8.5.0) | fetched a given list of the 50,001 URLs to `/dev/null`: no parsing, nothing to discover | 1.99 s | 25,100 | 18 MB |
| `curl -s -Z --parallel-max 64 -K urls.txt` | the same | 1.23 s | 40,700 | 20 MB |
| `curl -s -Z --parallel-max 256 -K urls.txt` | the same | 1.32 s | 37,900 | 31 MB |

Each was run five times, right after the runs above; medians are shown. wget uses one connection
and one thread, so the fair row to set it against is the first: five times faster there, 34
times with 256 connections. curl is given every address in advance and still fetches fewer a
second on its one thread than this crawler does on one thread while finding them.

**Where the time goes.** On one thread a page costs about 22 µs of CPU (1.10 s for 50,002
requests, 8 connections): 13 µs in the program and 9 µs in the kernel's loopback TCP. Of the
13, the code in this package is 4.4 (`blood bench -k bench_ crawl`):

| Step, for one 1.4 kB page | Time |
|---|---:|
| Scan the page into spans | 1.27 µs (1.1 GB/s) |
| Scan, resolve and own 13 links and 4 media | 3.14 µs |
| Resolve one relative link | 44 ns |
| Offer 13 links to the frontier | 0.84 µs |
| Write the JSON line | 0.38 µs |

The rest is `http`'s client building each request and reading each response. With one
connection the crawl waits on each answer, so it is bound by the round trip. With 8 to 32 it is
bound by its one thread. More threads add less each: they meet at the frontier's one lock, and
they share the machine's 16 hardware threads with the server's eight. The server was not the
limit: two crawler processes of four threads each, run at once, fetched about 275,000 pages a
second between them.

**Size.** `bin/blood-vn-crawl` is 2,451,872 bytes, stripped, and links only libc: HTTP/1.1, TLS
1.3, gzip and the crawler are all Blood code inside it. Printing its version takes 2.8 MB.

## Checked

`blood test crawl` runs 96 tests: URL resolution against the examples of RFC 3986 section 5.4,
the scanner (and that it allocates nothing once warm), `robots.txt`, the frontier's rules with
the clock passed in, the JSON, and whole crawls of a small site served on 127.0.0.1 from inside
the test (redirects, a redirect loop, `robots.txt` obeyed, ignored and moved, gzip, depth and
page limits, truncation, stopping, the delay, a dead host, a refused private address, NAT64, `fetch`,
and a header meant for one site going to that site and no other).
None leaves the machine.

Outside the tests, the scanner and URL code were set once, by hand, against an independent
HTML parser and URL joiner from another language's standard library, on the 497 HTML files
under `/usr/share/doc` on this machine (21 MB, from several generators): the links and
pictures found were the same on every page.

On the internet, 20 requests in all: the five runs below and two more, with `--delay 1000`.
The two not shown were one `fetch --no-robots` of example.com's front page, and a run that sent
five requests to one host in 2.1 seconds, because `http` and `https` were then paced apart and
a redirected `robots.txt` was followed at once. Both faults are fixed and tested, and the
fourth run below is that case again, at one request a second:

| What | Result |
|---|---|
| `crawl http://example.com/` | 200, title read, gzip undone |
| `crawl https://example.com/` | 200 over TLS 1.3, `robots.txt` and page on one connection |
| `crawl https://commons.wikimedia.org/wiki/Main_Page --max-pages 3` | 3 pages; 689 links, 42 media and 7 licence hints on the first |
| `crawl http://commons.wikimedia.org/wiki/File:Example.jpg` | followed to `https`, for `robots.txt` too; reported once; the original file listed in `media` |
| `fetch https://upload.wikimedia.org/wikipedia/commons/a/a9/Example.jpg` | 9,022 bytes, a valid JPEG |

Nothing failed. That is three hosts, not the internet: Blood's TLS is pre-alpha and unaudited,
and by `http`'s own account speaks TLS 1.3 only, so a server that offers nothing newer than
TLS 1.2 should come back as an error. That was not tried.

## Limits

- HTTP/1.1 with keep-alive only. `http` has HTTP/2 as a separate socket type that its pooled
  client does not use, so it is not used here.
- Text is taken as UTF-8. A title or `alt` in Shift_JIS or EUC-JP comes out with replacement
  characters; links are not affected. Host names outside ASCII are refused (no punycode).
- Pages are not rendered: links that only a script adds are not seen.
- `nofollow` and `<meta name="robots">` are not read; `robots.txt` is.
- With `--no-robots`, every queued page of a host that is down waits for its own timeout.
- A page past `--max-bytes` that is also compressed cannot be unpacked, and is reported with an
  error instead of a cut body.
- No sampling profiler could be run on this machine (`perf` is locked down), so "where the time
  goes" is from CPU totals and the micro-benchmarks, not from a profile.
