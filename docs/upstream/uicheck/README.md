# Three text observations in one frame

`main.blood` draws, offscreen, the three things we had complained about in Blood's `ui` package
on Linux. The two pictures are the same program built with the same compiler (0.0.25): once
against the `ui` package at the v0.0.25 tag, once against upstream `d91143d` (2026-12-28) by
pointing the dependency at that commit:

```blood
Dep { name: "ui", source: .Git { url: "https://github.com/anomalyco/blood.git",
      rev: "d91143d1b46f5bd051f8ba1c853bb53d37cf5cad", path: "pkg/ui" }, allow_ffi: true,
      allow_callbacks: ["blood_ui_live_relayout_cb"] }
```

```sh
cp -r docs/upstream/uicheck /tmp/uicheck && cd /tmp/uicheck
blood pkg lock && blood build uicheck.main -o uicheck
./uicheck --headless-render out.png --frames 3
```

| | At v0.0.25 (`at-v0.0.25.jpg`) | At upstream `d91143d` (`at-upstream-d91143d.jpg`) | Upstream |
|---|---|---|---|
| 1. Japanese in the default font | boxes | boxes | Already filed: [#2861](https://github.com/anomalyco/blood/issues/2861), open. The Linux text code has one fallback face, "DejaVu Sans" then "Noto Sans" by name (`pkg/ui/linux/text_linux.c`), though Fontconfig on the same machine answers `sans-serif:lang=ja` with Noto Sans CJK JP. |
| 2. An empty field's label | as bright as a typed value | the same | Already filed: [#533](https://github.com/anomalyco/blood/issues/533), open. |
| 3 and 4. `text_align: Center` (on the style, or on the font) for text that wraps | left-aligned | centred | Already fixed: [#2267](https://github.com/anomalyco/blood/issues/2267), closed by #10486. At the tag, `emit_wrapped` never reads the alignment; at `d91143d` it does. |

Nothing here is ours to file. The app works around 1 by registering Noto Sans CJK JP itself and
around 2 by passing an empty label.
