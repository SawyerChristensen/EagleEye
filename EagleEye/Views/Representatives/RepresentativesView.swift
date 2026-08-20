//
//  RepresentativesView.swift
//  EagleEye
//
//  The left "Your Representatives" tab: the user's congressional delegation.
//

import SwiftUI
import UIKit

struct RepresentativesView: View {
    let representatives: [Representative]
    /// The user's state governor, shown at the bottom of the delegation list.
    var governor: Governor?
    /// True while the delegation is being resolved and there's nothing to show
    /// yet, so the grid shows a spinner instead of a blank screen.
    var isLoading: Bool = false
    /// A user-facing note when the delegation failed to load, shown under
    /// "No representatives found".
    var statusMessage: String? = nil
    /// Looks up the delegation for a manually entered ZIP code, offered as a
    /// recovery path when the delegation failed to load.
    var onSubmitZIP: ((String) async -> Void)? = nil
    /// Gates the State Legislature section, shown once a governor (and so a
    /// state) is known.
    var politicaPlusStore: PoliticaPlusStore

    private var senators: [Representative] {
        representatives.filter { $0.office == .senator }
    }

    private var houseMembers: [Representative] {
        representatives.filter { $0.office == .representative }
    }

    /// The delegation in display order: the most senior senator first, then
    /// the junior senator, then the House representative.
    private var orderedRepresentatives: [Representative] {
        senators.sorted { $0.tenureStart < $1.tenureStart } + houseMembers
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                RowDivider()
                    .padding(.horizontal)

                Group {
                    if representatives.isEmpty && isLoading {
                        ProgressView("Finding your representatives…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if representatives.isEmpty {
                        noRepresentativesFound
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                if !orderedRepresentatives.isEmpty {
                                    SectionSubheader(title: "In Congress")
                                }

                                ForEach(orderedRepresentatives.indices, id: \.self) { index in
                                    NavigationLink(value: orderedRepresentatives[index]) {
                                        RepresentativeRow(representative: orderedRepresentatives[index])
                                    }
                                    .buttonStyle(.plain)

                                    if index < orderedRepresentatives.count - 1 {
                                        RowDivider()
                                    }
                                }

                                if let governor {
                                    if !orderedRepresentatives.isEmpty {
                                        RowDivider()
                                            .padding(.top, 4)
                                            .padding(.bottom, 12)
                                    }

                                    SectionSubheader(title: "In \(governor.capitalCity)")

                                    NavigationLink(value: governor) {
                                        GovernorRow(governor: governor)
                                    }
                                    .buttonStyle(.plain)

                                    RowDivider()
                                        .padding(.top, 4)
                                        .padding(.bottom, 12)

                                    SectionSubheader(title: "State Legislature")

                                    PoliticaPlusGate(
                                        store: politicaPlusStore,
                                        title: "\(MapBoundary.stateName(for: governor.state)) Legislature",
                                        systemImage: "building.columns.fill"
                                    ) {
                                        NavigationLink(value: StateLegislatureDestination(state: governor.state)) {
                                            StateLegislatureRow(stateName: MapBoundary.stateName(for: governor.state))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    RowDivider()

                                    PoliticaPlusGate(
                                        store: politicaPlusStore,
                                        title: "\(MapBoundary.stateName(for: governor.state)) Legislature Bills",
                                        systemImage: "doc.text.fill"
                                    ) {
                                        NavigationLink(value: StateBillsDestination(state: governor.state)) {
                                            StateBillsRow(stateName: MapBoundary.stateName(for: governor.state))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
            .navigationTitle("Your Representatives")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Representative.self) { rep in
                RepresentativeDetailView(representative: rep)
            }
            .navigationDestination(for: Governor.self) { governor in
                GovernorDetailView(governor: governor)
            }
            .navigationDestination(for: LegislationRef.self) { bill in
                MemberBillDetailView(reference: bill)
            }
            .navigationDestination(for: StateLegislatureDestination.self) { destination in
                StateLegislatorsView(state: destination.state)
            }
            .navigationDestination(for: StateBillsDestination.self) { destination in
                StateBillsFeedView(state: destination.state)
            }
        }
    }

    /// Shown when the delegation failed to load (or came back empty), with a
    /// ZIP-code fallback since Apple's location can be fuzzed for privacy or
    /// otherwise resolve the wrong district.
    private var noRepresentativesFound: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("No representatives found")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let onSubmitZIP {
                VStack(spacing: 10) {
                    Text("On vacation? Type in your home zip code to find your representatives:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    ZIPCodeField(onSubmit: onSubmitZIP)
                }
            }
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Previous two-per-row grid layout
    //
    // Kept here in case we want to bring the grid back. Superseded by the
    // seniority-ordered list above.
    //
    // private var rows: [[Representative]] {
    //     chunked(senators, by: 2) + chunked(houseMembers, by: 2)
    // }
    //
    // private var gridBody: some View {
    //     ScrollView {
    //         VStack(spacing: 24) {
    //             ForEach(rows.indices, id: \.self) { index in
    //                 HStack(spacing: 0) {
    //                     ForEach(rows[index]) { rep in
    //                         NavigationLink(value: rep) {
    //                             RepresentativeGridCell(representative: rep)
    //                         }
    //                         .buttonStyle(.plain)
    //                         .frame(maxWidth: .infinity)
    //                     }
    //                 }
    //             }
    //         }
    //         .padding(.horizontal, 8)
    //         .padding(.vertical, 12)
    //     }
    // }
    //
    // /// Splits a list into sub-arrays of at most `size` elements.
    // private func chunked(_ reps: [Representative], by size: Int) -> [[Representative]] {
    //     stride(from: 0, to: reps.count, by: size).map {
    //         Array(reps[$0..<min($0 + size, reps.count)])
    //     }
    // }
}

/// A small uppercase label separating the congressional delegation from the
/// governor in the "Your Representatives" list, e.g. "In Congress" or
/// "In Sacramento".
struct SectionSubheader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A hairline matching `List`'s row separator. Plain SwiftUI `Divider()`
/// scales its height to a single native pixel, so on high-density displays it
/// renders visibly thinner than a `List`'s fixed 1pt separator; this stays a
/// consistent 1pt so the two styles read the same.
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(uiColor: .separator))
            .frame(height: 1)
    }
}

/// A single tappable representative in the list: a portrait with a party-color
/// glow beside the member's name and role. Also reused by the district map's
/// sheet to show the representative for a tapped district.
struct RepresentativeRow: View {
    let representative: Representative

    var body: some View {
        HStack(spacing: 16) {
            RepresentativePortrait(representative: representative, size: 80, style: .shadow)

            VStack(alignment: .leading, spacing: 3) {
                Text(representative.name)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                RoleDescriptionText(representative.roleDescription)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(representative.name), \(representative.roleDescription)")
        .accessibilityAddTraits(.isButton)
    }
}

/// A single tappable governor, styled the same as `RepresentativeRow` so the
/// governor reads as part of the same list.
struct GovernorRow: View {
    let governor: Governor

    var body: some View {
        HStack(spacing: 16) {
            GovernorPortrait(governor: governor, size: 80, style: .shadow)

            VStack(alignment: .leading, spacing: 3) {
                Text(governor.name)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                RoleDescriptionText(governor.roleDescription)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(governor.name), \(governor.roleDescription)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "State Legislature" row, styled to match `RepresentativeRow`/
/// `GovernorRow` even though it links to a whole roster rather than a single
/// person.
struct StateLegislatureRow: View {
    let stateName: String

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.accentColor.gradient)
                Image(systemName: "building.columns.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
            .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(stateName) Legislature")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("State senators & representatives")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stateName) Legislature, State senators & representatives")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "State Legislature Bills" row, styled to match
/// `StateLegislatureRow` even though it links to a bill feed rather than a
/// roster.
struct StateBillsRow: View {
    let stateName: String

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.accentColor.gradient)
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
            .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(stateName) Legislature Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the legislature")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stateName) Legislature Bills, Bills moving through the legislature")
        .accessibilityAddTraits(.isButton)
    }
}

/// The secondary "Senator, Democrat" / "Governor of California, Democrat"
/// line under a name in `RepresentativeRow` and `GovernorRow`. Stays on one
/// line; if it doesn't fit, the last ~14pt fades into transparency toward
/// the chevron instead of wrapping or ending in SwiftUI's "…". Text short
/// enough to fit renders with no fade at all.
///
/// A plain, compressible `Text` reports its own short natural width
/// whenever the string comfortably fits — that's indistinguishable, by
/// measurement alone, from "this is exactly the floor space available."
/// So the width `.background` reads off the base `Text` below is only
/// trustworthy as the true available width in the one case where the text
/// is actually being squeezed: when the string's true, unconstrained width
/// (computed directly from its `UIFont`) exceeds what got rendered. That
/// comparison is what gates the fade; otherwise the base renders plain and
/// un-faded, same as any other `Text`. Once gated on, the base is hidden
/// and a second copy takes over in `.overlay` (which, like `.background`,
/// can't influence the base's reported size): it draws the text at its own
/// natural width via `.fixedSize` and clips it to the measured floor
/// instead of letting `.lineLimit` truncate it with "…", so nothing but
/// the fade itself ever marks the cut point.
private struct RoleDescriptionText: View {
    let text: String

    @State private var isTruncated = false
    @State private var renderedWidth: CGFloat = 0

    init(_ text: String) {
        self.text = text
    }

    private static let uiFont = UIFont.preferredFont(forTextStyle: .body)
    private static let fadeWidth: CGFloat = 14

    private var fadeStart: CGFloat {
        guard renderedWidth > 0 else { return 1 }
        return max(0, 1 - Self.fadeWidth / renderedWidth)
    }

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .opacity(isTruncated ? 0 : 1)
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { measure(renderedWidth: proxy.size.width) }
                        .onChange(of: proxy.size.width) { _, newWidth in measure(renderedWidth: newWidth) }
                }
            }
            .overlay(alignment: .leading) {
                if isTruncated {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(width: renderedWidth, alignment: .leading)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: fadeStart),
                                    .init(color: .clear, location: 1),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                }
            }
    }

    private func measure(renderedWidth: CGFloat) {
        self.renderedWidth = renderedWidth
        let intrinsicWidth = (text as NSString).size(withAttributes: [.font: Self.uiFont]).width
        isTruncated = intrinsicWidth > renderedWidth
    }
}

// MARK: - Previous two-per-row grid cell
//
// Kept alongside the grid layout above in case we bring it back.
//
// private struct RepresentativeGridCell: View {
//     let representative: Representative
//
//     var body: some View {
//         VStack(spacing: 10) {
//             RepresentativePortrait(representative: representative, size: 120)
//
//             VStack(spacing: 3) {
//                 Text("\(representative.name) \(Image(systemName: "chevron.right"))")
//                     .font(.headline)
//                     .foregroundStyle(.primary)
//                     .multilineTextAlignment(.center)
//                 Text(representative.roleDescription)
//                     .font(.subheadline)
//                     .foregroundStyle(.secondary)
//                     .multilineTextAlignment(.center)
//             }
//         }
//     }
// }

/// How a portrait's party affiliation is indicated.
enum PortraitAccentStyle {
    /// A colored ring stroked around the portrait.
    case outline
    /// A soft colored glow behind the portrait, with no ring.
    case shadow
}

/// The member's official portrait, falling back to colored initials when no
/// image is available. Shared by the list and the profile screen.
struct RepresentativePortrait: View {
    let representative: Representative
    let size: CGFloat
    var style: PortraitAccentStyle = .outline

    private var partyColor: Color {
        switch representative.party {
        case .democrat: .blue
        case .republican: .red
        case .independent: .purple
        }
    }

    private var initials: String {
        representative.name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    var body: some View {
        Group {
            if let url = representative.portraitURL {
                CachedAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if style == .outline {
                Circle().strokeBorder(partyColor.opacity(0.6), lineWidth: 3)
            }
        }
        .shadow(
            color: style == .shadow ? partyColor.opacity(0.7) : .clear,
            radius: style == .shadow ? size * 0.12 : 0
        )
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(partyColor.gradient)
            Text(initials)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

/// A governor's official NGA headshot, falling back to colored initials when
/// no image is available. Mirrors `RepresentativePortrait`.
struct GovernorPortrait: View {
    let governor: Governor
    let size: CGFloat
    var style: PortraitAccentStyle = .outline

    private var partyColor: Color {
        switch governor.party {
        case .democrat: .blue
        case .republican: .red
        case .independent: .purple
        }
    }

    private var initials: String {
        governor.name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    var body: some View {
        Group {
            if let url = governor.portraitURL {
                CachedAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if style == .outline {
                Circle().strokeBorder(partyColor.opacity(0.6), lineWidth: 3)
            }
        }
        .shadow(
            color: style == .shadow ? partyColor.opacity(0.7) : .clear,
            radius: style == .shadow ? size * 0.12 : 0
        )
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(partyColor.gradient)
            Text(initials)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

#if DEBUG
#Preview {
    RepresentativesView(
        representatives: SampleData.representatives,
        governor: SampleData.governor,
        politicaPlusStore: PoliticaPlusStore()
    )
}
#endif
