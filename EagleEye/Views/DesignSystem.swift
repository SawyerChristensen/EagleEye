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
}
