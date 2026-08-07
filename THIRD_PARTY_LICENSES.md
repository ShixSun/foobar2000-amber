# Third-party components

Amber itself is MIT licensed (see `LICENSE`). It is a set of JavaScript panels
and a layout — it contains no third-party code.

## Nothing is bundled, and why

The installer ships **only** Amber's own files. It does not redistribute
foobar2000 or any component, even though bundling would make installation a
single click.

The reason is licensing, not laziness. Every component below is freeware
distributed from its author's own channel, and none of them publish terms that
clearly grant redistribution rights to third parties. "Freely downloadable" is
not the same as "freely redistributable". Rather than assume permission, Amber
detects what you already have, and links to the author's official download for
anything missing.

This has a side benefit: you always get the component version the author
currently supports, instead of whatever was current when Amber was packaged.

If you are the author of one of these components and would like Amber to bundle
it, please open an issue — explicit permission is all that is needed.

## Required

| Component | Role | Source |
|---|---|---|
| **JSplitter** (`foo_uie_jsplitter`) | The scripting host every Amber panel runs inside. Amber is completely non-functional without it. | <https://foobar2000.ru/forum/viewtopic.php?t=6378> |

JSplitter is built on Spider Monkey Panel, which is itself derived from
WSH Panel Mod. Amber calls only the documented `fb` / `plman` / `window` /
`gdi` / `utils` interfaces those provide.

## Optional

The default layout (`amber-lite`) **does not use any optional components** — it runs on
JSplitter alone. These components are listed here because they appear in older layouts
or in extensions the community may build.

| Component | Role | Source |
|---|---|---|
| **ESLyric** (`foo_uie_eslyric`) | Lyrics pane (not in `amber-lite`) | <https://github.com/ESLyric/release> |
| **Spectrum Analyzer** (`foo_vis_spectrum_analyzer`) | Spectrum visualisation (not in `amber-lite`) | <https://www.foobar2000.org/components> |
| **Waveform Minibar (mod)** (`foo_wave_minibar_mod`) | Waveform seekbar (not in `amber-lite`) | <https://hydrogenaud.io/index.php?topic=79936> |

## foobar2000

foobar2000 is © Peter Pawłowski. Amber is an unaffiliated third-party theme.
It is not endorsed by, or associated with, the foobar2000 project. You must
install foobar2000 yourself from <https://www.foobar2000.org/>.

## Acknowledgements

Amber's panel code is original and carries no third-party theme dependencies.
The project was nonetheless inspired by [foobox](https://github.com/dream7180/foobox-cn)
(GPL-3.0), which demonstrated how far a foobar2000 DUI configuration can be
pushed. No foobox code is used, copied, or derived from.
