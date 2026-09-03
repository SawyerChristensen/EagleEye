//
//  AppDeepLink.swift
//  EagleEye
//
//  Parses the app's `eagleeye://` URL scheme into a typed destination. The
//  scheme is used by the home-screen widget's tap target and by the ShareLink
//  on bill and representative detail screens, so a shared link reopens the app
//  straight to that content. Keeping the parsing here (rather than inline in
//  `ContentView`) keeps the two hosts — and any added later — readable.
//

import Foundation

/// A destination addressed by an `eagleeye://` URL.
enum AppDeepLink: Equatable {
    /// `eagleeye://bill?congress=…&type=…&number=…` — the top-bill widget's tap
    /// target and the bill detail share sheet.
    case bill(LegislationRef)

    /// `eagleeye://representative?bioguide=…` — the representative detail share
    /// sheet. Only members of the U.S. Congress are addressable today; state
    /// legislators and the international legislatures have no deep-link host
    /// yet. Resolved against the nationwide House/Senate roster, so the link
    /// opens for any sitting member, not just the recipient's own delegation.
    case representative(bioguideID: String)

    init?(url: URL) {
        guard url.scheme == "eagleeye",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).compactMap { item in
            item.value.map { (item.name, $0) }
        })

        switch url.host {
        case "bill":
            guard let congressString = query["congress"], let congress = Int(congressString),
                  let type = query["type"], let number = query["number"] else { return nil }
            self = .bill(LegislationRef(congress: congress, type: type, number: number, title: ""))
        case "representative":
            guard let bioguide = query["bioguide"], !bioguide.isEmpty else { return nil }
            self = .representative(bioguideID: bioguide)
        default:
            return nil
        }
    }
}
