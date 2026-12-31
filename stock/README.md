# stock

Finds the pictures and sounds a story asks for among freely licensed ones on the internet, puts
them in the story's folder, and writes down where each came from. Written in
[Blood](https://github.com/anomalyco/blood) for blood-vn. It is a library (namespace `stock`);
the desktop app runs it as `blood-vn --find-assets FOLDER`.

A story's asset says what it wants and how to look for it:

```json
{"id": "bg_hangar", "kind": "background", "path": "assets/bg/hangar.jpg",
 "wanted": "a dark robot hangar at night, wide shot, no people",
 "search": "aircraft hangar night"}
```

`stock.fill` goes through the `background`, `music` and `sound` assets whose file is not there,
and for each one searches, downloads the first file that will do, and fills in `path`, `source`,
`license`, `author` and `title`. The story is saved after every file, so a run that is stopped
keeps what it had, and a `CREDITS.md` is written beside it.

## Where it looks

| For | Service | Needs | What is fetched |
|---|---|---|---|
| Pictures | Wikimedia Commons | nothing | The copy 1920 wide that Commons makes of a picture, never the file itself |
| Sounds, music | Freesound | the reader's key | The preview of a sound, as Ogg Vorbis, else MP3 |
| Both | Openverse | nothing | The file it points to; for a Freesound sound, the same preview |

- Only licences that let a story be changed and passed on are taken: CC0, the public domain,
  CC BY, and for pictures CC BY-SA. Non-commercial and no-derivatives licences are left out.
- A search has to match every word, so three queries are tried: the words given (four at most),
  then without the first, then without the last. `search` is used when the asset has one, else
  the first three plain words of `wanted`.
- A picture must be at least 1920 wide on Commons and wider than 4:3. It is cut to 16:9 around
  its middle, shrunk to at most 1920 by 1080 and saved as a JPEG at quality 86.
- A sound is 0.15 to 15 seconds, a track 15 seconds to 6 minutes. The file is named by what its
  first bytes are, whatever its address ended in, and a web page sent in place of a file is
  passed over.

## Limits found by running it

Measured from one machine on 2026-12-29; these are the services' rules, not ours, and they can
change.

- **Openverse** answers a caller with no key of its own **ten searches a day**
  (`x-ratelimit-limit-anon_search: 10/day`), then HTTP 429 for the rest of the day. It is asked
  last, and is turned off for the run at the first 429, which the reader is told.
- **Wikimedia Commons' search** (`/w/rest.php/v1/search/page`) answered 429 to requests 0.35
  seconds apart and every request 2 seconds apart, so searches there are 2 seconds apart. Its
  older search (`action=query&list=search`) answered "too busy" to every request that day.
- **An address** over 2048 bytes is not sent by the crawler. Twelve long file names, or a few in
  Chinese or Japanese, are more than that, so Commons is asked about them in several requests.
- **Wikimedia's file server** answers 429 with `retry-after: 600` to a caller that fetches
  whole files, and says to use the picture sizes it makes itself. That is why pictures are
  fetched as the 1920 copy, and why Commons is not asked for sounds: a sound has no such copy.
  What its sound search finds is also mostly spoken words recorded for dictionaries.
- **Freesound** allows a key 60 requests a minute and 2,000 a day, and gives a key the previews
  only (the original file needs a signed-in person). Requests to it are 1.1 seconds apart.

## Measured

| Run | Result | Time |
|---|---|---|
| Five backgrounds for a ten-scene N4 story, from descriptions only | 5 of 5, from Commons | 22 s, at an earlier pace of 0.35 s between searches |
| A story with six backgrounds and nine sounds, in the app after it was written | 6 of 6 pictures from Commons; 0 of 9 sounds | about 35 s (141 looks by the window, 0.25 s apart) |
| Three tracks and six sounds for a thirteen-scene N4 story, without a key, on 2026-12-31 | 9 of 9, through Openverse, in 11 searches | 87 s, 60 of them for the three tracks |

The sounds in the second run found nothing because there was no Freesound key and the machine's
ten Openverse searches for the day had been spent while this was being built.

Freesound's own search has not been run against: this was written and tested without a key. Its
requests and the reading of its answers follow its documentation and the Freesound entries
Openverse returns, and are tested against answers in that shape (`stock/find_tests.blood`,
`stock/fill_tests.blood`).

## Use it from Blood

```blood
let out = stock.fill(folder, stock.Sources { freesound_key: key },
    { url, limit => fetch(url, limit) },      // -> stock.Reply { status, body, error }
    { p => show("${p.at} of ${p.of}: ${p.id}") })?
print(out.sentence())                           // "Found 9 of 12 pictures and sounds."
```

The network is the caller's: `fill` is handed a function that fetches one address, so the
package itself holds no network capability and runs against canned answers in its tests. The app
passes `crawl.fetch` with a pause before each request (`studio/gather.blood`).
