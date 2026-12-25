# Progress

## Milestone 1: shell and back

Branch `milestone-1`, draft pull request #5 into `design-handoff`.

**Status: not finished.** The last changes have not been through CI. No run has yet shown the
20-round back swipe test passing.

### Done

- One `NavigationSplitView` for every pose, with `ReaderState` outside the views.
- List, topic page, the five-part pager, Sayfaya git, next and previous topic.
- Tabs as toolbar items when closed, a segmented picker over the list when open.
- Tokens as a colour asset catalogue; Atkinson Hyperlegible Next with its licence; dark only;
  iOS 27.1; String Catalog with `tr` as the development language.
- `fixtures.json` in `SampleSource`.
- A UI test target for the back swipe, unit tests for the new state.
- `testflight.yml` (never run) and a placeholder app icon.

### Checked on the iPhone Duo simulator (earlier commits of this branch)

- The build and unit tests passed (run 51784036014, before the later fixes).
- The system draws the strip, closed and open. No `TabView`.
- Tabs in the strip change the list and report the selected trait.
- Screenshots: closed list, closed topic, debe, open list, open topic, half open. A topic open
  while the phone is opened and closed stays open.

### The back swipe and XCUITest

A drag built with `press(forDuration:thenDragTo:)` that rests 0.05 s before moving went back
0 times in 5, both here and in a bare `NavigationStack` (run 51794537788). `swipeRight()` and a
drag with no rest went back 5 times in 5 in both. So the failures of the first test were about
how the test touched the screen, not about this app. Worth a try by hand: rest a finger on an
entry, then swipe.

`textSelection(.enabled)` made no difference that could be told apart from the above, so it stays.

### Not checked

- The 20-round test with `swipeRight()`, and where on the text that swipe starts.
- The fixes made after review, including the open picker without a bar above it.
- A Release build for a device.
- The live site, a real phone, a TestFlight upload.
- Loading and failure screens, the site check screen, VoiceOver, larger text sizes.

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
- List titles use the system font.
- Error messages in `PageError` and the tab names are not in the String Catalog, to leave
  `Katla/Site/` alone. The one change there is debe's symbol, `trophy` to `star`.

## Next: milestone 2, fold continuity

Store the anchor (entry id and character offset), put it back after a width change, and show the
marker. It waits for the owner to try the back swipe on their phone.
