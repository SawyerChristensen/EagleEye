//
//  MemberShareLink.swift
//  EagleEye
//
//  The share-sheet toolbar button shown on the minimal international and state
//  legislator profile screens (UK / Canada / Ireland / Australia / Germany
//  members, and `StateLegislatorDetailView`). Mirrors `BillShareLink`: there is
//  no `eagleeye://` deep-link host for these members (see `AppDeepLink`), so it
//  shares the member's name and a one-line role/party/constituency summary, plus
//  the provider's public profile page when one is available — falling back to a
//  text-only share when it is nil. `ShareLink` is self-labeling for VoiceOver,
//  so no extra `.accessibilityLabel` is needed.
//

import SwiftUI

struct MemberShareLink: View {
    let name: String
    let summary: String
    let url: URL?

    var body: some View {
        if let url {
            ShareLink(item: url, subject: Text(name), message: Text(summary))
        } else {
            ShareLink(item: "\(name)\n\(summary)")
        }
    }
}
