//
//  DistrictMapLayoutPrimitives.swift
//  EagleEye
//
//  Layout and shape building blocks shared by the "Map" tab screen and its
//  detail sheets: the party fill palette, the corner-wrapping stack layout, and
//  the district-outline thumbnail shape. Extracted from DistrictMapView.swift,
//  no behavior change.
//

import SwiftUI
import CoreLocation

/// Party fill colors, shared between the map overlays and the detail sheets so
/// the swatch on a district's sheet matches its fill on the map.
enum DistrictMapPalette {
    static func color(for party: Party, dark: Bool) -> Color {
        guard dark else { return party.color }
        switch party {
        case .democrat: return Color(red: 0.40, green: 0.66, blue: 1.0)
        case .republican: return Color(red: 1.0, green: 0.40, blue: 0.38)
        case .independent: return party.color
        }
    }
}

/// Flows a vertical stack of subviews around a floating element pinned to the
/// top-trailing corner. The *first* subview is the floater; the rest stack down
/// the leading edge, staying narrow (leaving room for the floater) while they sit
/// beside it and reclaiming the full width once they clear the floater's bottom.
/// This gives a "text wraps around the outline" effect that neither `HStack` nor
/// `VStack` can produce on their own.
///
/// Because it flows its *direct* subviews individually, a section's header and
/// each of its rows must be passed as separate subviews (not wrapped in a
/// `VStack`) for the rows themselves — not just the whole section — to reclaim
/// the full width once they clear the floater. Tighter within-section spacing is
/// expressed per-row with `.flowGap(_:)`, which overrides the default `spacing`.
struct FloatingCornerLayout: Layout {
    /// Default vertical gap before a flowing subview, used when the subview does
    /// not specify its own `.flowGap(_:)`.
    var spacing: CGFloat = 4
    /// Horizontal gap kept between the flowing text and the floating element.
    var floatSpacing: CGFloat = 16

    private func floatSize(_ subviews: Subviews) -> CGSize {
        subviews.first?.sizeThatFits(.unspecified) ?? .zero
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let floater = floatSize(subviews)
        var y: CGFloat = 0
        for (index, sub) in subviews.dropFirst().enumerated() {
            if index > 0 { y += (sub[FlowGap.self] ?? spacing) }
            let inset = y < floater.height
            let availableWidth = inset ? max(0, width - floater.width - floatSpacing) : width
            y += sub.sizeThatFits(ProposedViewSize(width: availableWidth, height: nil)).height
        }
        return CGSize(width: width, height: max(y, floater.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let floater = floatSize(subviews)
        if let float = subviews.first {
            float.place(
                at: CGPoint(x: bounds.maxX - floater.width, y: bounds.minY),
                proposal: ProposedViewSize(floater)
            )
        }
        var y: CGFloat = 0
        for (index, sub) in subviews.dropFirst().enumerated() {
            if index > 0 { y += (sub[FlowGap.self] ?? spacing) }
            let inset = y < floater.height
            let availableWidth = inset ? max(0, bounds.width - floater.width - floatSpacing) : bounds.width
            let size = sub.sizeThatFits(ProposedViewSize(width: availableWidth, height: nil))
            sub.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + y),
                proposal: ProposedViewSize(width: availableWidth, height: size.height)
            )
            y += size.height
        }
    }
}

/// A per-subview override for the vertical gap `FloatingCornerLayout` leaves
/// before a flowing subview. `nil` means "use the layout's default `spacing`".
private struct FlowGap: LayoutValueKey {
    static let defaultValue: CGFloat? = nil
}

extension View {
    /// Overrides the gap `FloatingCornerLayout` leaves before this subview — used
    /// to hug a section's rows tightly under its header while sections stay
    /// separated by the layout's default spacing.
    func flowGap(_ gap: CGFloat) -> some View {
        layoutValue(key: FlowGap.self, value: gap)
    }
}

/// Draws a district's boundary rings scaled to fit within the shape's rect,
/// preserving aspect ratio — a small "thumbnail" copy of the outline shown on
/// the map.
struct DistrictOutlineShape: Shape {
    let rings: [[CLLocationCoordinate2D]]

    /// The width-to-height ratio of the outline as it's drawn (longitude
    /// compressed by cos(latitude), antimeridian unwrapped) — lets a caller size
    /// the frame to the outline's true proportions so there's no slack around it.
    static func aspectRatio(for rings: [[CLLocationCoordinate2D]]) -> CGFloat {
        let points = rings.flatMap { $0 }
        guard let minLat = points.map(\.latitude).min(),
              let maxLat = points.map(\.latitude).max(),
              let rawMinLon = points.map(\.longitude).min(),
              let rawMaxLon = points.map(\.longitude).max()
        else { return 1 }

        let crossesAntimeridian = rawMaxLon - rawMinLon > 180
        func unwrap(_ longitude: Double) -> Double {
            crossesAntimeridian && longitude < 0 ? longitude + 360 : longitude
        }
        let minLon = crossesAntimeridian ? points.map { unwrap($0.longitude) }.min()! : rawMinLon
        let maxLon = crossesAntimeridian ? points.map { unwrap($0.longitude) }.max()! : rawMaxLon

        let midLat = (minLat + maxLat) / 2
        let lonScale = max(cos(midLat * .pi / 180), .ulpOfOne)
        let latSpan = max(maxLat - minLat, .ulpOfOne)
        let lonSpan = max((maxLon - minLon) * lonScale, .ulpOfOne)
        return CGFloat(lonSpan / latSpan)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = rings.flatMap { $0 }
        guard let minLat = points.map(\.latitude).min(),
              let maxLat = points.map(\.latitude).max(),
              let rawMinLon = points.map(\.longitude).min(),
              let rawMaxLon = points.map(\.longitude).max()
        else { return path }

        // A boundary that crosses the antimeridian (e.g. Alaska, whose Aleutian
        // Islands run past 180° into positive longitude) has points on both
        // sides of the ±180 seam. Unwrap by shifting negative longitudes up by
        // 360° so the ring reads as one contiguous span.
        let crossesAntimeridian = rawMaxLon - rawMinLon > 180
        func unwrap(_ longitude: Double) -> Double {
            crossesAntimeridian && longitude < 0 ? longitude + 360 : longitude
        }
        let minLon = crossesAntimeridian ? points.map { unwrap($0.longitude) }.min()! : rawMinLon
        let maxLon = crossesAntimeridian ? points.map { unwrap($0.longitude) }.max()! : rawMaxLon

        // A degree of longitude spans less ground than a degree of latitude by a
        // factor of cos(latitude). Without this the outline is stretched
        // east-west and appears squashed vertically.
        let midLat = (minLat + maxLat) / 2
        let lonScale = max(cos(midLat * .pi / 180), .ulpOfOne)

        let latSpan = max(maxLat - minLat, .ulpOfOne)
        let lonSpan = max((maxLon - minLon) * lonScale, .ulpOfOne)
        let scale = min(rect.width / lonSpan, rect.height / latSpan)
        let originX = rect.minX + (rect.width - lonSpan * scale) / 2
        let originY = rect.minY + (rect.height - latSpan * scale) / 2

        func point(_ coordinate: CLLocationCoordinate2D) -> CGPoint {
            CGPoint(
                x: originX + (unwrap(coordinate.longitude) - minLon) * lonScale * scale,
                y: originY + (maxLat - coordinate.latitude) * scale
            )
        }

        // Soften only the corners: run straight along each edge until a short
        // distance from the vertex, then a small quad curve around it.
        let cornerCut: CGFloat = 1.5

        for ring in rings {
            let pts = ring.map(point)
            guard pts.count > 2 else {
                if let first = pts.first {
                    path.move(to: first)
                    for p in pts.dropFirst() { path.addLine(to: p) }
                    path.closeSubpath()
                }
                continue
            }

            // A point offset from `from` toward `to`, capped at half the segment
            // length so short edges never overshoot into artifacts.
            func offset(from a: CGPoint, toward b: CGPoint) -> CGPoint {
                let dx = b.x - a.x, dy = b.y - a.y
                let len = (dx * dx + dy * dy).squareRoot()
                guard len > 0 else { return a }
                let d = min(cornerCut, len / 2)
                return CGPoint(x: a.x + dx / len * d, y: a.y + dy / len * d)
            }

            let count = pts.count
            func entry(_ i: Int) -> CGPoint { offset(from: pts[i], toward: pts[(i + count - 1) % count]) }
            func exit(_ i: Int) -> CGPoint { offset(from: pts[i], toward: pts[(i + 1) % count]) }

            path.move(to: entry(0))
            for i in 0..<count {
                path.addQuadCurve(to: exit(i), control: pts[i])
                path.addLine(to: entry((i + 1) % count))
            }
            path.closeSubpath()
        }
        return path
    }
}
