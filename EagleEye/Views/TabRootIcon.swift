//
//  TabRootIcon.swift
//  EagleEye
//
//  The icon of a glass button beside a tab root's title.
//

import SwiftUI

/// The icon of one of the glass buttons beside a tab root's title (see
/// `tabRootTitle(_:)`), one fixed width whatever the symbol.
///
/// Every tab root has a group of two such buttons in the same place, but a
/// group is as wide as its icons, and the gear, bookmark and map symbols
/// differ: with their own widths, switching tabs nudged search left or
/// right. At one width the glass group is the same on every tab, so search
/// stays exactly where it is and only the other icons change.
///
/// They change outright on a tab switch, as in Apple's own tabbed apps. Each
/// tab has its own navigation stack and so its own bar, and iOS swaps one
/// bar for the other; SwiftUI has no way to morph buttons across bars (as of
/// iOS 27). Faking it by having each tab's bar borrow the previous tab's
/// icons and morph from them glitched: iOS doesn't redraw a hidden tab's
/// bar, so a returning tab showed its stale icons first and morphed twice,
/// and the map's bar lagged a second behind. Within a tab, the system still
/// morphs the group into a pushed screen's buttons, and an icon that changes
/// in place (the map's pins and location buttons) morphs too.
struct TabRootIcon: View {
    let systemName: String

    init(_ systemName: String) {
        self.systemName = systemName
    }

    /// Wide enough for the widest of the tab roots' symbols (person.slash)
    /// at the bar's size. Not a `@ScaledMetric`: bar button symbols keep
    /// their size at every Dynamic Type setting (a long press shows the
    /// large content viewer instead).
    private static let width: CGFloat = 26

    var body: some View {
        Image(systemName: systemName)
            // Magic replace morphs related symbols in place (person into
            // person.slash, location into location.fill); others scale down
            // and up through each other.
            .contentTransition(.symbolEffect(.replace.magic(fallback: .replace.downUp)))
            .frame(width: Self.width)
    }
}
