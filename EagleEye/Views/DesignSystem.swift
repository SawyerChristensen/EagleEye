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
}

/// The fill of a solid top: the navigation bar once content scrolls under it
/// (`solidTopBar()`) and the band pinned below it, so the two are one strip.
/// Opaque on purpose: the `.bar` material frosts whatever passes under it, so
/// a band on it took on the colours of the rows below (pink over a red
/// avatar) while the bar above stayed plain, and the two never matched.
enum AppBar {
    static let fill = Color(.systemGray6)
}
