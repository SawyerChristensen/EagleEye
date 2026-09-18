//
//  ContactScript.swift
//  EagleEye
//
//  Builds the short script a constituent can read when calling (or paste when
//  writing to) a member of Congress about a bill. Pure string assembly, kept
//  out of the view so the wording rules are testable.
//

import Foundation

enum ContactScript {
    /// Whether a member still has a vote ahead of them on the bill, which
    /// decides between an "please vote…" ask and an after-the-fact message.
    enum Timing: Equatable {
        /// The member's chamber hasn't held its final vote on the bill yet.
        case beforeVote
        /// The member's chamber has already acted (or the bill is finished).
        case afterVote
    }

    /// The chamber a member sits in.
    static func chamber(of representative: Representative) -> Chamber {
        representative.office == .senator ? .senate : .house
    }

    /// Whether `representative` can still vote on `bill`. A bill that has died,
    /// reached the president, or become law has no votes left for anyone.
    static func timing(for representative: Representative, on bill: Bill) -> Timing {
        guard !bill.failed else { return .afterVote }
        let memberChamber = chamber(of: representative)
        switch bill.status {
        case .introduced, .inCommittee:
            // Neither chamber has voted; the other chamber's members will get
            // their turn too, so everyone is still ahead of the vote.
            return .beforeVote
        case .passedHouse:
            return memberChamber == .senate ? .beforeVote : .afterVote
        case .passedSenate:
            return memberChamber == .house ? .beforeVote : .afterVote
        case .toPresident, .enacted:
            return .afterVote
        }
    }

    /// Whether the member's chamber is the one the bill is sitting in right
    /// now, so the sheet can flag who's most worth calling first.
    static func isUpNext(_ representative: Representative, on bill: Bill) -> Bool {
        guard !bill.failed else { return false }
        let memberChamber = chamber(of: representative)
        switch bill.status {
        case .introduced, .inCommittee: return memberChamber == bill.chamber
        case .passedHouse: return memberChamber == .senate
        case .passedSenate: return memberChamber == .house
        case .toPresident, .enacted: return false
        }
    }

    /// "Senator Wyden" / "Representative Bonamici" / "Delegate Norton".
    static func salutation(for representative: Representative) -> String {
        let surname = MemberVote.lastName(fromDisplayName: representative.name)
        let title = String(localized: String.LocalizationValue(representative.officeTitle))
        return "\(title) \(surname)"
    }

    /// The bill as it should be named aloud: its name plus its measure code
    /// when there is one, e.g. "the PROOF Act (H.R. 10326)".
    static func billReference(for bill: Bill) -> String {
        guard let code = bill.displayCode else { return bill.displayName }
        return "\(bill.displayName) (\(code))"
    }

    /// The full script. `callerName` and `callerPlace` fall back to bracketed
    /// blanks so the text still reads as a fill-in template without them.
    static func script(
        bill: Bill,
        representative: Representative,
        stance: BillStance?,
        callerName: String,
        callerPlace: String
    ) -> String {
        let name = callerName.trimmingCharacters(in: .whitespaces).isEmpty
            ? String(localized: "[your name]", comment: "Blank in a call script where the caller says their own name.")
            : callerName.trimmingCharacters(in: .whitespaces)
        let place = callerPlace.trimmingCharacters(in: .whitespaces).isEmpty
            ? String(localized: "[your city or ZIP code]", comment: "Blank in a call script where the caller says where they live.")
            : callerPlace.trimmingCharacters(in: .whitespaces)
        let member = salutation(for: representative)
        let reference = billReference(for: bill)

        let opening = String(localized: "Hello, my name is \(name) and I'm a constituent from \(place).", comment: "First line of a script for calling a member of Congress. Placeholders: caller's name, caller's city or ZIP.")

        let ask: String
        switch (timing(for: representative, on: bill), stance) {
        case (.beforeVote, .support?):
            ask = String(localized: "I'm calling to ask \(member) to vote YES on \(reference).", comment: "Call-script ask when the caller supports a bill the member can still vote on. Placeholders: member (e.g. Senator Wyden), bill name.")
        case (.beforeVote, .oppose?):
            ask = String(localized: "I'm calling to ask \(member) to vote NO on \(reference).", comment: "Call-script ask when the caller opposes a bill the member can still vote on. Placeholders: member, bill name.")
        case (.beforeVote, nil):
            ask = String(localized: "I'm calling to share my views on \(reference) and to ask where \(member) stands on it.", comment: "Call-script ask when the caller hasn't picked a stance. Placeholders: bill name, member.")
        case (.afterVote, .support?):
            ask = String(localized: "I'm calling about \(reference). I support this bill, and I'd like \(member) to know that.", comment: "Call-script message after the member's chamber already voted, caller supports. Placeholders: bill name, member.")
        case (.afterVote, .oppose?):
            ask = String(localized: "I'm calling about \(reference). I oppose this bill, and I'd like \(member) to know that.", comment: "Call-script message after the member's chamber already voted, caller opposes. Placeholders: bill name, member.")
        case (.afterVote, nil):
            ask = String(localized: "I'm calling about \(reference) and would like to share my views with \(member).", comment: "Call-script message after the member's chamber already voted, no stance. Placeholders: bill name, member.")
        }

        let closing = String(localized: "Thank you for your time.", comment: "Last line of a script for calling a member of Congress.")
        return [opening, ask, closing].joined(separator: " ")
    }

    /// A `tel:` URL for an office phone number, digits only. `nil` when the
    /// number has too few digits to be dialable.
    static func phoneURL(for phone: String?) -> URL? {
        guard let phone else { return nil }
        let digits = phone.filter(\.isNumber)
        guard digits.count >= 10 else { return nil }
        return URL(string: "tel:\(digits)")
    }
}
