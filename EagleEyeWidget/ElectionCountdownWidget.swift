//
//  ElectionCountdownWidget.swift
//  EagleEyeWidget
//
//  Counts down to the next U.S. federal election from the app's curated
//  `ElectionDirectory`. Needs no network and no data shared from the app, so it
//  works the moment it's added. Offered for the Home Screen (small) and all
//  three Lock Screen / StandBy accessory slots.
//

import WidgetKit
import SwiftUI

struct ElectionCountdownEntry: TimelineEntry {
    let date: Date
    let election: Election?
    /// Whole days left as of this entry's calendar day; 0 on election day.
    let daysRemaining: Int?
}

struct ElectionCountdownProvider: TimelineProvider {
    func placeholder(in context: Context) -> ElectionCountdownEntry {
        Self.entry(for: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (ElectionCountdownEntry) -> Void) {
        completion(Self.entry(for: .now))
    }

    /// One entry per day for the next week, each landing just after midnight,
    /// so the number rolls over on time without waking the extension daily.
    func getTimeline(in context: Context, completion: @escaping (Timeline<ElectionCountdownEntry>) -> Void) {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        var entries = [Self.entry(for: .now)]
        for offset in 1...7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) {
                entries.append(Self.entry(for: day.addingTimeInterval(60)))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    /// The directory stores election days as midnight UTC, while "today" for
    /// the person looking at the widget is their local calendar day — so the
    /// local day is re-expressed as a UTC date before asking the directory.
    static func entry(for date: Date) -> ElectionCountdownEntry {
        let local = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let anchored = utc.date(from: local) ?? date
        let election = ElectionDirectory.nextElection(forCountryID: "USA", on: anchored)
        return ElectionCountdownEntry(
            date: date,
            election: election,
            daysRemaining: election.map { ElectionDirectory.daysUntil($0, from: anchored) }
        )
    }
}

struct ElectionCountdownEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: ElectionCountdownEntry

    /// "Midterm Election" / "Presidential Election" — the directory's full
    /// office name is too long for any widget slot.
    private var shortName: String {
        guard let office = entry.election?.office else { return "" }
        if office.contains("Midterm") { return String(localized: "Midterm Election") }
        if office.contains("Presidential") { return String(localized: "Presidential Election") }
        return office
    }

    var body: some View {
        if let election = entry.election, let days = entry.daysRemaining {
            switch family {
            case .accessoryInline:
                Label(inlineText(days: days), systemImage: "checkmark.seal")
            case .accessoryCircular:
                circular(days: days)
            case .accessoryRectangular:
                rectangular(election: election, days: days)
            default:
                small(election: election, days: days)
            }
        } else {
            Text("No election scheduled")
                .font(.caption)
                .foregroundStyle(.secondary)
                .containerBackground(.fill.tertiary, for: .widget)
        }
    }

    private func inlineText(days: Int) -> String {
        days == 0
            ? String(localized: "Election Day is today")
            : String(localized: "\(days) days to Election Day")
    }

    private func circular(days: Int) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -2) {
                Text(days, format: .number)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                Text(days == 1 ? "day" : "days")
                    .font(.system(size: 9, weight: .semibold))
                    .textCase(.uppercase)
            }
            .padding(4)
        }
        .containerBackground(.clear, for: .widget)
    }

    private func rectangular(election: Election, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(shortName, systemImage: "checkmark.seal")
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .lineLimit(1)
                .widgetAccentable()
            Text(days == 0 ? String(localized: "Today") : String(localized: "\(days) days"))
                .font(.headline)
            Text(election.displayDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.clear, for: .widget)
    }

    private func small(election: Election, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(shortName, systemImage: "checkmark.seal.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
                .lineLimit(2)

            Spacer(minLength: 0)

            Text(days, format: .number)
                .font(.system(size: 52, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(days == 0
                 ? String(localized: "Election Day is today")
                 : (days == 1 ? String(localized: "day to go") : String(localized: "days to go")))
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(election.displayDate, format: .dateTime.month(.wide).day().year())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.background, for: .widget)
    }
}

struct ElectionCountdownWidget: Widget {
    let kind = "ElectionCountdownWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ElectionCountdownProvider()) { entry in
            ElectionCountdownEntryView(entry: entry)
        }
        .configurationDisplayName("Election Countdown")
        .description("Days until the next U.S. federal election.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

#Preview(as: .systemSmall) {
    ElectionCountdownWidget()
} timeline: {
    ElectionCountdownProvider.entry(for: .now)
}

#Preview(as: .accessoryCircular) {
    ElectionCountdownWidget()
} timeline: {
    ElectionCountdownProvider.entry(for: .now)
}
