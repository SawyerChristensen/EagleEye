//
//  IrelandMember.swift
//  EagleEye
//
//  A member of the Oireachtas (the Irish Parliament), tracked separately from
//  `Representative` — and from `UKMember` / `CanadaMember` — since the Oireachtas
//  publishes its roster through `api.oireachtas.ie`, keyed by a stable string
//  "memberCode", carrying an Irish party name and (for TDs) a Dáil constituency
//  rather than any of the Congress.gov fields `Representative` is built around.
//
//  Scaffolding for the "implement Politica for Ireland" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet — that is a
//  later subtask on the standing "another country" task.
//

import Foundation

/// A house of the Oireachtas. The Dáil is directly elected and drives everything
/// the app currently needs; the Seanad is indirectly elected (vocational panels,
/// university seats, Taoiseach nominees) and is kept here only so a member can
/// say which house it sits in.
enum IrelandHouse: String, Codable, Hashable {
    case dail
    case seanad

    /// The `chamber` query value `api.oireachtas.ie` expects for this house.
    var apiCode: String { rawValue }

    /// e.g. "Dáil Éireann".
    var displayName: String {
        switch self {
        case .dail: "Dáil Éireann"
        case .seanad: "Seanad Éireann"
        }
    }

    /// The title a member of this house holds ("TD" — Teachta Dála — or "Senator").
    var memberTitle: String {
        switch self {
        case .dail: "TD"
        case .seanad: "Senator"
        }
    }

    /// Maps the API's house-code strings ("dail" / "seanad") onto the enum,
    /// defaulting to the Dáil.
    init(code: String?) {
        self = code?.lowercased().contains("seanad") == true ? .seanad : .dail
    }
}

/// A sitting member of the Oireachtas — a Dáil TD or a Seanad Senator.
struct IrelandMember: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    /// The party name as the Oireachtas reports it, e.g. "Fianna Fáil",
    /// "Fine Gael", "Sinn Féin", "Independent" — a raw string rather than an
    /// enum, matching how `UKMember` / `CanadaMember` keep their party lists.
    let party: String
    let house: IrelandHouse
    /// The Dáil constituency the member represents; `nil` for senators, who are
    /// elected by panels or university electorates rather than a geographic seat.
    let constituency: String?
    /// When the member's current spell in this house began.
    let membershipStart: Date?
    /// The Oireachtas' stable identifier for this person
    /// (e.g. "Grace-Boland.D.2024-11-29"), usable to fetch further per-member
    /// detail later.
    let memberCode: String

    init(
        id: UUID = UUID(),
        name: String,
        party: String,
        house: IrelandHouse = .dail,
        constituency: String? = nil,
        membershipStart: Date? = nil,
        memberCode: String
    ) {
        self.id = id
        self.name = name
        self.party = party
        self.house = house
        self.constituency = constituency
        self.membershipStart = membershipStart
        self.memberCode = memberCode
    }

    /// e.g. "TD · Dublin Fingal West (Fine Gael)" or "Senator (Independent)".
    var roleDescription: String {
        if let constituency, !constituency.isEmpty {
            return "\(house.memberTitle) · \(constituency) (\(party))"
        }
        return "\(house.memberTitle) (\(party))"
    }

    /// The member's public profile on `oireachtas.ie`, keyed by the same
    /// `memberCode` this model already carries.
    var publicProfileURL: URL? {
        guard let code = memberCode.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "https://www.oireachtas.ie/en/members/member/\(code)/")
    }
}
