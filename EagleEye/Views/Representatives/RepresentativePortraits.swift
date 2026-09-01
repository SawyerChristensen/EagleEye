//
//  RepresentativePortraits.swift
//  EagleEye
//
//  The circular portrait views shared by the "Your Representatives" list and
//  the profile/detail screens: an official headshot with a party-color accent,
//  falling back to colored initials when no image is available.
//

import SwiftUI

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
