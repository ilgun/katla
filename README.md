# Katla

A quiet, ad-free iPhone reader for Turkish dictionary topics, designed for iPhone Duo first.
"Katla" is a working title.

Katla is an independent, unofficial project. It is not affiliated with, endorsed by or
sponsored by Ekşi Teknoloji.

## How it works

- Pages load through a WebKit session on the phone and are redrawn as native screens. There is no server.
- The hidden web page may load only the site itself and Cloudflare's check, so ads and trackers never load.
- If the site asks for a check that needs a tap, the app shows it and then gets out of the way.
- No analytics, no tracking, and no accounts of Katla's own. Signing in to the site is optional and
  happens on the site's own page; the app never sees the password.

## Building

Needs Xcode 27.1 or later (the app runs on iOS 27.1 and up) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open Katla.xcodeproj
```

Launch with `-sample` (debug builds only) to use invented sample pages instead of the live site.
Pull requests are built and tested on GitHub's Macs, which also upload iPhone Duo screenshots
in the closed and open poses.
UI tests swipe back from the middle of an entry, use every screen, and fold the phone while reading.

The `tests` part of each check also holds `Katla.ipa`, an unsigned app file. A tool such as
[Sideloadly](https://sideloadly.io) can sign it with your own Apple account and install it. With a free
account it runs for 7 days and then has to be renewed. Take the file only from a check of one of this
repository's own branches: a pull request from a fork builds that fork's code.

A push to a branch named `testflight` sends a build to TestFlight; the secrets it needs are listed in
[`.github/workflows/testflight.yml`](.github/workflows/testflight.yml).

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the open-source code used here.
