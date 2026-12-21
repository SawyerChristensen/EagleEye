# UI conventions

How Politica's screens are put together, so new ones read as part of the same
app. These are the rules the 2026-10 polish pass settled on after comparing the
app with the best-reviewed civic apps on the App Store (IssueVoter, Ground News,
Pocket Congress, 5 Calls); they are deliberately few.

## Structure
- **Tab roots use large navigation titles** ("Bills", "Representatives"); every
  pushed screen is inline. The map keeps an inline title over its glass scrim.
  Keep root titles short enough for a large title in every shipped language —
  "Your Representatives" truncated, "Representatives" does not.
- A pinned control bar on a list (the feed's topic chips) is the list's first
  `Section` header, not a top `safeAreaInset`: an inset covers where iOS lays
  out the large title.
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
