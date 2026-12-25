# Katla

A quiet, ad-free iPhone reader for Turkish dictionary topics, designed for iPhone Duo first.
"Katla" is a working title.

Katla is an independent, unofficial project. It is not affiliated with, endorsed by or
sponsored by Ekşi Teknoloji.

## How it works

- Pages load through a WebKit session on the phone and are redrawn as native screens. There is no server.
- The hidden web page may load only the site itself and Cloudflare's check, so ads and trackers never load.
- If the site asks for a check that needs a tap, the app shows it and then gets out of the way.
- No analytics, no accounts, no tracking.

## Building

Needs Xcode 27.1 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open Katla.xcodeproj
```

Launch with `-sample` (debug builds only) to use invented sample pages instead of the live site.
Pull requests are built and tested on GitHub's Macs, which also upload iPhone Duo screenshots
in the closed, half-open and open poses.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the open-source code used here.
