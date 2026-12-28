# Evidence and drafts for upstream

Everything here backs [`../blood-feedback.md`](../blood-feedback.md). Nothing has been filed.
Upstream ([anomalyco/blood](https://github.com/anomalyco/blood)) takes issues, not outside pull
requests, so each draft is either a new issue or a comment on an existing one; the HTML comment at
the top of a draft says which, and should be removed before posting.

| Folder | What it is |
|---|---|
| [`timer/`](timer/) | The program that showed timers do fire in an idle window on Linux, the private-display recipe, and the measurements that back upstream #2727 on X11. |
| [`uicheck/`](uicheck/) | One offscreen frame, built at v0.0.25 and at upstream `d91143d`: CJK text, an empty field's label, centred wrapped text. |
| [`drafts/`](drafts/) | Issue and comment drafts, each with a reproduction that was run and its output. `B*` are compiler, tooling and language; `C*` are first-party packages. |

To run one of the Blood programs, copy its folder out of this repository first (inside it, `blood`
would pick up the workspace above):

```sh
cp -r docs/upstream/timer /tmp/timer && cd /tmp/timer && blood pkg lock && blood build repro.main -o repro
```

Versions: Blood 0.0.25 (`store vintage #e480e909`), Ubuntu 24.04, x86-64, Clang 20.1.2. "At
`d91143d`" means the package at upstream commit `d91143d1b46f5bd051f8ba1c853bb53d37cf5cad`
(2026-12-28) compiled with the 0.0.25 compiler through a `.Git { rev, path }` dependency; where
that was not possible the text says "read, not run".
