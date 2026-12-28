# Progress

## Milestone 1: shell and back

Branch `milestone-1`, draft pull request #5 into `design-handoff`.

**Status: merged into `main`.** The app was installed on a real iPhone Duo on
26 December 2026. The back swipe works there by hand, and the live site loads there with #8.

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

### Runs that stalled

Three full runs failed on a query after a back swipe: try 93f3e27 (round 20, 10 s wait) and check
run 51819057701, attempt 2 (round 8) and attempt 5 (round 15, where the app then did not answer
for about four minutes). In the two I could look at afterwards, the list was on screen with the
row marked and in place. Longer waits (30 s) did not solve it.

- **Measured, in try 0ea2942 only** (fresh boot, 3 cores, 7 GB): host load 250 to 490, app CPU 0
  to 3 % during the stalls, the app paged down from 390 MB to 57 MB, and a stack sample with the
  main thread inside XCTest's own query. A second sample from that try came out empty. The stall
  there was before a swipe, not after one.
- **Inferred, not measured:** that the three failures above had the same cause. Nothing was
  recorded that could show it. An app hang is not ruled out for them.
- The overload was mostly a freshly booted simulator busy with wallpaper and other background
  work. `ci/run.sh` now waits for it and then stops that simulator's poster processes before the
  UI tests. The test asks for elements by label and type only. Rounds, gesture, assertions and
  waits are unchanged from before the failures.
- **What the fix has and has not shown.** With it, 20 of 20 passed in two runs on a freshly booted
  simulator (tries 2ae1e59 and fb1674a, about 300 s each). The load still did not come down to
  the step's target (it ended at 97 and 206), and some runs passed at load 400 before it existed.
  So it is a sensible precaution, not a proven cure. If the stall comes back, look at it again.

### Two more failed runs

- **Try 87e4617, round 1, "the swipe did not go back".** Measured: host load about 280 to 510, the
  main thread unresponsive for 18 to 28 s at a time, app CPU 0 to 5 %, the app paged down to
  108 MB. That try booted the simulator twice. **The cause is not known**: that the overload
  delayed or lost the touch events is an inference.
- **Run 51838468148, attempt 2, screenshot step.** Measured: the 32 unit tests had passed and
  `hinge open --wait` gave up after 30 s because the display had not finished switching. That the
  simulator was slow, and not the app, is inferred. The rerun of the job passed.

### Review of the finished milestone

Eight findings, all fixed: a current row can no longer take an extra line; the open list's picker
is opaque; every pushed page has its own state; retry, the page picker and share count as using
the topic; a link to the page on screen stays there; a refresh shows one message, not two;
`ci/serve.sh` no longer repeats a try whose result it cannot publish; a failed topic's title sits
in the text column.

Two more reviews, of the fixes themselves, led to: popped pages are forgotten; following any link
and "Safari'de aç" count as using the topic; the share sheet closes after an action but not after a
cancelled one (not tried on a device). The open list was photographed scrolled, before and after
the picker fix, and folding with a topic open reported no scroll phase that would count as reading.

Selecting text does not count as using the topic: SwiftUI reports nothing that could be used
without a gesture over the text, which would compete with the back swipe. Whether VoiceOver
scrolling is reported has not been tried.

### The fold that did not finish

The screenshot step failed twice in the full check (runs 51838468148 attempt 2 and 51852598986),
both at the second unfold: `hinge` waits 30 s for the display to switch. It asks CoreDevice which
display is active and lit; it does not ask the app.

**Measured**, on new simulators on the 3-core Mac, load 300 to 730:

| Try | What was folded | Result |
|---|---|---|
| f5b7d9f | Katla, 10 times open and close, one process | 20 of 20, 6 to 32 s, the last close 164 s; the main thread was never silent for 1 s |
| 99dbca9 | Settings, the same | 20 of 20, 5 to 31 s |
| a66800b | a copy of the check's `tests` job | cut off by my own 900 s limit about a minute into the second unfold; shows nothing |
| dea2afb | the same copy, on a new Mac | one fold, a close, took 323 s and then finished by itself; the others took 10 to 14 s |

During the 323 s the app was at 0 % CPU and asleep, its main thread answered within 1 s until
the new size arrived, and `hinge posture` itself took 37 and 153 s. The stack sample from those
minutes was overwritten by a later one, and CoreDevice's view during them was not timestamped.

**Inferred:** that the two failures in the check were the same slowness of the simulator, and not
the app. Nothing was recorded at either failure. The copy stuck on a close, not on an unfold.

**Run 51937625349**, second unfold after 300 s. Measured for this run: LCD-1 was the only active
display, Katla was drawn on it at full size with its main thread idle, and only the backlight read
off. The fold check no longer asks for the backlight. That the two failures above had this cause
is inferred.

**Change:** the picture step now waits longer for the same fold, up to 300 s, without folding
again, only while samples show the app's main thread idle. A busy app, or a display that never
switches, still fails it, and leaves a sample, the displays' state and pictures behind.

### Not checked

- A TestFlight upload.
- **To try by hand on a real Duo:** swipe back many times in a row, and see that the list always
  answers at once.
- Loading and failure screens, the site check screen, VoiceOver, larger text sizes.
- Opening the phone on the list and closing it again, on the simulator (unit tested only).

### Left for later milestones (no controls on screen for them)

- 3: list fading, "bugün 128 entry", the list following next topic, the finished loading and
  failure states, the site check screen.
- 4: entry menu, report, block. Where reports go is open (issue #2) and blocks App Store
  submission.
- 5: search, author pages (names are plain text until then), saved topics, offline copies,
  settings.
- 6: portrait, Split View multitasking.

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

## Milestone 2: fold continuity

Branch `milestone-2`, draft pull request #10 into `main`.

**Status: merged into `main`.** Not tried on a phone.

The last full check, run 51957399088 on `9d0b1c7`: `folds`, `tests` and `release` passed. The line
stayed within 0.17 pt at the default size and 0.07 pt at AX3 over ten folds each. `swipe` did not
run: the test runner timed out waiting for accessibility to load.

### Done

- Each topic screen keeps the entry, paragraph and character at the start of its first fully
  visible line, updated by scrolling. After a change of width that line is scrolled back to the
  same height, the words are marked with `placeMarker` for 1 s and fade (no animation with
  Reduce Motion).
- Lines come from SwiftUI's `Text.LayoutKey`, so the entry is still a plain selectable `Text`.
  No gesture was added. The column is a `VStack` now, since every line is needed.
- The reader's finger ends a restore. A page at its top stays at its top, with nothing marked.
- A long invented entry in `SampleSource`.

### Checked on the iPhone Duo simulator

- Ten times open and close in the middle of the long entry: the line stayed within 0.2 pt at the
  default text size and 0.07 pt at AX3. The test allows 2 pt (screen pixel rounding and the 0.5 pt
  at which the restore stops; a line is 28 pt).
- The marker is behind the same words closed and open (looked at with a fade made long for one
  run).
- Unit tests for the anchor and for the order of events: a fold while coasting, two quick folds,
  a scroll right after a fold, a fold while the page loads, a page that cannot scroll far enough,
  a page turn.

**Run 51953865334**, default size, stopped at the 16th fold. Measured: the fold helper took the
temporary file a request is written through for the request, ran `hinge` with nothing and died, so
nothing answered. A fault of the harness, not of the app; fixed in `ci/run.sh`.

### Not checked

- A real phone. A fold in the middle of a coast or a page load on the simulator (unit tested).
- VoiceOver, text selection and links by hand after this change.
- Scrolling speed on a real phone with many very long entries. A test counts that a scroll measures
  no text again and draws no entry again; no timing was taken.

### Differences from the design

- `after.png` shows a small topic title at the top once scrolled. The app hides the bar title, as
  in milestone 1.

## Milestone 3: reading

Branch `milestone-3`, draft pull request into `main`.

**Status: merged into `main`.** Not tried on a phone.

The last full check was run 51974388054: `tests`, `folds`, `reading` and `release` passed. `swipe`
failed in round 9, "the swipe did not go back", after a stall of almost three minutes. The cause is
not known.

### A bug from milestone 1

After opening a phone that was closed at launch, Sonraki başlık and Sayfaya git were gone, for every
topic. Measured in tries: a split view made collapsed never shows the detail's bottom bar once it
opens; one made open keeps it through later folds. Changing the toolbar, its placement, the sidebar
or the split view's style did not help. Now such a launch makes the split view anew at the first
opening, once. `ReaderState` keeps the topic, the sheet and the list's top row.

### Done

- The list recedes after 24 pt of reading in the open landscape layout, and returns at a touch.
- Sonraki başlık scrolls the list to the topic.
- "bugün 128 entry" for a filtered topic picked from a list, with that list's own number.
- none, loading, failed, empty, list-loading, list-failed; the site check screen; Sayfaya git as a
  grid.
- `-sample -state ...` and `-check` (a stand-in for the check) for pictures, in debug builds only.
  The check has a fourth part, `reading`, and pictures of every state.

### Checked on the iPhone Duo simulator

- Both buttons after open, close and open again. No row moves as the list recedes. The list keeps
  its place at the first opening. The fold tests pass with the rebuilt split view.
- A scroll draws no row and no entry again, apart from the one change as the list recedes.
- A check passed repeats the request; Vazgeç fails it and the next try asks again (stand-in).

### Not checked

- A real phone, the live site, the real check.
- Whether the live list's number is today's entry count. The app shows the list's number and works
  nothing out.
- Reduce Motion, Increase Contrast, VoiceOver.
- A sheet held open through the first opening of the phone.

### Differences from the design

- The closed list's title is the small bar title, as since milestone 1.
- At accessibility sizes the check screen scrolls, and Sayfaya git has three columns.

## Milestone 4: safety

Branch `milestone-4`, draft pull request into `main`.

**Status: merged into `main`.** Not tried on a phone. The last full check, run 51990251994, was
green in all five parts.

### Done

- A menu on each entry's ellipsis: Paylaş, Metni kopyala, Şikâyet et, Yazarı engelle.
- The report sheet, trailing when open. `ReportSender` has one implementation, which answers "not
  sent", and there is no case for "sent". The reader is told so, and whether the author was blocked.
- Blocking, on this device only. Names are compared folded the Turkish way, with spaces collapsed.
  Hidden entries leave no gap; paging is as before; a page with all entries hidden says so.
- The line being read keeps its height when entries go or return.
- Engellenen yazarlar, a sheet reached from the overflow menu of the list, the topic and the empty
  detail column. **It moves into Ayarlar in milestone 5**: push `BlockedAuthors` there and change the
  two texts that name "Menüdeki Engellenen yazarlar".

### Checked on the iPhone Duo simulator

- UI tests: the menu (44 pt), Gönder off until a reason is chosen, "not sent", block, undo, the list;
  the report and a block on the open phone.
- Unit tests: Turkish casing and spaces, storage, undo, all hidden, the place on a block, the report.

### Not checked

- A real phone, the live site, VoiceOver, large text sizes on the new sheets.
- That the place holds on screen when a block removes entries above (the keeper is unit tested).

## Milestone 5: search, author, saved, settings

Branch `milestone-5`, draft pull request into `main`.

**Status: merged into `main`.** Its final run was 52011174056: all five parts green on the second
attempt; the line stayed within 0.17 pt at the default size and 0.07 pt at AX3. Not tried on a phone.

### Done

- Ayarlar: size (the slider is off while the system's is used), Atkinson, San Francisco or New York.
  A change keeps the reader's place, like a fold. Engellenen yazarlar is under it; the two texts that
  named a menu now name Ayarlar.
- Search: the site's autocomplete, topics then authors, in the list's column when open. Words are
  lower-cased the Turkish way. No counts: autocomplete gives none.
- Author pages: recent entries under their titles, Engelle, undo there. Names in entries are links.
- Saved topics: every page as text, one after another with a pause, progress and cancel, nothing
  retried by itself. A copy that lacks pages says so. One file for each page. A new copy replaces
  the old only when it holds as much. Left swipe removes, in that list only.
- Settings, saved and search take the list's column when open. Closed, what was opened from a topic
  lies over it, and a topic opened from one of them lies over that.

### Never met a real page

The autocomplete answer and the author's entries are read as ek$ilik reads them, and tested against
invented pages only. Anything else shows the failed state. An author with nothing written would show
it too. Also untried on the site: the name's form in an address, and a saved run of many pages.

### Not checked

- A real phone, the live site, VoiceOver.
- Very long saved topics. A kept place on author pages (topics and saved topics keep theirs).

## Milestone 6: portrait

Branch `milestone-6`, pull request 16 into `main`.

### Book and table: built and taken out again

Two modes for a half-folded phone, a book (equal columns) and a table (entries above the fold, buttons
under it), were built here. On 27 December 2026 the owner dropped both.
Half folded, the app shows what it shows open. Do not build them again.

### Done

- Portrait: one column, in a navigation stack of its own over the same state (a split view cannot
  be collapsed by asking). The list is its root; topics, linked pages and panels lie over it.
- The window's shape decides the layout, never the device or its orientation.
- The line being read, the topic, page, list position, panels, sheets and a pushed author page
  survive every change of pose.
- The thin line between the columns is there under settings, search and saved topics too.

### Checked on the simulator

`PoseTests`, run by `ci/run.sh folds`: one column in portrait, one swipe back, also after next topic,
and the same words at the same height through open, portrait, wide and closed, half folding and
flattening on the way.

### Not checked

- A real phone, the live site, VoiceOver.
- Split View multitasking: the simulator's tooling cannot make it. Safe areas and the size class
  handle it by construction.
- A kept place on author pages: turning or folding can return them to their top. Not cheap with the
  keeper, which is made for topics.
- Not built: one column at accessibility text sizes (`ax-open`). It belongs to milestone 7.

### Fewer repeats

The owner decided on 27 December 2026 on fewer repeats, so HANDOFF's "20 out of 20" and "ten
times" are no longer what the check does: the twenty-swipe test is gone, the fold test does three
rounds, and the check has three parts. The poses run in the folds part.

### What the first full check showed

Run 52041553198 on `fbbffbe` was red in `folds`, two tests, one of them since removed.

- `FoldTests`: the test's scroll helper kept dragging 9.8 pt, which the system ignores. It now stops
  within 11 pt and still asserts 12. It held in run 52051793257 on `6ca5d54` at both text sizes.

### Menus in UI tests

Six tests that open "Daha Fazla" pass `-still` (debug builds: UIKit animations off): the system's menu
animation was often never reported as finished, and XCTest waited 60 s twice. Every other test animates.

### One swipe too many

On the closed phone, a swipe right that started on a list row opened that row (3 of 3 tries), for
example a second back swipe made once the list was already there. The list now takes a touch that
moves more sideways than up or down away from its rows, with a pan recogniser that does nothing
else and shares the touch with scrolling and the system's gestures. XCTest waits until the app is
idle before each gesture, so a swipe that lands while the list is still sliding in is not tested.

## Milestone 8: channels

Branch `milestone-8`, pull request 17 into `main`. It also takes out the two modes for a
half-folded phone (see milestone 6 above).

### Done

- The order everywhere: bugün, gündem, debe, then Listeler. The app still opens on gündem.
- Listeler, a system menu in the strip, the bottom bar and above the list: the pinned channels,
  Tüm kanallar, Sabitle or Sabitlemeyi kaldır in a channel, Kaydedilenler, Ayarlar. It replaces
  the list's overflow menu.
- A channel's list: its name as the title closed and upright, as a line that stays when open.
  Marks, next topic, pull to refresh and the scrolling place as in every list. A topic is marked
  in every list it is in.
- More pages of a channel: asked for when one of the last ten rows comes, or when one of the last
  five topics is being read. One request at a time; a failure waits for Tekrar dene.
- The screen Kanallar: every channel, the pinned ones first, pins, Sırala, and the loading and
  failed states. A pinned row does not move the ones below it. Pins stay on the phone.
- Folding: the list now goes to the same row at the other width, also when it lies under a topic.
  Before, it kept the distance from the top, which is another row where rows wrap differently.

### Checked on the simulator

On the joined state, on 27 December 2026: all unit tests, all UI tests on the closed phone, and
the fold tests (`ChannelFoldTests`, `ChannelsScreenTests/testOpenAndFolded`, `FoldTests`,
`PoseTests`, `ReadingTests`). Once, and not in the standing check: the back swipe from a topic
opened from a channel 20 times, and ten folds in a channel with the long entry open. A release
build and the pictures in every pose.

### Not checked

- A real phone and the live site: what a second page or an empty channel looks like there.
- VoiceOver and very large text: not part of this version.
- Pulling to refresh in an empty channel.

### Choices made

- A menu has no chosen state in a system bar. In a channel Listeler is drawn as a disc with the
  list cut out, like the system's chosen tab, and its name says the channel ("Listeler, #spor").
- Above the list the chosen Listeler has a circle of the picker's own grey, not a token.
- No second line for Listeler and search: the three words fit at every ordinary text size.
- A topic tapped again in another list that has the same address does not open anew; next topic
  walks the list it was tapped in.
- Kanallar opened again starts at the top, and tries again after a failed load.
- In Sırala the list moves its rows itself, without the system's drag and drop behind the same
  handles. That is a process of its own, and where it had to start first, 0.7 to 1.3 s on the
  check's Macs, it took the finger away halfway and the channel jumped back.

### Differences from the images

- The menu's check mark is on the left, the menu covers the strip, and its look is the system's.
- The chosen Listeler looks like the system's chosen tab, stronger than in the images.
- The back button and the title of Kanallar are the system's.
- The words of an empty channel stand a little lower.
- A channel being moved in Sırala has the lighter surface of the image, without its shadow.

## Milestone 7: contrast and button size

Only these two checks of the design's milestone 7 are wanted. The rest (VoiceOver, accessibility
text sizes) is not.

- Contrast: `ContrastTests` holds every text colour, on each background it really lies on, to
  4.5 to 1. White (`Palette.onAccent`) now stands on the green fill: Gönder, Tamam and the current
  page in the page sheet.
- One pair fails and is left as the design has it: a link on the marked line after a fold, 3.33 to
  1, for as long as the mark shows. It is recorded in the test as a known issue.
- Button size: `TargetSizeTests` walks the screens closed and open and measures every button and
  list row: 44 x 44 pt at least, and no two on each other. Made larger, with nothing seen moved:
  "Tüm entry'leri göster", İptal of a save and the search field's cross. The same for "Tekrar dene"
  under a channel's list and for very short author names, which the sample pages do not have.
- Not counted: what the system draws (bars, menus, alerts, the segmented control, the slider,
  switches, a text field, a sheet's grabber, reorder handles) and links in running text.
- A frame measured like this can be larger than what answers a tap, when `contentShape` is put
  around a button and not in its label. The search button above the open list is written so; a tap
  near its edge was tried and worked.
- `performAccessibilityAudit` is not used: it also reported the favourites, which cannot be
  tapped, and missed the white on the current page.

## Milestone 9, part 1: signing in and out

Part of section 12: signing in and out. olay and following are in part 2 below.

### Done

- Hesap comes first in Ayarlar. The sheet with the promises, the site's sign-in page over the whole
  screen with its real address, signing out with its alert.
- The sign-in page is left alone: no script, no message handler, no content rules, no reading of the
  page or of cookie values. The app keeps only the name the site shows and the state.
- Whether the reader is signed in is read from a whole page of the site's front, quietly: once a
  launch when a name is stored, and after the sign-in page has led elsewhere.
- Signing out asks the site for at most 5 seconds, then removes all website data. A mark is kept from
  the tap until the data is gone, and the next launch finishes what was cut short.
- Screen Time's record of visits is not asked to be removed: the system refuses that to an app that is
  not a registered browser. Each request also holds one of the app's threads until that service has
  started. On the check's Macs, with three cores, the unit tests stood still for ten minutes over it.
- The site's check lies over the sign-in page, and its stand-in in debug builds now stays hidden for
  requests that must not ask.
- Under the keyboard nothing on the sign-in page moves: the page keeps its height, the field being
  typed in is scrolled into view and Vazgeç is back when the keyboard goes. A screen that made room
  for the keyboard left a strip of the page on the closed phone.

### Checked on the simulator

With invented pages only: unit tests, the walk on the closed phone, the sheet, page and alert through
folds (what was typed stays, the topic behind is at the same words), and a search for the typed
password in the app's data and log. The tests and the search were seen to fail against code broken on
purpose.

### Never met the live site

The marks for signed in (a link to the reader's own page inside `#top-navigation`) were taken from
real pages looked at in a browser; Katla itself has never asked the site for them. Also unproven:
`/giris` leading to `/`, `/terk`, the site's check during signing in, and signing in through Google or
Apple (a page that wants a new window opens in the same one, which such a sign-in may not accept).

### Differences from the images

The alert's buttons stand side by side, as the system draws them. On the closed phone Ayarlar still has
its sample of text, below Hesap. The sheet and the alert have the system's own shape.

## Milestone 9, part 2: olay, following topics, the end of a session

The list is called olay, as on the site, and holds followed topics only. Authors and channels have no
follow buttons.

### Done

- olay is the fourth list, with an account or an ended session: `bell` in the strip, a segment above
  the list, the fourth tab in the bottom bar. Its rows are the followed topics with something new.
  Open, the list's column is 348 wide with four lists.
- The dot: olay has a topic the reader has not seen in the list, or a higher number. Asked when the
  app opens, after signing in and when a list is refreshed. What was seen is kept on the phone.
- Başlığı takip et in a topic's menu. The label changes at once and back if the site does not take
  it. Signed out it says why that needs signing in, and the topic is followed on coming back.
- A topic opened from olay says how many new entries it shows.
- An ended session shows only in olay, with Giriş yap.
- When the session changes, olay is forgotten at that moment, and loaded again if it is on screen. A
  view used to do this. It could come after the new list, which then stayed on "Yükleniyor".

### Checked on the simulator

With invented pages only: unit tests, walks signed out, signed in, ended and with a refused follow,
and the open phone while the column grows.

### Never met the live site

The list's and the follow link's markup were taken from real pages looked at in a browser. Unproven:
whether the site takes the follow request from the app, what a topic opened from olay looks like,
how a session ends, and what a signed-out reader is shown at olay's address.

## Blocks App Store submission

From App Review Guideline 1.2 (apps with user content) as understood here; check the current text.
None of these exist, and none has been made up.

- Somewhere for reports to go (issue #2), and someone who answers them in time.
- A published contact for complaints about content.
- Terms of use that do not tolerate objectionable content or abusive users, and agreeing to them.
- A way to filter objectionable material beyond blocking an author.
- A privacy policy.
- Permission to show the site's content (Guideline 5.2.2).
- A final name and bundle identifier; layouts for iPhones other than Duo (issue #3).

## Next

Still open from milestone 5: the items under "Never met a real page".
