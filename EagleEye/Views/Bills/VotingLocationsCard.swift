//
//  VotingLocationsCard.swift
//  EagleEye
//
//  "Voting near you" — the three early-voting sites or ballot drop boxes
//  closest to the user, shown in the home briefing while an election is close.
//
//  Distance is the organising idea here precisely because it is *valid* here:
//  early-voting sites and drop boxes are county-wide in the states that offer
//  them, so any one of them works and "closest" is a real answer. The Election
//  Day polling place is the opposite — assigned by precinct — so it gets a
//  link to the state's own finder at the foot of the card and never a distance.
//  `VotingLocation` carries the longer note on why that line matters.
//

import CoreLocation
import SwiftUI

struct VotingLocationsCard: View {
    let feed: VotingLocationFeed
    let origin: CLLocationCoordinate2D

    /// Matches `ElectionCountdownCard.tileSide` so every briefing row's text
    /// starts on the same vertical line.
    @ScaledMetric(relativeTo: .title) private var columnWidth: CGFloat = 48
    @ScaledMetric(relativeTo: .title3) private var iconDiameter: CGFloat = 36

    /// How many sites the card lists. The feed carries every site in the
    /// jurisdiction (the map draws them all); the card keeps to the closest
    /// few, which is the question it answers.
    static let maxRows = 3

    /// The rows actually shown: the `maxRows` sites nearest the user.
    private var nearestLocations: [VotingLocation] {
        feed.locations.nearest(Self.maxRows, to: origin)
    }

    /// Nothing to say when there are no sites and no mail-only explanation for
    /// the absence; the briefing drops the card entirely rather than show a
    /// header over blank space.
    var hasContent: Bool { !nearestLocations.isEmpty || feed.isMailOnly }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: iconDiameter, height: iconDiameter)
                    .background(Color.green.gradient, in: .circle)
                    .frame(width: columnWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Voting near you")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Early voting sites and ballot drop boxes — any one in your county works.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if feed.isMailOnly {
                Text("Your precinct votes entirely by mail, so there are no in-person sites to list.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, columnWidth + 12)
            }

            ForEach(Array(nearestLocations.enumerated()), id: \.element.id) { index, location in
                VotingLocationRow(location: location, origin: origin, rank: index + 1, columnWidth: columnWidth)
            }

            if let finder = feed.officialFinderURL, let url = URL(string: finder) {
                Divider()
                    .padding(.leading, columnWidth + 12)
                Link(destination: url) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Voting on Election Day?")
                                .font(.caption.weight(.semibold))
                            // The honest framing: we can't compute this one, and
                            // the reason is worth one line rather than a silent
                            // hand-off.
                            Text("Your polling place depends on your precinct — look it up officially.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, columnWidth + 12)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Row

private struct VotingLocationRow: View {
    let location: VotingLocation
    let origin: CLLocationCoordinate2D
    let rank: Int
    let columnWidth: CGFloat

    /// Straight-line distance in the viewer's own units, shared with the
    /// map's site sheet.
    private var distanceText: String? { location.distanceDescription(from: origin) }

    /// Apple Maps at the site, shared with the map's callout button.
    private var mapsURL: URL? { location.appleMapsURL }

    var body: some View {
        let content = HStack(alignment: .top, spacing: 12) {
            Text("\(rank)")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: columnWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(location.name ?? location.address)
                        .font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let distanceText {
                        Text(distanceText)
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                if location.name != nil {
                    Text(location.address)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    Text(location.kind == .earlyVote
                         ? String(localized: "Early voting", comment: "Badge on a voting location row: an early-voting site.")
                         : String(localized: "Drop box", comment: "Badge on a voting location row: a ballot drop box."))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: .capsule)

                    if let hours = location.hours {
                        Text(hours)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 1)
            }
        }

        if let mapsURL {
            Link(destination: mapsURL) { content }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityHint(Text("Opens in Maps", comment: "Accessibility hint for a voting location row."))
        } else {
            content.accessibilityElement(children: .combine)
        }
    }

    private var accessibilityLabel: Text {
        var parts = [location.name ?? location.address]
        if let distanceText { parts.append(distanceText) }
        if let hours = location.hours { parts.append(hours) }
        return Text(parts.joined(separator: ", "))
    }
}

#Preview {
    VotingLocationsCard(
        feed: VotingLocationFeed(
            locations: [
                .init(kind: .earlyVote, name: "Eagle Mountain Library", address: "1650 E Stagecoach Run, Eagle Mountain, UT 84005",
                      latitude: 40.3141, longitude: -112.0069, hours: "Mon–Fri 8am–5pm", startDate: nil, endDate: nil),
                .init(kind: .dropBox, name: "Eagle Mountain City Hall", address: "1650 E Stagecoach Run, Eagle Mountain, UT 84005",
                      latitude: 40.3155, longitude: -112.0100, hours: "Open 24 hours", startDate: nil, endDate: nil),
            ],
            isMailOnly: false,
            officialFinderURL: "https://vote.utah.gov",
            electionName: "U.S. Midterm General Election"
        ),
        origin: .init(latitude: 40.3100, longitude: -112.0050)
    )
    .padding(12)
    .cardBackground()
    .padding()
}
