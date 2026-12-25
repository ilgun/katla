# Progress

## Milestone 1: shell and back

Branch `milestone-1`, draft pull request #5 into `design-handoff`.

**Status: built and checked on the simulator, waiting for review and a try on the phone.** The
full check on the pull request is the run that counts.

### Done

- One `NavigationSplitView` for every pose, with `ReaderState` outside the views.
- List, topic page, the five-part pager, Sayfaya git, next and previous topic.
- Tabs as toolbar items when closed, a segmented picker over the list when open.
- Tokens as a colour asset catalogue; Atkinson Hyperlegible Next with its licence; dark only;
  iOS 27.1; String Catalog with `tr` as the development language.
- `fixtures.json` in `SampleSource`.
- A UI test target for the back swipe, unit tests for the new state.
- `testflight.yml` (never run) and a placeholder app icon.

### Checked on the iPhone Duo simulator

- The back swipe from the middle of the entry text: 20 of 20 in two full runs of the UI tests,
  with the topic marked and its row at the same place every time. The touch path is
  (178, 233) to (448, 233) on a 466 pt wide screen.
- Back after following a link, and after next topic. Tabs in the strip change the list and report
  the selected trait.
- The unit tests pass. A Release build for a device compiles.
- Screenshots: closed list, closed topic, debe, the list after going back, open list, open topic,
  half open. A topic open while the phone is opened and closed stays open.
- The system draws the strip, closed and open. No `TabView`.

### What the back swipe work turned up

- **The list moved on return.** The bar over the list left as it scrolled down and came back after
  a topic, moving every row 58 pt. The bar over the list now never minimizes.
- **`swipeRight()` starts near the left**, at x 66 to 78, so the test drags from the centre of the
  text.
- **A drag that rests 0.05 s before moving did not go back**: 0 times in 5, here and in a bare
  `NavigationStack`.
- **A short drag does not always go back.** 230 pt is half the screen: it missed 2 times in 13,
  while 270 pt and a faster 230 pt went back 13 of 13. The test drags 270 pt. These are system
  behaviours, so try them by hand: rest a finger before swiping, and swipe short and slowly.
- One run failed in round 20 although the list was back: a single accessibility query took 9 s.
  The waits in the test are 30 s now.

### Not checked

- The live site, a real phone, a TestFlight upload.
- Loading and failure screens, the site check screen, VoiceOver, larger text sizes.
- Opening the phone on the list and closing it again, on the simulator (unit tested only).

### Left for later milestones (no controls on screen for them)

- 2: text anchor and place marker. `ReaderState` has no `anchor` yet.
- 3: list fading, "bugün 128 entry", the list following next topic, the finished loading and
  failure states, the site check screen.
- 4: entry menu, report, block. Where reports go is open (issue #2) and blocks App Store
  submission.
- 5: search, author pages (names are plain text until then), saved topics, offline copies,
  settings.
- 6: portrait, book (equal columns), table, Split View multitasking.

### Choices made

- `ReaderState` keeps each screen's address (which holds page and filter) instead of separate
  `page` and `isFiltered`.
- Opening the phone on the list shows the topic last read; closing again returns to the list
  unless the reader used the topic meanwhile.
- Changing tab starts that list at the top.
- Picking a topic again after going back loads it afresh.
- List titles use the system font, and their bar stays while the list scrolls.
- Error messages in `PageError` and the tab names are not in the String Catalog, to leave
  `Katla/Site/` alone. The one change there is debe's symbol, `trophy` to `star`.

## Next: milestone 2, fold continuity

Store the anchor (entry id and character offset), put it back after a width change, and show the
marker. It waits for the owner to try the back swipe on their phone.
