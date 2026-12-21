//
//  RepresentativePortraits.swift
//  EagleEye
//
//  The circular portrait views shared by the "Your Representatives" list and
//  the profile/detail screens: an official headshot with a party-color accent,
//  falling back to colored initials when no image is available.
//

import SwiftUI

/// How a portrait is finished. Party is always a thin ring — a small, honest
/// data cue — never a tinted glow, which read as decoration and overpowered
/// the photo. The hero variant adds a neutral drop shadow for lift.
enum PortraitAccentStyle {
    /// A thin party-colored ring around the portrait (list rows, cards).
    case outline
    /// The ring plus a soft neutral shadow (profile headers).
    case elevated
}

/// The ring width that reads right at a given portrait size: 2pt on list
/// portraits, up to 3pt on the large profile hero.
func portraitRingWidth(for size: CGFloat) -> CGFloat {
    min(3, max(2, size * 0.035))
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
            Circle().strokeBorder(partyColor.opacity(0.7), lineWidth: portraitRingWidth(for: size))
        }
        .shadow(
            color: style == .elevated ? .black.opacity(0.18) : .clear,
            radius: style == .elevated ? size * 0.08 : 0,
            y: style == .elevated ? size * 0.03 : 0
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
            Circle().strokeBorder(partyColor.opacity(0.7), lineWidth: portraitRingWidth(for: size))
        }
        .shadow(
            color: style == .elevated ? .black.opacity(0.18) : .clear,
            radius: style == .elevated ? size * 0.08 : 0,
            y: style == .elevated ? size * 0.03 : 0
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
