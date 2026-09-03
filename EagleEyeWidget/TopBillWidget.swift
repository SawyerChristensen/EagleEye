//
//  TopBillWidget.swift
//  EagleEyeWidget
//
//  A home screen widget mirroring the home feed's top-ranked bill: the same
//  Congress.gov fetch and importance ranking `BillsStore` uses, just without
//  the on-disk cache a full app instance keeps warm.
//

import WidgetKit
import SwiftUI

struct TopBillEntry: TimelineEntry {
    let date: Date
    let bill: Bill?
}

struct TopBillProvider: TimelineProvider {
    fileprivate static let placeholderBill = Bill(
        title: "Clean Water Act — H.R. 1234",
        summary: "Strengthens protections for rivers, lakes, and drinking water sources.",
        chamber: .house,
        status: .passedHouse,
        latestActionDate: .now
    )

    func placeholder(in context: Context) -> TopBillEntry {
        TopBillEntry(date: .now, bill: Self.placeholderBill)
    }

    func getSnapshot(in context: Context, completion: @escaping (TopBillEntry) -> Void) {
        if context.isPreview {
            completion(TopBillEntry(date: .now, bill: Self.placeholderBill))
            return
        }
        Task {
            completion(TopBillEntry(date: .now, bill: await Self.fetchTopBill()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TopBillEntry>) -> Void) {
        Task {
            let entry = TopBillEntry(date: .now, bill: await Self.fetchTopBill())
            let nextRefresh = Date.now.addingTimeInterval(60 * 60)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private static func fetchTopBill() async -> Bill? {
        try? await CongressService(apiKey: resolvedAPIKey()).recentBills(limit: 1).first
    }

    /// `Bundle.main` inside the widget extension resolves to the `.appex`'s own
    /// bundle, not the app's, so `CongressService.configuredAPIKey`'s bundled
    /// `Secrets.plist` lookup always comes up empty here — leaving every fetch
    /// to fail with `missingAPIKey` and the widget stuck on "No bill available".
    /// Widget extensions are embedded inside the container app's bundle at
    /// build time, though, so the key the app was configured with can still be
    /// read by walking back up to it.
    private static func resolvedAPIKey() -> String {
        let configured = CongressService.configuredAPIKey
        if configured != CongressService.apiKeyPlaceholder { return configured }
        return containerAppAPIKey() ?? configured
    }

    private static func containerAppAPIKey() -> String? {
        let appBundleURL = Bundle.main.bundleURL
            .deletingLastPathComponent() // PlugIns
            .deletingLastPathComponent() // <App>.app
        guard let data = try? Data(contentsOf: appBundleURL.appendingPathComponent("Secrets.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        // `CongressGovAPIKey` may be a single key or a pool (array) of keys; the
        // widget draws one from the pool and remembers its choice, just like the
        // app does (see `APIKeyPool`).
        let pool: [String]
        if let single = plist["CongressGovAPIKey"] as? String {
            pool = [single]
        } else {
            pool = plist["CongressGovAPIKey"] as? [String] ?? []
        }
        let cleaned = pool.filter { !$0.isEmpty && $0 != CongressService.apiKeyPlaceholder }
        return APIKeyPool.assignedKey(from: cleaned, persistenceKey: "apiKeyPool.congressGov")
    }
}

struct TopBillWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: TopBillProvider.Entry

    var body: some View {
        switch family {
        case .accessoryInline:
            accessoryInlineView
        case .accessoryRectangular:
            accessoryRectangularView
        default:
            systemView
        }
    }

    // MARK: - Lock-screen / StandBy accessory families

    /// A single line for the inline slot above the clock, e.g.
    /// "H.R. 1234 · Passed House". The system renders accessory widgets
    /// monochrome, so no tint/material is applied here.
    @ViewBuilder
    private var accessoryInlineView: some View {
        if let bill = entry.bill {
            Label {
                Text(inlineSummary(for: bill))
            } icon: {
                Image(systemName: bill.status.symbolName(chamber: bill.chamber))
            }
            .widgetURL(bill.deepLinkURL)
        } else {
            Text("No bill available")
        }
    }

    private func inlineSummary(for bill: Bill) -> String {
        let status = bill.status.displayLabel(chamber: bill.chamber)
        if let code = bill.displayCode {
            return "\(code) · \(status)"
        }
        return status
    }

    /// The rectangular slot: status line on top, truncated bill name below.
    /// `.widgetAccentable()` lets the system tint the status row in the
    /// accented render mode; no explicit colors or materials are used.
    @ViewBuilder
    private var accessoryRectangularView: some View {
        if let bill = entry.bill {
            VStack(alignment: .leading, spacing: 2) {
                Label {
                    Text(bill.status.displayLabel(chamber: bill.chamber).uppercased())
                } icon: {
                    Image(systemName: bill.status.symbolName(chamber: bill.chamber))
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .widgetAccentable()

                Text(bill.displayCode.map { "\($0) — \(bill.displayName)" } ?? bill.displayName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.clear, for: .widget)
            .widgetURL(bill.deepLinkURL)
        } else {
            Text("No bill available")
                .font(.caption)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .containerBackground(.clear, for: .widget)
        }
    }

    // MARK: - Home Screen system families

    @ViewBuilder
    private var systemView: some View {
        if let bill = entry.bill {
            VStack(alignment: .leading, spacing: 6) {

                HStack(spacing: 6) { // The widget header
                    Label {
                        Text(bill.status.displayLabel(chamber: bill.chamber).uppercased())
                    } icon: {
                        Image(systemName: bill.status.symbolName(chamber: bill.chamber))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(bill.status.widgetTint)
                    .lineLimit(1)

                    Spacer()

                    if let code = bill.displayCode {
                        Text(code)
                            .font(.caption2)
                            //.monospaced()
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    // The widget title
                    Text(bill.displayName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        //.lineLimit(family == .systemSmall ? 3 : 4)

                    // The widget body text
                    Text(bill.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(family == .systemSmall ? 4 : 7)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .mask {  // The fade-out mask to just this text group
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 0.67), // Solid for the first 67% of the space
                            .init(color: .clear, location: 1.0)   // Fades to transparent at the very bottom edge
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.background, for: .widget)
            .widgetURL(bill.deepLinkURL)
        } else {
            Text("No bill available")
                .font(.caption)
                .foregroundStyle(.secondary)
                .containerBackground(.fill.tertiary, for: .widget)
        }
    }
}

/// The accent color per legislative stage, used to tint the progress header:
/// grey while it's still in committee, blue once it's cleared a chamber, green
/// once it's law. This mirrors the in-app feed's progress pill, and the system
/// substitutes its own tint in tinted/clear Home Screen modes, so this only
/// ever renders in standard full-color mode.
private extension BillStatus {
    var widgetTint: Color {
        switch tint {
        case "blue": .blue
        case "green": .green
        default: .secondary
        }
    }
}

struct TopBillWidget: Widget {
    let kind = "TopBillWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TopBillProvider()) { entry in
            TopBillWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Top Bill")
        .description("Shows the most important active bill from your feed.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

#Preview(as: .systemSmall) {
    TopBillWidget()
} timeline: {
    TopBillEntry(date: .now, bill: TopBillProvider.placeholderBill)
}

#Preview(as: .accessoryRectangular) {
    TopBillWidget()
} timeline: {
    TopBillEntry(date: .now, bill: TopBillProvider.placeholderBill)
}

#Preview(as: .accessoryInline) {
    TopBillWidget()
} timeline: {
    TopBillEntry(date: .now, bill: TopBillProvider.placeholderBill)
}
