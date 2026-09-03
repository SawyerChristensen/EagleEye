//
//  AustraliaParliamentServiceTests.swift
//  EagleEyeTests
//
//  Covers the parts of `AustraliaParliamentService` that don't need a live
//  network fixture: the "no bills source" contract (both bills calls throw
//  `.billsSourceUnavailable` — see the service header for why Australia has no
//  keyless federal bills feed) and the lenient `AustraliaParliamentDate`
//  parser. The TheyVoteForYou member / division decode seams are covered by a
//  later subtask once their DTO shapes are verified against that project's
//  published docs / jbuilder templates.
//

import XCTest
@testable import Politica

final class AustraliaParliamentServiceTests: XCTestCase {

    // MARK: - Bills: no keyless source

    func testRecentBillsThrowsBillsSourceUnavailable() async {
        let service = AustraliaParliamentService()
        do {
            _ = try await service.recentBills()
            XCTFail("recentBills() should throw: Australia has no keyless federal bills feed")
        } catch AustraliaParliamentService.ServiceError.billsSourceUnavailable {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBillDetailThrowsBillsSourceUnavailable() async {
        let service = AustraliaParliamentService()
        do {
            _ = try await service.billDetail(registerID: "C2024B00123")
            XCTFail("billDetail(registerID:) should throw: no bills source")
        } catch AustraliaParliamentService.ServiceError.billsSourceUnavailable {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBillsSourceUnavailableHasUserFacingMessage() {
        XCTAssertFalse(
            (AustraliaParliamentService.ServiceError.billsSourceUnavailable.errorDescription ?? "").isEmpty
        )
    }

    // MARK: - Date parsing

    func testParsesBareDate() {
        XCTAssertNotNil(AustraliaParliamentDate.parse("2024-11-27"))
    }

    func testParsesISOTimestamp() {
        XCTAssertNotNil(AustraliaParliamentDate.parse("2024-11-27T00:00:00Z"))
    }

    func testRejectsEmptyNilAndGarbage() {
        XCTAssertNil(AustraliaParliamentDate.parse(nil))
        XCTAssertNil(AustraliaParliamentDate.parse(""))
        XCTAssertNil(AustraliaParliamentDate.parse("not a date"))
        XCTAssertNil(AustraliaParliamentDate.parse("2024-13-99"))
    }
}
