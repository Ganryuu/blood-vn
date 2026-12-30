# words

The word table of blood-vn: dictionaries in Yomitan's format, lookups, the word under the
cursor with its inflection undone, and the words a reader saves. A library (namespace `words`)
and a command-line program, `blood-vn-words`, that prints JSON.

Three things use it. The app lets a reader click a word in a line of Japanese, shows the
dictionary entries and saves the word. The saved words a reader keeps getting wrong go into the
next story. And an agent writing a story can look a word up before using it.

```sh
. ./env.sh
blood build words.main -o bin/blood-vn-words
blood test words        # 59 tests, no network
blood bench words       # the parts that need no disk
```

No dictionary ships with this repository. Download one in Yomitan's format, such as JMdict for
Yomitan (`JMdict_english.zip` from <https://github.com/yomidevs/jmdict-yomitan/releases>; JMdict
belongs to the Electronic Dictionary Research and Development Group and is licensed CC BY-SA 4.0),
and import it.

## The program

```
blood-vn-words <command> [--data DIR] [--pretty]

import DICT.zip [--replace] [--compress]      install a dictionary (format 3)
       [--block-bytes N] [--shard-bytes N] [--filter-bits N]    table tuning, best left alone
dicts                                         list the installed dictionaries
remove-dict NAME                              remove one, by its name or its title
tags NAME                                     what a dictionary's tags mean
lookup TERM [--limit N]                       entries whose term or reading is TERM
scan "SENTENCE" [--at N] [--at-byte N] [--all] [--limit N]
                                              the word that starts at character N
save WORD [--reading R] [--meaning M] [--sentence S] [--story NAME]
saved [WORD]                                  list the saved words, or show one
looked WORD / missed WORD                     count a lookup or a miss
top N                                         the N words that give the most trouble
forget WORD
export --format json|anki|practise [--top N] [--out FILE]
bench-lookup FILE / bench-scan FILE           measure (see "Measured")
```

Output is JSON on standard output: one line, or indented with `--pretty` or on a terminal.
Exit status 0 is done, 1 could not be done, 2 the command line was wrong; the reason goes to
standard error. Data lives in `--data DIR`, else `$XDG_DATA_HOME/blood-vn/words`, else
`~/.local/share/blood-vn/words`.

```console
$ blood-vn-words import JMdict_english.zip
{"dict":{"name":"jmdict-2026-12-27","title":"JMdict [2026-12-27]", ... "entries":530128,"keys":467387, ...},"zip_bytes":15710347,"seconds":0.93,"rows_per_second":571772}

$ blood-vn-words scan "{町|まち}は{守|まも}られた。" --at 2 --limit 1 --pretty
{
  "text": "町は守られた。",
  "at": 2,
  "byte": 6,
  "hits": [
    {
      "text": "守られた",
      "start": 6,
      "len": 12,
      "chars": 4,
      "base": "守る",
      "chain": ["passive", "past"],
      "more": true,
      "entries": [
        {
          "dict": "JMdict [2026-12-27]",
          "term": "守る",
          "reading": "まもる",
          "tags": "1 v5r vt",
          "rules": "v5",
          "score": 1999800,
          "glossary": ["to protect; to guard; to defend"],
          "sequence": 1327120,
          "term_tags": "⭐ ichi news5k"
        }
      ]
    }
  ]
}

$ blood-vn-words save 約束 --sentence "「必ず帰る」と約束する" --story last-sky
{"word":"約束","reading":"やくそく","meaning":"promise; agreement; arrangement; one's word; contract; pact","sentence":"「必ず帰る」と約束する","story":"last-sky","saved_at":1798460235,"lookups":0,"misses":0,"last_seen":0}

$ blood-vn-words export --format practise --top 3
約束:やくそく:promise; agreement; arrangement; one's word; contract; pact,守る:まもる:to protect; to guard; to defend,怖い:こわい:scary; frightening; eerie; dreadful
```

`scan` removes furigana markup (`{漢字|かんじ}`) first, and `--at` counts characters of what is
left. `save` takes the reading and the meaning from the best dictionary entry when they are not
given. The `practise` export is the list the app's "Words to practise" box and `blood-vn-cli new
--words` read; commas and colons inside a meaning are rewritten so the list still splits.

## The library

```blood
let dict = words.Dict.open(data_dir)?            // linear: close it exactly once
defer dict.close()
let entries = dict.lookup("たかい")?              // Vec<words.Entry>
let best = dict.lookup_top("は", 5)?             // the first five of the same list, cheaper
let hits = dict.scan(line, byte_offset)?         // Vec<words.Hit>, longest match first
let every = dict.words(line)?                    // one hit for each word of the line

let saved = words.Saved.open(data_dir)?          // linear: close it exactly once
defer saved.close()?
let row = saved.save(words.SavedWord { word: "約束", reading: "やくそく", meaning: "promise", saved_at: now })?
let _ = saved.missed("約束", now)?
let hardest = saved.top(10)?
let list = words.to_practise(hardest)            // also to_json, to_anki
```

| | |
|---|---|
| `import_zip(dir, zip_path, ImportOptions) -> DictInfo` | install a dictionary |
| `installed(dir) -> Vec<DictInfo>`, `remove_dict(dir, name) -> bool`, `dict_tags(dir, name) -> Vec<Tag>` | manage them |
| `Dict.open(dir) -> Dict`, `Dict.close(move d)`, `d.dicts()`, `d.is_empty()` | the handle |
| `d.lookup(text) -> Vec<Entry>`, `d.lookup_top(text, limit)` | exact term or reading |
| `d.scan(text, at) -> Vec<Hit>`, `d.scan_with(text, at, limit)`, `d.words(text)` | under the cursor |
| `Saved.open(dir)`, `Saved.try_open(dir) -> Option<Saved>`, `Saved.close(move s)` | the saved table |
| `s.save(SavedWord)`, `s.get(word)`, `s.remove(word)`, `s.list()`, `s.top(n)`, `s.looked_up(word, now)`, `s.missed(word, now)` | saved words |
| `to_json`, `to_anki`, `to_practise`, `hardest(words, n)`, `by_struggle(mut words)` | pure, over `Vec<SavedWord>` |
| `Deinflector.new()`, `d.forms(text) -> Vec<Form>`, `classes(rules) -> u8` | deinflection alone |
| `plain(text)`, `char_offset(text, n)`, `char_count(text)` | story text helpers |

Every function that touches disk declares `needs { std.sys.Fs }` and fails with one type,
`Problem { message }`, whose message is written for a person. Reading a term bank
(`yomitan.blood`), packing entries (`wire.blood`), deinflection (`deinflect.blood`), ranking
and the export formats take no host access and are tested without a file system. The library
never reads the clock: a caller passes the time in.

`Dict` reads through memory maps and takes no lock, so the app and any number of
`blood-vn-words` processes can have the same dictionaries open at once. `Saved` is a `kv`
database, which one program holds at a time: `Saved.try_open` answers `.None` while another has
it, and the program waits up to two seconds for it. Open it for the write and close it again
rather than holding it for a whole session.

### How a lookup is ranked

Entries spelled as the text was written come before entries that are only read that way (は is
the particle before it is 刃), as Yomitan does. Then dictionaries in the order of their names,
because each dictionary has its own scale of scores. Then the higher score. Entries that tie keep
the order of the dictionary's rows.

`scan` tries the longest stretch first (up to 16 characters, stopping at a space or sentence
punctuation). For each stretch it tries the text as written and then every dictionary form the
text could be an inflection of, fewest steps first. An entry is listed once, under the longest
stretch that finds it. The hits carry 32 entries between them, as Yomitan shows; once the scan
has 32 it stops, so shorter stretches after that point are not reported, and a hit whose entries
were cut says `more: true`. `scan_with(text, at, 0)` returns everything.

## The store

```
<data>/dicts/<name>/dict.json     what was imported: title, revision, counts, the table files
<data>/dicts/<name>/tags.json     the dictionary's tag bank, when it has one
<data>/dicts/<name>/0.sst ...     immutable sorted tables, 8 MiB each
<data>/saved/                     the saved words: a kv database, one word to a key, JSON values
<data>/tmp/                       scratch during an import; removed afterwards
```

`<name>` is the dictionary's title in lower case with punctuation turned to hyphens
(`JMdict [2026-12-27]` becomes `jmdict-2026-12-27`).

A table file is one `B2SST01` table of Blood's `kv` package, written with `kv.SstBuilder` and
read with `kv.SstReader.open_mapped`. A key is one piece of text, a term or a reading. Its value
is a group:

```
count of entries
  for each: its length, then reading, definition tags, rule identifiers, score,
            sequence, term tags, count of definitions, the definitions
count of terms that are read this way
  for each: the term, the best score of its entries with this reading, their rule classes
```

Numbers are varints, signed ones zigzagged, and text is a length and UTF-8. Looking a word up
by its spelling is one point read. Looking it up by its reading is one point read for the group
and one for each term in it, and since those terms are stored best first and carry their score
and rule classes, a lookup that wants the best few, or only godan verbs, skips the rest unread.
A text that is not in the dictionary is answered by the table's Bloom filter (12 bits a key)
without touching a block, which is what makes `scan` cheap: most of what it asks is not a word.
`dict.json` holds the first key of each table file, so a key leads to one file, and a file is
mapped the first time a lookup needs it.

Why not one `kv.KvDb` for the dictionaries too: a `KvDb` takes an exclusive lock on its folder
and opens its write-ahead log each time it is opened, even to read. A dictionary never changes
after import, so the read path uses `kv`'s table reader directly: no lock, no log, nothing
written, and removing a dictionary is removing a folder. `KvDb` is still what sorts an import
and what holds the saved words.

Import streams. One bank of the archive is inflated and read at a time with `std.json.Pull`,
which builds no tree; each row is packed and written to a scratch `KvDb` (8 MiB of memory,
no durability) that sorts on disk; a bank's packed bytes are dropped from the archive once read.
The sorted rows are then read back 4 MiB at a time, grouped by text, and written out one 8 MiB
table at a time. The dictionary appears under `dicts/` by one rename when it is complete, and a
failed import leaves nothing behind.

## What "Yomitan compatible" covers

Checked against Yomitan's schemas (`ext/data/schemas/dictionary-*-schema.json`).

| Part of the format | Here |
|---|---|
| `index.json` | Read: `title`, `revision`, `format` or `version`, `sequenced`, `author`, `url`, `description`, `attribution`, `sourceLanguage`, `targetLanguage`. Only format 3 is imported; formats 1 and 2 are refused. `isUpdatable`, `indexUrl`, `downloadUrl`, `frequencyMode`, `minimumYomitanVersion` and the obsolete `tagMeta` are ignored. |
| `term_bank_N.json` | Imported, every row: term, reading, definition tags, rule identifiers, score, definitions, sequence, term tags. Banks are read in the order of their numbers. A row with no term is left out and counted. A score with a fraction is cut to a whole number. |
| Definitions: plain strings | Kept as they are. |
| Definitions: `{"type": "text"}` | Kept as the text. |
| Definitions: `{"type": "structured-content"}` | Flattened to plain text, see below. Styles, `data`, `lang` and link targets are dropped. |
| Definitions: `{"type": "image"}` and `img` elements | The image is not imported. Its `alt`, else `description`, else `title` stands in for it; with none of them it leaves nothing. |
| Definitions: `[uninflected, [rules]]` | Kept as the text `→ 食べる (past, negative)`. The pointer is not followed. |
| `tag_bank_N.json` | Stored in `tags.json` and returned by `dict_tags` and the `tags` command. Lookups do not attach tag notes to entries. |
| `kanji_bank_N.json`, `kanji_meta_bank_N.json` | Not imported. Their rows are counted in `dict.json`. |
| `term_meta_bank_N.json` (frequency, pitch, IPA) | Not imported. Their rows are counted. Ranking uses the term's own score only. |
| Other files (images, fonts, styles) | Not imported. Counted. |
| Rule identifiers | `v1`, `v5`, `vs`, `vk`, `vz`, `adj-i`, and finer ones that begin the same way (`v5k`, `v1d`). An entry with none is matched only as written. |
| Yomitan's text preprocessing | Not done: no half-width to full-width, no katakana to hiragana, no long-vowel or small-kana variants. Text is looked up as written. |
| Several dictionaries | Installed side by side; every lookup asks all of them. There is no way to set their order or to turn one off short of removing it. |
| Merged display (`resultOutputMode`) | Not done. Rows come back one by one with their `sequence`; grouping is the caller's. |

Structured content becomes text like this: a string is itself and an array is its items in a
row; `br` breaks the line; `div`, `p`, `table`, `tr`, `details` and `summary` take lines of their
own; the items of a `ul` or `ol` are joined with "; " when each is one line, as glosses are, and
otherwise put on lines of their own; `td` and `th` are set apart with " | "; `rt` and `rp`, the
reading over a word, are dropped so the word is not said twice; `span`, `a`, `ruby` and unknown
tags are their text. One definition stays one string, with a line for each block, so the JMdict
sense `[high, tall]` with its antonym note reads `"high; tall\nantonym: 低い 1. low (...)"`, and
`Entry.gist()` is its first line.

## Deinflection

`deinflect.blood` holds 405 suffix rewrites, built from the nine godan endings rather than
written out. Each says which word class the rewritten form must have and which class the result
has, and a dictionary entry confirms a candidate only when its rule identifiers include that
class. So 食べた is the past of an ichidan 食べる and never of a godan one, and a noun is never
taken for the stem of a verb.

Undone: polite ます forms (ます, ません, ました, ませんでした, ましょう, and い before ます for
くださる, なさる, いらっしゃる, おっしゃる); て and た with every sound change (って, いて, いで,
して, んで, and 行って); たら and たり; negative ない with なかった, なくて, ないで, なければ and
the spoken なきゃ, なけりゃ, なくちゃ; ず and ぬ; potential, including 食べれる; passive;
causative; the short causative passive (書かされる); volitional; たい; conditional ば; imperative
and its negative (行くな); ている, てる, ておる, とる; ちゃう and じゃう; とく and どく; てしまう;
そう; すぎる and 過ぎる; なさい; the bare masu stem; する and 来る in kana and kanji; and for い
adjectives く, くて, かった, くない, ければ, かったら, かったり, さ, そう, すぎる, くありません.
Steps chain: 食べさせられなかった is `causative < potential or passive < negative < past`.

Known gaps:

- A noun with する is matched as the noun: 勉強している finds 勉強, and している is a second scan.
  する verbs that are dictionary entries themselves (愛する) are fully handled.
- ずる verbs (`vz`: 信ずる) are matched only in dictionary form. JMdict lists their じる twins as
  ichidan verbs, which are handled.
- 愛さない is found as 愛す, which JMdict lists, and not as 愛する. できる is not connected to
  する as its potential, nor ない to ある.
- Not undone: てください, てあげる, てみる and the like (the て form is found and the rest is the
  next word), ながら (the stem is found), たがる, べき, classical forms, the short causative
  (書かす), ん for ない (わからん), ねえ for ない, ちゃ for ては after a verb, and 問うて.
- The stem and imperative rules are loose by nature, as they are in Yomitan: これ is listed as
  これ first and then as the imperative of 凝る, and かもし inside かもしれない as the stem of 醸す.
  Such readings always come after an exact match and after any longer match.
- `Dict.words` reads a sentence greedily, longest match first. It is not a tokeniser: のみんな
  comes out as のみ and んな. `scan` at the reader's cursor does not have this problem.

## Measured

On an AMD Ryzen 7 7700X (16 threads) running Linux, with the machine also compiling other
packages at the time (load average 8.5), so the figures move by a few percent between runs and
import by more. Dictionary: `JMdict_english.zip` of 2026-12-27, 15,710,347 bytes, 530,128 term
rows in 54 banks, 172,228,149 bytes of JSON once opened. Every figure in the table was printed
by one run of

```sh
blood build words.main -o bin/blood-vn-words
blood build measure.main -o bin/blood-vn-measure
bin/blood-vn-measure words all bin/blood-vn-words /path/to/JMdict_english.zip /path/to/workdir
```

which imports, samples terms from the archive itself, reads lines out of
`fixtures/last-sky/story.json`, and calls `bench-lookup` and `bench-scan`. Those two time each
call with `std.perf.now_ns()` inside one process and report the first pass and the best later
pass. Ranges are the spread of the repeated runs. `blood-vn-measure` is a Blood program too
(this workspace's `measure` package, `measure/words.blood`): it runs `blood-vn-words` from
outside, as a user does, and is a package of its own so that `words` needs no right to start
a process. The figures are from an earlier version of it, which made the same runs on the same
terms; this one was checked against it count for count.

| | |
|---|---|
| Binary | 1,919,392 bytes, linked against libc only |
| Import | 0.93 to 1.39 s over five runs: 380,000 to 572,000 rows a second |
| Peak memory during import | 54 MiB (55,120 to 55,380 KiB) |
| Store on disk | 58,733,559 bytes in 7 table files: 3.7 times the archive, 34% of its JSON |
| Store on disk, `--compress` | 26,309,723 bytes of table files: 1.7 times the archive |
| Lookup, warm | mean 1.29 to 1.32 µs, median 0.89 to 0.91 µs, 99th percentile 8.0 to 8.3 µs: 758,000 to 777,000 a second in four runs of five; the fifth read 1.50 µs |
| Lookup of a text that is not a word | 47 ns: 21 million a second |
| Lookup, cold | the first 18,502 lookups after the page cache was dropped took 75 to 124 ms: mean 4.1 to 6.7 µs, median 1.1 to 1.6 µs, 99th percentile 18 to 36 µs |
| Scan, warm | mean 4.8 µs (4.76 to 4.84), median 4.4 to 4.5 µs, 99th percentile 13.3 to 13.5 µs: 207,000 to 210,000 a second |
| Scan, cold | the first 922 scans after the page cache was dropped took 43 ms: mean 47 µs, median 5.5 to 5.8 µs, 99th percentile 1.0 ms |
| Every word of a whole line | mean 36 µs a line |
| One `lookup` command, start to exit | median 0.78 ms, 0.61 ms at best; an empty program run the same way: median 0.30 ms |
| One `scan` command, start to exit | median 0.80 ms, 0.63 ms at best |
| One `lookup` command, page cache dropped first | median 1.62 ms, 1.43 ms at best |
| Peak memory of one `lookup` or `scan` command | 3.4 and 3.7 MiB (3,528 and 3,784 KiB); an empty program: 1,256 KiB |
| Lookup and scan with `--compress` | mean 10.3 µs and 31.1 µs |

What was measured:

- Lookup: 18,502 different texts, shuffled: the term and the reading of every 53rd row of the
  dictionary, and one text in eleven that is not in it. 16,820 are found and 65,502 entries
  come back each pass, which is exactly what the archive's own rows say they should be; a
  lookup builds 3.5 entries on average, strings and all. In separate runs, outside the script,
  every one of the 467,387 keys and 46,739 absent texts was looked up and the 900,501 entries
  the archive holds came back, at 912,000 to 931,000 lookups a second (700,000 to 742,000 in
  an earlier run, when the machine was busier).
- Scan: one `scan` at each of the 922 characters of the story's 59 lines. 742 of them find at
  least one word and a scan returns 16 entries on average.
- Cold means the kernel was asked to drop its cached pages of the table files
  (`posix_fadvise(DONTNEED)`, which needs no root) before the process started. The disk is an
  NVMe drive; the median stays low because one page fault brings in its neighbours.
- Start to exit is 500 runs timed from outside the process, so it includes creating the
  process. In separate runs, opening the dictionaries took 79 to 99 µs, and a table file 98 to
  111 µs the first time a lookup lands in it (seven lookups, one in each file: 0.69 to 0.78 ms
  on the first pass and 3 to 4 µs after). So a command that reads a whole sentence (`scan --all`
  on a 24-character line) and touches most of the seven files took 1.8 ms at the median and
  1.5 ms at best.

`blood bench words` gives the parts with no disk in them (-O3): taking 食べさせられなかった apart
into every candidate form 2.0 µs; all ten stretches at the start of 夜の工場は静かだった 0.8 µs;
reading and packing one JMdict row with structured content 0.85 µs; building an `Entry` from its
packed bytes 61 ns; building the rule table 9.2 µs.

Choices the numbers decided: table blocks are 1 KiB, not `kv`'s default 4 KiB, because the
reader checksums the block it lands in on every read, and the smaller block made lookups 23%
faster for 4% more disk. Sorting an import in 8 MiB of memory was as fast, within the noise,
as in 64 MiB and took half the memory. Compression is off by default: it more than halves the
store and makes a lookup about eight times slower, which is still 10 µs.

## Limits

- Scores are whole numbers; a term or reading longer than 1,024 bytes or holding a NUL is left
  out and counted in `skipped`.
- `Saved` keeps one row a word, keyed by its spelling: two words spelled alike and read
  differently share a row.
- A dictionary is replaced by removing the old folder and renaming the new one into place, so a
  reader that opens it in the instant between the two finds no dictionary. A reader that already
  has it open keeps reading the old files.
- A dictionary is known by its title. JMdict for Yomitan puts its date in the title, so a
  newer release installs beside the old one and every word is then found twice: remove the old
  one.
- `blood-vn-measure words all` is for Linux: it reads `/proc` and uses GNU `time` and
  `posix_fadvise`.
