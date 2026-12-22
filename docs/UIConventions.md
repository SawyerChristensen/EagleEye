# UI conventions

How Politica's screens are put together, so new ones read as part of the same
app. These are the rules the 2026-10 polish pass settled on after comparing the
app with the best-reviewed civic apps on the App Store (IssueVoter, Ground News,
Pocket Congress, 5 Calls); they are deliberately few.

## Structure
- **Every tab root has the same top** ("Representatives", "Bills", "District
  Map"): `.tabRootTitle(_:)` (`DesignSystem.swift`), a large title in the
  navigation bar's own row, leading, that stays exactly as it is while the
  content scrolls; every pushed screen is inline. It sets the navigation title
  itself, so don't call `navigationTitle` alongside it. (It used to be the
  system's `.inlineLarge` title, which shrank to a small centered one on
  scroll. Owner, 2026-12-21: titles don't change on scroll.) The tab's actions
  sit trailing as one glass group of two buttons, so switching tabs keeps the
  glass in place and only the icons change. Label each with `TabRootIcon`
  (one fixed width, so search never shifts between tabs). The icons change
  outright on a tab switch, as in Apple's apps: each tab has its own bar and
  SwiftUI can't morph buttons across bars (a faked morph glitched; see
  `TabRootIcon`). Put actions in the toolbar, not
  in a floating overlay: the system morphs them into the next screen's
  buttons on push, which a hand-drawn group can't do. The map, with no scroll
  view under the bar, draws its own material scrim behind it.
  Keep root titles short enough to sit beside the buttons in every shipped
  language: the title gets the bar's width less room for a two-button group
  and shrinks (to half size at most) to fit; any wider and iOS folds the
  buttons into a "…" menu. "Representatives" already shrinks a little on an
  iPhone 18 Pro, and "Your Representatives" was too long even as a plain
  large title.
- A pinned control bar on a list (the feed's topic chips, Search's filters) is
  a `.safeAreaInset(edge: .top, spacing: 0)` on `AppBar.fill` under a
  `.solidTopBar()`, so it starts right under the bar and never moves. Not a
  `Section` header: a plain list pads 22pt above its first header and drops
  the padding once the header pins, so the band jumps up on the first scroll.
- Long-form scroll screens apply `.readableContentWidth()` so iPad doesn't
  stretch them edge to edge.

## Surfaces
- **Every card is `.cardBackground()`** (`DesignSystem.swift`): secondary system
  background, 16pt continuous corners. Tappable cards also use
  `.contentShape(AppCard.shape)`. Don't hand-roll a card fill or radius.
- Section blocks on a profile or bill screen are `ProfileSection` (a titled
  card) or a `.headline` heading followed by content; headings are never
  underlined and summary text is never tab-indented.
- Empty and error states are the system `ContentUnavailableView` with a Title
  Case heading, the status message as the description and, where useful, a
  single prominent action. No bespoke centered stacks.
- An icon beside a card's text (the home briefing's rows, the stance tip) is
  the bare SF Symbol at `.title2` in its tint, never set in a filled circle.
  Rows that share a card center it in the same column as the election
  countdown tile, so every row's text starts on one line. (Owner, 2026-12-21:
  just the symbols next to the text looks more modern.)

## People
- List rows: `RepresentativePortrait`/`GovernorPortrait` at **56pt**, name
  `.headline`, role `.subheadline` secondary (two lines allowed). Non-person
  rows (state legislature, bills feed) use a 56pt tinted disc with the glyph in
  the accent color, not a solid gradient blob.
- Profile headers: portrait at **120pt**, `.elevated` (thin party ring plus a
  neutral drop shadow), name `.title2.bold()`, then the role in secondary ink
  preceded by an 8pt party dot, then the tenure caption.
- **Party is data, not chrome.** It appears as the portrait's thin ring, the
  dot before a role line, a legend swatch or a map fill — never as a colored
  glow or as tinted text. Red and blue are reserved for that data; the app's
  chrome uses the single accent color.

## Color and type
- One accent color (`AccentColor` asset: a deep brand blue with a lighter
  dark-mode variant). Buttons, links, selected chips and the briefing tiles all
  take it; don't introduce a second UI blue.
- Status colors stay semantic: green for passed/enacted/yea, red for
  failed/nay, orange for present/pending, gray for not voting.
- The serif face is the wordmark only: onboarding, the launch cover, What's New
  and the share card. Everything else is SF.
- Shadows are soft and neutral (black at 12–25%, radius 6–12, small y offset);
  never a hard 4pt offset.
