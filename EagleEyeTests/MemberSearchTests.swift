//
//  MemberSearchTests.swift
//  EagleEyeTests
//
//  Pins `MemberSearch.results`: every term must match (name, state code or full
//  name, party, title), case- and accent-insensitively; a lone letter means
//  party rather than "contains that letter"; the chamber scope filters; an
//  empty query returns everyone; and results come back senators first, then by
//  state, district and name.
//

import Testing
import Foundation
@testable import Politica

struct MemberSearchTests {

    private func member(_ name: String, _ party: Party, _ office: Office, _ state: String, district: Int? = nil) -> Representative {
        Representative(name: name, party: party, office: office, state: state, district: district, officeLatitude: 0, officeLongitude: 0)
    }

    private var roster: [Representative] {
        [
            member("Suzanne Bonamici", .democrat, .representative, "OR", district: 1),
            member("Cliff Bentz", .republican, .representative, "OR", district: 2),
            member("Ted Cruz", .republican, .senator, "TX"),
            member("Ron Wyden", .democrat, .senator, "Oregon"),
            member("Angus King", .independent, .senator, "ME"),
            member("Nydia Velázquez", .democrat, .representative, "NY", district: 7),
        ]
    }

    private func names(_ query: String, _ scope: MemberSearch.Scope = .all) -> [String] {
        MemberSearch.results(in: roster, query: query, scope: scope).map(\.name)
    }

    @Test func emptyQueryReturnsEveryoneSenatorsFirstThenByState() {
        #expect(names("") == ["Angus King", "Ron Wyden", "Ted Cruz", "Nydia Velázquez", "Suzanne Bonamici", "Cliff Bentz"])
    }

    @Test func matchesNamesIgnoringCaseAndAccents() {
        #expect(names("WYDEN") == ["Ron Wyden"])
        #expect(names("velazquez") == ["Nydia Velázquez"])
    }

    @Test func matchesStateByCodeOrFullName() {
        // The rosters carry a state as either a code or a full name.
        #expect(names("oregon") == ["Ron Wyden", "Suzanne Bonamici", "Cliff Bentz"])
        #expect(names("texas") == ["Ted Cruz"])
    }

    /// As substrings, "ca" is inside "republican" and "or" inside "senator".
    @Test func stateCodesMatchOnlyThatState() {
        #expect(names("or") == ["Ron Wyden", "Suzanne Bonamici", "Cliff Bentz"])
        #expect(names("tx") == ["Ted Cruz"])
        #expect(names("me") == ["Angus King"])
        #expect(names("ca").isEmpty)                 // no Californians here — and no Republicans
        #expect(names("in").isEmpty)                 // not "independent"
    }

    @Test func termsMatchWordPrefixesNotSubstrings() {
        #expect(names("bon") == ["Suzanne Bonamici"])
        #expect(names("ami").isEmpty)                // mid-word
        #expect(names("dem") == ["Ron Wyden", "Nydia Velázquez", "Suzanne Bonamici"])
    }

    @Test func everyTermMustMatch() {
        #expect(names("oregon bentz") == ["Cliff Bentz"])
        #expect(names("texas wyden").isEmpty)
    }

    @Test func aLoneLetterMeansParty() {
        #expect(names("i") == ["Angus King"])
        #expect(names("r oregon") == ["Cliff Bentz"])
        #expect(names("republican") == ["Ted Cruz", "Cliff Bentz"])
    }

    @Test func scopeFiltersByChamber() {
        #expect(names("oregon", .senate) == ["Ron Wyden"])
        #expect(names("oregon", .house) == ["Suzanne Bonamici", "Cliff Bentz"])
        #expect(names("senator") == ["Angus King", "Ron Wyden", "Ted Cruz"])
    }
}
