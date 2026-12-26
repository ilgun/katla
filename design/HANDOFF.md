# Katla: build handoff

Katla is a native iPhone reader for a large Turkish site where people write short entries under topics. It is designed for iPhone Duo first. "Katla" ("fold it") is a working title.

Files here:

- `HANDOFF.md`: this spec. Where it disagrees with an image, this file wins.
- `tokens.json`: colours, type and spacing.
- `fixtures.json`: more invented Turkish content. Add it to `SampleSource`; do not build a second sample system.
- `screens/`: a PNG of each screen, drawn at 2x.

## 1. Before writing code

1. Read the prototype on this branch. Section 1a says what stays and what changes.
2. Build with Xcode 27.1 and the iOS 27.1 SDK or later. The Duo layout APIs below need that SDK. Check each signature against the installed SDK, because this spec was written from Apple's documentation and none of it has been compiled.
3. Work through the milestones in section 9 in order. Stop at the end of each one and show screenshots.

Do not:

- Hand-build the vertical strip on the right. The system draws it from toolbar items.
- Add ads, analytics, login, voting or writing.
- Use "Ekşi" as our brand, the site's logo, or its green drop.
- Automate, bypass or pre-fill the site's verification check. The reader completes it.
- Copy the images pixel by pixel. They show intent. System bars, sheets and menus should look like the system's own.

## 1a. The prototype: what stays, what changes

**Keep as it is** unless something here cannot be built on it. Say so before changing it.

- `Katla/Site/`: web session, content rules, parser, paths, errors, and their tests.
- `Library`, `PageSource`, `SampleSource`, and the `-sample` and `-open-first` launch arguments.
- XcodeGen (`project.yml`) and the build workflow with its Duo screenshots.
- `needsReader` and `cancelVerification()` in the site check. Restyle the screen only.
- The error messages in `PageError`. They are more precise than the ones in the images, so show them under the design's headings.

**Change**

| Now | Becomes |
|---|---|
| `TabView` with one split view per tab | One split view and one shared selection. Tabs are toolbar items when closed and a segmented `Picker` over the list when open. Changing tab does not close the topic being read. |
| `selection` and `trail` as private state in `FeedScreen` | `ReaderState` (section 3), so a pose change cannot lose them |
| Toolbar chevrons up and down turn pages | Chevron down means **next topic**. Paging moves to the end of the entries and to Sayfaya git. |
| `Önceki` / `Sonraki` text buttons and a page menu | The five-part pager (section 6) |
| Dividers between entries; author and date on the right | A thin line under each entry (section 7); author, date and favourites on the left, ellipsis on the right |
| System font and colours, light and dark | Tokens, dark only |
| Plain `Text` for the author | A link to the author's profile |
| `trophy` for debe | `star` |
| Deployment target iOS 27.0 | 27.1, so the Duo APIs need no availability checks. Only the Duo is supported for now. |

**If one split view with toolbar tabs does not work well** (the back swipe breaks, or the system does not put the tabs in the strip), stop and report it with screenshots. Going back to `TabView` is the fallback, and it is the owner's decision.

**Not verified yet:** loading from the live site on a real phone. Do not claim it works from sample data.

## 2. Priorities, in order

1. **Going back is effortless.** This is the reason the app exists. In the app it replaces, back is hard to hit and swiping back does not work.
2. Open, in landscape: topics on the left, entries on the right.
3. Closed: many topics on screen, usable with one hand.
4. Opening or closing the phone never loses the reader's place.
5. Calm: almost only text, charcoal background, one muted green.

## 3. Structure

Keep state outside the views, so that any layout can render it:

```
ReaderState (observable)
  tab: gundem | bugun | debe
  selectedTopic: Topic.ID?
  page: Int
  isFiltered: Bool             // topic opened showing only part of its entries
  anchor: entry id + character offset
  detailPath: [topic or author]  // pushed over the topic by a link
```

Root: `NavigationSplitView`, with the topic list as sidebar and the topic page as detail. The system collapses it to one column when closed and makes the columns equal when half folded.

| Pose | Layout | Images |
|---|---|---|
| Closed | One column; the topic is pushed over the list | `list`, `topic`, `debe` |
| Open, landscape | List about 312 pt (use min, ideal and max), entries take the rest | `open-choosing`, `reading` |
| Open, portrait | One column, horizontal bars, text no wider than about 514 pt | `portrait-list`, `portrait-topic` |
| Held like a book | Equal columns; nothing tappable near the fold | `book` |
| Standing on a table | Entries above the fold, controls below it | `table` |
| Accessibility text sizes | One column in every pose; the count moves under the title | `ax-list`, `ax-topic`, `ax-open` |

Rules:

- Decide layout from the container's size, size classes, safe areas and reserved regions. Never from the device model, screen size or orientation. The widths in the images are estimates.
- Portrait and accessibility sizes need one column even where the system would show two. Try collapsing the split view first. If that is unreliable, render the same `ReaderState` in a `NavigationStack`.
- In Split View multitasking the strip can be on the left. Safe areas must handle it.

## 4. Going back

- Swiping right from **anywhere** on a pushed topic returns to the list, not only from the edge. Use the system's own back gesture.
- Add nothing that competes with it: no horizontal paging, no right-swipe row actions, no custom drag gestures on the reader.
- The back button is the backup. Let the navigation container supply it.
- On return, the list keeps its scroll position and the topic just read stays marked as current.
- In the open layout the list is always there, so there is no back button until something is pushed over the topic, such as an author.
- Search, saved topics and settings follow the same rule.

## 5. Bars

Give every toolbar item a title and a symbol. The vertical strip shows only the symbol; the title is used by VoiceOver and the overflow menu.

| Screen | Items, top to bottom |
|---|---|
| List, closed | Search; then a group: gündem, bugün, debe; overflow: Kaydedilenler, Ayarlar |
| List, open | Above the list: segmented `Picker` (gündem, bugün, debe) and search |
| Topic | Back (closed only); then a group: Sonraki başlık, Sayfaya git; overflow: Önceki başlık, Çevrimdışı kaydet, Başlığı paylaş, Safari'de aç, Kaydedilenler, Ayarlar |

- Use `.toolbar`, `ToolbarItemGroup`, and `ToolbarOverflowMenu` for the overflow items. Where the ellipsis sits is the system's decision. Contents: `list-menu`, `topic-menu`.
- Give the tabs and Sonraki başlık the highest `visibilityPriority(_:)`.
- The tabs share one selection. The selected one needs the selected accessibility trait in both forms.
- Next topic, page and overflow keep the same order in every pose.

## 6. Behaviour

**List fades while reading** (open landscape and book)
- After 24 pt of scrolling in the entries, unselected rows change from `text` to `textReceded` over 0.4 s, and their counts fade to clear.
- Counts keep their space, so no title re-wraps and no row moves.
- Touching or scrolling the list restores it. So does choosing another topic.
- Off when Increase Contrast is on. No animation when Reduce Motion is on.

**Keeping your place when the phone opens or closes** (`before`, `after`)
- Continuously store the entry id and the character offset at the start of the first fully visible line.
- After the width changes, put the line holding that character at the same height on screen.
- Show `placeMarker` behind those words for 1 s, then fade it.
- Paging, filter, selected topic and list position do not change.
- A first version may anchor to the entry and the share of it scrolled past. The finished version must anchor to the text.

**Next topic** moves the selection down the list the reader came from, scrolls the list to keep it visible and starts at the top of the new topic. Disable it on the last topic.

**Paging** sits at the end of the entries: first, previous, `2 / 13`, next, last. Disable what does not apply. Sayfaya git (`page`) opens a sheet with the page numbers; long topics need it to scroll to the current page.

**Filtered topics** show how many entries are shown, and the button Tüm entry'leri göster.

**On a table**
- Detect it with `GeometryProxy.reservedRegions(kind: .division)`: an active region that is wider than it is tall.
- Entries stay above the fold. Two large buttons below it scroll by one screen, keeping one line of overlap.
- Move only what is needed. The fold angle should not animate the layout.

**Blocking** hides the author's entries everywhere at once, including saved topics, and is stored on the device. It can be undone in Ayarlar, Engellenen yazarlar (`blocked`).

**Offline copies** (`saved`, `saved-open`) store every page of a topic as text, with the date saved. Show progress while saving and allow removal with a left swipe.

## 7. Components

**Topic row**
- At least 44 pt high, padding 11 vertical and 12 horizontal, corner radius 12.
- Full title, never truncated; it can run to three lines or more.
- Count on the first line, right-aligned, 14 pt from the title. debe has no counts, so leave no gap for them.
- Current topic: `selection` fill, `textPrimary`, semibold.

**Entry**
- 18 pt above, then the text, then a row 44 pt high: author, date, favourites, and an ellipsis at the far right.
- Favourites use a heart and are hidden at 0. It is information, not a button.
- Then 4 pt of space and a 1 pt line in `entryLine`, running 12 pt past the text on both sides. Every entry has one, including the last, in topics and author pages alike. No cards or boxes.
- The line is decoration: hide it from VoiceOver.
- The ellipsis opens: Paylaş, Metni kopyala, Şikâyet et, Yazarı engelle (`entry-menu`).
- Links in the text use `link`. A `(bkz: ...)` link opens that topic.

**Report** (`report`, `report-open`): a sheet with one reason and a switch, Yazarı da engelle. No reason is selected at first and Gönder is disabled until one is; the image shows one already chosen. In the open layout place the sheet on the trailing side.

**Block** (`block`): a system alert that says what happens and how to undo it.

**Author** (`author`, `author-open`): name, an Engelle button and recent entries under their topic titles. When open, only the right column changes.

**Search** (`search`, `search-open`): one field, with topics first and authors below. When open, results take the list column and the current topic stays on the right. Leaving search brings the list back where it was.

**Settings** (`settings`, `settings-open`): the size slider is disabled while Sistem boyutunu kullan is on. Typefaces: Atkinson Hyperlegible Next, San Francisco, New York. When open, the current topic is the live preview.

**States:** `none`, `loading`, `failed`, `empty`, `list-loading`, `list-failed`, `saved-empty`, `search-none`. Use `ContentUnavailableView` where it fits. A failed topic must leave the list usable and keep the reader's place.

**Site check** (`check`, `check-open`): full screen, a short explanation, the site's own page in a web view, and Vazgeç. When it succeeds, repeat the request that triggered it. Vazgeç goes to the failed state with Tekrar dene.

## 8. Type, colour and language

- Values are in `tokens.json`. Name colours by role in the asset catalogue so that other themes can follow. The app is dark only for now.
- Bundle Atkinson Hyperlegible Next (SIL Open Font License; include the licence file). Get the TTF or OTF from Google Fonts.
- Use `Font.custom(_:size:relativeTo:)` so all text scales, and turn common ligatures off: an "fi" ligature can hide the dot that separates i from ı.
- All interface text is Turkish, in a String Catalog, with `tr` as the development language.
- Topic titles, entries and tab names stay lowercase, as they arrive. Buttons, menus and headings start with a capital. If any code changes case, it must use the Turkish locale (i/İ, ı/I).
- Dates look like `25.12.2026 09:14`. Counts arrive ready-made, such as `2,1b`; show them as they are.

| Item | SF Symbol |
|---|---|
| gündem, bugün, debe | `flame`, `clock`, `star` |
| Search, overflow, back | `magnifyingglass`, `ellipsis`, `chevron.backward` |
| Next, previous topic | `chevron.down`, `chevron.up` |
| Go to page | `doc.text` |
| First, previous, next, last page | `chevron.left.to.line`, `chevron.left`, `chevron.right`, `chevron.right.to.line` |
| Previous, next screen | `arrow.up`, `arrow.down` |
| Favourites | `heart` |
| Save offline, saved topics | `arrow.down.to.line`, `bookmark` |
| Share, copy, open in Safari | `square.and.arrow.up`, `doc.on.doc`, `safari` |
| Report, block | `flag`, `nosign` |
| Settings, close | `slider.horizontal.3`, `xmark` |

Check that each name exists in the installed SF Symbols.

## 9. Milestones

Each one is its own branch and pull request, and ends with a green build, screenshots, and the checks below. Extend the workflow's screenshots when a milestone adds a pose or a state.

1. **Shell and back.** Split view, list, topic page, tokens, font, system bars.
   - Closed: a right swipe starting in the middle of the text goes back, 20 times out of 20.
   - After going back, the list has not moved and the topic is marked.
   - The strip is drawn by the system in both poses.
2. **Fold continuity.** State, text anchor, marker.
   - Open and close ten times in the middle of a long entry. The same words are at the same height each time.
   - Test at the default text size and at AX3.
3. **Reading.** Fading list, next topic, paging, filtered topics, all loading and failure states, the site check.
   - No row moves when the list fades.
4. **Safety.** Entry menu, report, block, blocked authors. Needed for App Store review.
5. **Search, author, saved, settings.**
6. **Other poses.** Portrait, book, table, Split View multitasking.
   - Nothing tappable sits on the fold in any partly folded pose.
7. **Accessibility pass.**
   - Every text size up to AX5, in every pose: nothing truncated or overlapping.
   - VoiceOver reads an entry as text, author, date and favourites, with report and block as custom actions.
   - Contrast is at least 4.5:1, and targets are at least 44 x 44 pt.

Add unit tests for the text anchor, blocking, next topic, and Turkish casing. Add UI tests for back and for fold continuity if the simulator can change pose from a test.

## 10. Open decisions: ask, do not guess

1. **Where reports are sent.** Not decided. Tracked in issue #2. Put sending behind a protocol, build the sheet against a stub, and ask before milestone 4 is called finished. Do not invent an address and do not show success for a report that was not sent.
2. **App name and bundle identifier.** "Katla" and `io.github.ilgun.katla` are temporary. Keep them in `project.yml` only.

**Decided: iPhones other than Duo are out of scope for version 1** (issue #3). Do not build for them now. Keep layout free of device checks so they can be added later.

## Apple references

- https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo
- https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo
- https://developer.apple.com/documentation/technologyoverviews/adjusting-bar-behavior-on-iphone-duo
