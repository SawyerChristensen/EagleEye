//
//  RepresentativeListRows.swift
//  EagleEye
//
//  The row views and section subheaders that make up the "Your
//  Representatives" list in `RepresentativesView`. Extracted here so the
//  screen file stays focused on layout and navigation.
//

import SwiftUI
import UIKit

/// A small uppercase label separating the congressional delegation from the
/// governor in the "Your Representatives" list, e.g. "In Congress" or
/// "In Sacramento".
struct SectionSubheader: View {
    private let label: Text

    /// Localized header text (the common case — a fixed literal like
    /// "In Congress" that belongs in the String Catalog).
    init(title: LocalizedStringKey) {
        label = Text(title)
    }

    /// Header text that is already a resolved runtime string (e.g. a
    /// chamber's `displayName`), passed through verbatim.
    init(verbatim title: String) {
        label = Text(verbatim: title)
    }

    var body: some View {
        label
            .textCase(.uppercase)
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
    /// How often this member voted the user's way, shown as a small ring at the
    /// trailing edge. `nil` (the default, and what the map passes) hides it.
    var alignment: AlignmentScore? = nil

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

            if let percent = alignment?.percent {
                AlignmentRing(percent: percent, diameter: 44, lineWidth: 5)
            }

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityText: String {
        let base = "\(representative.name), \(representative.roleDescription)"
        guard let percent = alignment?.percent else { return base }
        return base + ", " + String(localized: "votes your way \(percent) percent of the time", comment: "VoiceOver suffix on a representative's row. Placeholder is a whole-number percentage.")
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

/// The unlocked "UK Parliament" row, styled to match `StateLegislatureRow`
/// even though it links to a national legislature roster rather than a state's.
struct UKMembersRow: View {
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
                Text("UK Parliament")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Commons & Lords")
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
        .accessibilityLabel("UK Parliament, Members of the Commons and Lords")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "UK Parliament Bills" row, styled to match `StateBillsRow`
/// even though it links to a national bill feed rather than a state's.
struct UKBillsRow: View {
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
                Text("UK Parliament Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through Parliament")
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
        .accessibilityLabel("UK Parliament Bills, Bills moving through Parliament")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Canada" row, styled to match `UKMembersRow` even though it
/// links to the House of Commons roster.
struct CanadaMembersRow: View {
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
                Text("Parliament of Canada")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the House of Commons")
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
        .accessibilityLabel("Parliament of Canada, Members of the House of Commons")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Canada Bills" row, styled to match `UKBillsRow` even though it
/// links to a national bill feed rather than the UK's.
struct CanadaBillsRow: View {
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
                Text("Parliament of Canada Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through Parliament")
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
        .accessibilityLabel("Parliament of Canada Bills, Bills moving through Parliament")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Ireland" row, styled to match `CanadaMembersRow` even though it
/// links to the bicameral Oireachtas roster (Dáil & Seanad).
struct IrelandMembersRow: View {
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
                Text("Oireachtas Éireann")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Dáil & Seanad")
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
        .accessibilityLabel("Oireachtas Éireann, Members of the Dáil and Seanad")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Ireland Bills" row, styled to match `CanadaBillsRow` even though
/// it links to a national bill feed rather than Canada's.
struct IrelandBillsRow: View {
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
                Text("Oireachtas Éireann Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Oireachtas")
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
        .accessibilityLabel("Oireachtas Éireann Bills, Bills moving through the Oireachtas")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Australia" row, styled to match `IrelandMembersRow` even though
/// it links to the bicameral Commonwealth Parliament roster (House & Senate).
struct AustraliaMembersRow: View {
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
                Text("Parliament of Australia")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the House & Senate")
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
        .accessibilityLabel("Parliament of Australia, Members of the House and Senate")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Australia Bills" row, styled to match `IrelandBillsRow` even
/// though it links to a national bill feed rather than Ireland's.
struct AustraliaBillsRow: View {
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
                Text("Parliament of Australia Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Parliament")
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
        .accessibilityLabel("Parliament of Australia Bills, Bills moving through the Parliament")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Germany" row, styled to match `AustraliaMembersRow` even though
/// it links to the Bundestag-only roster (the Bundesrat is out of scope).
struct GermanyMembersRow: View {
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
                Text("Deutscher Bundestag")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Bundestag")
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
        .accessibilityLabel("Deutscher Bundestag, Members of the Bundestag")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Germany Bills" row, styled to match `AustraliaBillsRow` even
/// though it links to a national bill feed rather than Australia's.
struct GermanyBillsRow: View {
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
                Text("Deutscher Bundestag Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Bundestag")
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
        .accessibilityLabel("Deutscher Bundestag Bills, Bills moving through the Bundestag")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Brazil" row, styled to match `GermanyMembersRow` even though it
/// links to the Câmara dos Deputados-only roster (the Senado Federal is out of
/// scope).
struct BrazilMembersRow: View {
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
                Text("Câmara dos Deputados")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Câmara dos Deputados")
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
        .accessibilityLabel("Câmara dos Deputados, Members of the Câmara dos Deputados")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Brazil Bills" row, styled to match `GermanyBillsRow` even
/// though it links to a national bill feed rather than Germany's.
struct BrazilBillsRow: View {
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
                Text("Câmara dos Deputados Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Câmara dos Deputados")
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
        .accessibilityLabel("Câmara dos Deputados Bills, Bills moving through the Câmara dos Deputados")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Netherlands" row, styled to match `BrazilMembersRow` even
/// though it links to the Tweede Kamer-only roster (the Eerste Kamer is out of
/// scope).
struct NetherlandsMembersRow: View {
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
                Text("Tweede Kamer")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Tweede Kamer")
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
        .accessibilityLabel("Tweede Kamer, Members of the Tweede Kamer")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Netherlands Bills" row, styled to match `BrazilBillsRow` even
/// though it links to a national bill feed rather than Brazil's.
struct NetherlandsBillsRow: View {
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
                Text("Tweede Kamer Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Tweede Kamer")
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
        .accessibilityLabel("Tweede Kamer Bills, Bills moving through the Tweede Kamer")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Sweden" row, styled to match `NetherlandsMembersRow` even
/// though it links to the unicameral Riksdag roster (Sweden has no upper
/// chamber).
struct SwedenMembersRow: View {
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
                Text("Riksdag")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Riksdag")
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
        .accessibilityLabel("Riksdag, Members of the Riksdag")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Sweden Bills" row, styled to match `NetherlandsBillsRow` even
/// though it links to a national bill feed rather than the Netherlands'.
struct SwedenBillsRow: View {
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
                Text("Riksdag Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Riksdag")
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
        .accessibilityLabel("Riksdag Bills, Bills moving through the Riksdag")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Norway" row, styled to match `SwedenMembersRow` — it links to
/// the unicameral Storting roster (Norway has had no upper chamber since the
/// Odelsting/Lagting split was abolished in 2009).
struct NorwayMembersRow: View {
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
                Text("Storting")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Storting")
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
        .accessibilityLabel("Storting, Members of the Storting")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "Norway Bills" row, styled to match `SwedenBillsRow`; it links
/// to the Storting's national legislation feed.
struct NorwayBillsRow: View {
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
                Text("Storting Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Storting")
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
        .accessibilityLabel("Storting Bills, Bills moving through the Storting")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "France" row, styled to match `NorwayMembersRow` — it links to
/// the Assemblée nationale roster (France's lower house; the Sénat is a
/// deferred upper chamber, so there is no house picker).
struct FranceMembersRow: View {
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
                Text("Assemblée nationale")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Members of the Assemblée nationale")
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
        .accessibilityLabel("Assemblée nationale, Members of the Assemblée nationale")
        .accessibilityAddTraits(.isButton)
    }
}

/// The unlocked "France Bills" row, styled to match `NorwayBillsRow`; it links
/// to the Assemblée nationale's national legislation feed.
struct FranceBillsRow: View {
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
                Text("Assemblée nationale Bills")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bills moving through the Assemblée nationale")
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
        .accessibilityLabel("Assemblée nationale Bills, Bills moving through the Assemblée nationale")
        .accessibilityAddTraits(.isButton)
    }
}

/// The single always-visible row that opens the "Other Legislatures" hub
/// (`OtherLegislaturesView`), styled to match the country rows it replaced at
/// the bottom of the delegation list.
struct OtherLegislaturesRow: View {
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.accentColor.gradient)
                Image(systemName: "globe")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
            .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 3) {
                Text("Other Legislatures")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("National legislatures around the world")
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
        .accessibilityLabel("Other Legislatures, National legislatures around the world")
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
// Kept alongside the grid layout in `RepresentativesView` in case we bring
// it back.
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
