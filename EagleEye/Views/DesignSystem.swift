//
//  DesignSystem.swift
//  EagleEye
//
//  The shared surface tokens every screen builds from, so cards and tappable
//  blocks read as one system instead of each screen picking its own radius
//  and fill. Keep additions here small and generic: a token belongs here only
//  once two unrelated screens want the same thing.
//

import SwiftUI

/// The app's standard card: a soft secondary-background surface with a
/// continuous 16pt corner. Used for every grouped block on a detail screen,
/// the briefing cards, the scorecard entry, locked-feature placeholders and
/// the like, so they all sit on the page the same way.
enum AppCard {
    static let cornerRadius: CGFloat = 16

    static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }
}

extension View {
    /// Draws the view on the standard card surface (see `AppCard`).
    func cardBackground() -> some View {
        background(Color(.secondarySystemBackground), in: AppCard.shape)
    }

    /// For a screen with a band pinned under the navigation bar (filter chips,
    /// a search field) on `AppBar.fill`: the navigation bar takes the same
    /// fill once content scrolls under it, so bar and band read as one solid
    /// strip. Left alone, iOS 26 blurs the content under the bar instead: a
    /// smeared strip over the band. (The `.hard` scroll-edge style is no fix:
    /// it's a see-through blur too. Owner's pick, 2026-12-21: solid, over
    /// letting the band join the blur.)
    func solidTopBar() -> some View {
        toolbarBackground(AppBar.fill, for: .navigationBar)
    }

    /// The title of every tab's root screen (Your Reps, Bills, Map): large,
    /// leading, in the navigation bar's own row with the tab's glass buttons
    /// trailing, so the three tabs share one top. Sets the navigation title
    /// too, so don't also call `navigationTitle`. Pushed screens keep the
    /// standard inline title.
    ///
    /// Fixed: it never changes as the content scrolls. The system's
    /// `.inlineLarge` mode shrank the title to a small centered one on
    /// scroll; owner, 2026-12-21: titles stay put. So the bar is the inline
    /// one, its own title is hidden, and a large title stands in its place as
    /// a leading item. (A band pinned under the bar goes in a top safe-area
    /// inset, not a list header, for the same reason: see `HomeFeedView`.)
    func tabRootTitle(_ title: LocalizedStringKey) -> some View {
        tabRootTitle(Text(title))
    }

    /// `tabRootTitle(_:)` for a title that's already a `Text`, such as one
    /// that isn't from the string catalog (`Text(verbatim:)`).
    func tabRootTitle(_ title: Text) -> some View {
        modifier(TabRootTitle(title: title))
    }
}

/// See `View.tabRootTitle(_:)`.
private struct TabRootTitle: ViewModifier {
    let title: Text

    /// The width of the screen, which the title shares with the tab's
    /// buttons.
    @State private var barWidth: CGFloat?

    /// What the title leaves for the bar's margins and the tab's glass group
    /// of two buttons (about 100pt), with a gap before it. Measured on an
    /// iPhone 18 Pro running iOS 27.3; a title any wider pushed the buttons
    /// into a "…" overflow menu.
    private static let reservedWidth: CGFloat = 16 + 32 + 100 + 16

    func body(content: Content) -> some View {
        let base = content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
            // Still the screen's title for VoiceOver, the app switcher and
            // the back button of a pushed screen; only its label in the bar
            // goes, so it isn't drawn twice.
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: .title)

        if #available(iOS 26.0, *) {
            base.toolbar {
                ToolbarItem(placement: .topBarLeading) { heading }
                    // Plain text, not a glass button.
                    .sharedBackgroundVisibility(.hidden)
            }
        } else {
            base.toolbar {
                ToolbarItem(placement: .topBarLeading) { heading }
            }
        }
    }

    private var heading: some View {
        title
            // The size of the large title it replaces.
            .font(.largeTitle.bold())
            // The bar doesn't grow, so cap the type size where the title
            // still fits its row.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .lineLimit(1)
            // A long title ("Representatives", most translations) shrinks to
            // fit beside the buttons, as the system's large title did.
            .minimumScaleFactor(0.5)
            // Its own height: the bar's row is shorter than a large title's
            // line, and the scale factor shrank "Bills" to fit it.
            .fixedSize(horizontal: false, vertical: true)
            // An explicit width: left to size itself, the bar squeezed the
            // title to "B…", and at its full width it crowded the buttons out.
            .frame(width: barWidth.map { max($0 - Self.reservedWidth, 0) }, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The fill of a solid top: the navigation bar once content scrolls under it
/// (`solidTopBar()`) and the band pinned below it, so the two are one strip.
/// Opaque on purpose: the `.bar` material frosts whatever passes under it, so
/// a band on it took on the colours of the rows below (pink over a red
/// avatar) while the bar above stayed plain, and the two never matched.
enum AppBar {
    static let fill = Color(.systemGray6)
}
