//
//  VotingSiteDetailSheet.swift
//  EagleEye
//
//  The sheet opened by tapping an early-voting dot on the map: what and where
//  the site is, when it's open, how far it is, and a button into Apple Maps.
//  The map's own `.sheet` chrome (detents, drag indicator) is applied by
//  `DistrictMapView`, like the district and state sheets.
//

import CoreLocation
import SwiftUI

struct VotingSiteDetailSheet: View {
    let location: VotingLocation
    /// Where to measure the distance from; `nil` hides the distance rather
    /// than guessing.
    let origin: CLLocationCoordinate2D?

    @ScaledMetric(relativeTo: .title2) private var iconDiameter: CGFloat = 44

    private var kindBadge: String {
        location.kind == .earlyVote
            ? String(localized: "Early voting", comment: "Badge on a voting location row: an early-voting site.")
            : String(localized: "Drop box", comment: "Badge on a voting location row: a ballot drop box.")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: location.kind == .earlyVote ? "mappin.and.ellipse" : "tray.and.arrow.down.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: iconDiameter, height: iconDiameter)
                        .background(Color.green.gradient, in: .circle)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(location.name ?? location.kindDescription)
                            .font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)

                        HStack(spacing: 8) {
                            Text(kindBadge)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.quaternary, in: .capsule)
                            if let distance = location.distanceDescription(from: origin) {
                                Text(distance)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text(location.address)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "location")
                    }
                    if let hours = location.hours {
                        Label {
                            Text(hours)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "clock")
                        }
                    }
                    if let window = location.openWindowDescription {
                        Label {
                            Text(window)
                        } icon: {
                            Image(systemName: "calendar")
                        }
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)

                if let url = location.appleMapsURL {
                    Link(destination: url) {
                        Label("Open in Maps", systemImage: "arrow.triangle.turn.up.right.circle.fill")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
            .padding(20)
            .padding(.top, 8)
            .readableContentWidth()
        }
        .presentationBackground(Color(.systemBackground))
    }
}

#if DEBUG
#Preview {
    VotingSiteDetailSheet(
        location: SampleData.votingFeed(around: .init(latitude: 40.31, longitude: -112.005)).locations[0],
        origin: .init(latitude: 40.31, longitude: -112.005)
    )
}
#endif
