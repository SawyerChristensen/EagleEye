//
//  FilterChipRow.swift
//  EagleEye
//
//  A horizontally scrolling row of single-select filter chips, shared by the
//  bill search screen and the home feed's topic filter.
//

import SwiftUI

/// A horizontally scrolling row of single-select filter chips, with an "All"
/// chip that clears the selection back to `nil`.
struct FilterChipRow<Item: Hashable>: View {
    let items: [Item]
    let label: (Item) -> String
    let icon: (Item) -> String?
    @Binding var selection: Item?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: String(localized: "All", comment: "Filter chip that clears the filter and shows every bill."), systemImage: nil, isSelected: selection == nil) {
                    selection = nil
                    Haptics.selection()
                }
                ForEach(items, id: \.self) { item in
                    chip(
                        title: label(item),
                        systemImage: icon(item),
                        isSelected: selection == item
                    ) {
                        selection = (selection == item) ? nil : item
                        Haptics.selection()
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private func chip(
        title: String,
        systemImage: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.12), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
