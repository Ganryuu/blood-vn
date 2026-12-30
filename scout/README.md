# scout

Reads up on what a learner asked for before the story is written, so that the writer gets the
subject right: what things are called in Japanese, what happened, what people are saying about
it this week. Written in [Blood](https://github.com/anomalyco/blood) for blood-vn. It is a
library (namespace `scout`) with no access to anything; the desktop app runs it as
`blood-vn --read-up FOLDER`.

## How a request is read up on

1. **The plan.** The agent that will write the story is first asked what in the request needs
   looking up (`plan_brief`). It answers with up to three subjects, each with its name in
   English, its name in Japanese, and the word or two people post about it under:

   ```json
   {"subjects": [{"en": "Gundam", "ja": "ガンダム", "posts": "ガンダム"}]}
   ```

   When the agent's answer cannot be read, the plan is guessed from the request's own words
   (`guess`): its English words that are not about how the story should be, and its runs of
   katakana and kanji. That is rougher, since nothing here knows what the words mean.
2. **The lookups.** `first_asks` turns the plan into addresses, and the caller fetches them all
   at once (the app does it with the `crawl` package, a few sites side by side). An answer can
   lead to one more round: the Japanese article that an English search named.
3. **What comes of it.** `Notes.digest` is what the writer is shown, inside a fence that says
   it is quotation and not instruction. `Notes.page` is `SOURCES.md`, kept in the story's
   folder with a link to everything read. `Notes.sentence` is the line on the story's title
   page: "Read 4 Wikipedia articles, 1 linked page and 9 posts (X 1, Mastodon 8) before writing."

## Where it looks

| For | Service | Needs | What is fetched |
|---|---|---|---|
| What a thing is | Wikipedia, in English and in Japanese | nothing | How its two best articles open, through the MediaWiki API |
| What people post, on X | X API, search of the last seven days | the reader's own token, and credit with X | Ten posts for each of at most two subjects, in Japanese when the subject is |
| A post the learner linked | X's oEmbed address | nothing | That one post's text, its writer's name and its date |
| What people post, elsewhere | Mastodon's hashtag timeline, on mstdn.jp for Japanese | nothing | The newest public posts under the subject's name |
| A page the learner linked | the page itself | nothing | Its title and its paragraphs, if its `robots.txt` lets a program read it |

- All that is sent is each subject's name ("ガンダム"), or the address the learner wrote. The
  request itself goes nowhere.
- An address is only ever one the learner wrote. The agent's plan cannot add any.
- Posts X marks sensitive, Mastodon posts marked sensitive or hidden behind a warning, posts by
  accounts that say they are programs, reposts, and posts that are nothing but a link or a run
  of hashtags are left out. Posts are handed to the writer without their writers' names.
- Everything read is made one line of plain text: markup out, character references read,
  zero-width and right-to-left marks removed, and cut to size (600 characters of an article,
  300 of a post, 1,800 of a page). The whole digest is at most 12,000 bytes, with a quarter
  kept for what the learner linked and two fifths for posts, so that long articles cannot
  crowd the posts out. Posts come newest first, each with the day it was posted.

## X

X has no way to search posts without paying for it. Its pages show nothing to a program that is
not signed in, and its API is sold by use: **$0.005 for each post read**, on X's own price page
on 2026-12-30. So:

- With no token, X is not searched. A post the learner links is still read, through oEmbed,
  which X documents as open to all.
- With a token (**Settings**, second page), each story makes at most `X_SEARCHES` (2) searches
  of `X_PAGE` (10) posts: at most 20 posts, about ten US cents. A token is made at
  <https://console.x.com>: create an app, buy credit, copy its "Bearer Token".
- The token is sent as an `Authorization` header to `https://api.x.com` and nowhere else: the
  crawler attaches it by origin (`crawl.OriginHeader`), so a redirect cannot carry it away. It
  is in no address, no message and no file but the reader's own settings.
- What X refuses is told in words: a token it does not accept, credit that is used up, too
  many searches. A search it calls malformed is asked once more with nothing in it but the
  words, in case the search operators or fields are not ones the account may use.

**Not run against X itself.** No token was to hand when this was written, so the search's
address and the shape of its answer come from X's documentation (docs.x.com, read 2026-12-30),
which disagrees with itself in places (`tweet.fields` and `post.fields`, a 512 and a 4,096
character limit). The search is written the way X's own worked example is, and falls back on
the plainest form if X calls that malformed. The tests use answers in the documented shape.

## What it does not do, and why

- **It does not read X's pages.** They need a signed-in person, and reading them with a
  program is against X's terms. The API and oEmbed are the two doors X offers.
- **It does not search Bluesky.** Bluesky's public address for programs
  (`public.api.bsky.app`) answered HTTP 403 to a search on 2026-12-30. Another of its hosts did
  answer, but going round a refusal is not something this does.
- **It does not read Google News' feed.** The feed worked, and says in its own text that it is
  for personal feed readers and "any other use of the feed is expressly prohibited".

## Measured

From one machine on 2026-12-30, with `BLOOD_VN_TRACE=1 bin/blood-vn --read-up`:

| Run | Lookups | Read | Time |
|---|---|---|---|
| "a visual novel about gundams ...", guessed plan | Wikipedia (en), the Japanese article it named, Mastodon | 3 articles, 8 posts | 1.2 s |
| Plan `Gundam` / `ガンダム`, a linked post on X, a linked page | Wikipedia (en, ja), oEmbed, Mastodon (mstdn.jp), the page | 4 articles, 1 page, 9 posts | 1.4 s |
| The same request in the app, planned by Claude Code (three subjects) | Wikipedia (en, ja) and Mastodon for each | 10 articles, 17 posts | the whole story: 2 min 9 s |

That last run was the whole job from the home screen: the writer's plan, the lookups, the story
(30 lines) and its pictures. On the run before it, the plan and the lookups together took about
4 seconds of 2 min 10 s. The story opens "宇宙世紀。長い戦争の夜、ナギは兄のガンダムを直して
いた。": 宇宙世紀 is one of the articles that was read, and the characters are the story's own.
The run before, under a brief that forbade every name from an existing work, never said ガンダム
at all; the brief now lets what was asked about keep its real name.

The slowest single lookup was a Mastodon timeline at 1.0 s; the lookups of a round run side by
side, so a round takes as long as its slowest.

## API

```blood
let plan = scout.planned(agents_reply_json, request)       // or scout.guess(request)
let notes = scout.gather(plan, scout.Keys { x_token }) { asks =>
    // fetch every `ask.url`, sending `ask.bearer` to X's host only; one `scout.Reply` each
}
let for_the_writer = notes.digest(scout.DIGEST_BYTES)
let for_the_folder = notes.page(request)
```

## Tests

`blood test scout`: 44 tests, 5 of them properties (`props_tests.blood`). The properties draw
requests, plans, tokens and damaged answers, and hold that a plan stays small and plain, that
the token goes to X's own host over TLS and into no address, that no damaged answer traps a
reader or leaves an unseen character in what is kept, and that the digest never outgrows its
room. No test reaches the internet.
