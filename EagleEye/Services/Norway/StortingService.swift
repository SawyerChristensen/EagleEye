//
//  StortingService.swift
//  EagleEye
//
//  A thin client for the Storting (Norway's unicameral national parliament) via
//  its official open-data API at `data.stortinget.no/eksport`, mirroring how
//  `CongressService` consumes Congress.gov and how `RiksdagService` /
//  `TweedeKamerService` / `BrazilCongressService` / `OireachtasService` consume
//  their national sources. The API is keyless (no key plumbing, like the UK /
//  Ireland / Brazil / Dutch / Swedish clients) and returns JSON when asked with
//  `?format=json`.
//
//  ---------------------------------------------------------------------------
//  Endpoints used
//  ---------------------------------------------------------------------------
//    • /dagensrepresentanter — today's sitting roster (`dagensrepresentanter_liste`):
//                              `id`, `fornavn` + `etternavn`, `kjoenn`,
//                              `foedselsdato`, nested `parti` (`{id, navn}`) and
//                              `fylke` (`{id, navn}`), `vara_representant`.
//    • /saker                — cases before the Storting (`saker_liste`), filtered
//                              by `sesjonid`. Each row: `id`, `tittel`,
//                              `korttittel`, `henvisning`, `status`, `type`,
//                              `dokumentgruppe`, `komite`, `sist_oppdatert_dato`,
//                              `behandlet_sesjon_id`.
//    • /sak                  — one case in full, by `sakid` (adds `parentestekst`
//                              and the proposal / rapporteur lists the feed
//                              omits).
//    • /voteringer           — the votes for one case, by `sakid`
//                              (`sak_votering_liste`): `votering_id`, `sak_id`,
//                              `antall_for` / `antall_mot` / `antall_ikke_tilstede`,
//                              `dato`, `vedtatt`, `personlig_votering`,
//                              `votering_tema`, `votering_resultat_type_tekst`.
//    • /voteringsresultat    — the per-representative roll for one vote, by
//                              `voteringid` (`voteringsresultat_liste`): one row
//                              per member with `votering` ("for" / "mot" /
//                              "ikke_tilstede") and a nested `representant`.
//
//  ---------------------------------------------------------------------------
//  Scope
//  ---------------------------------------------------------------------------
//  The Storting has been formally unicameral since 2009 (the Odelsting/Lagting
//  split was abolished), so — unlike `OireachtasService` (Seanad),
//  `BundestagParliamentService` (Bundesrat), `BrazilCongressService` (Senado),
//  and `TweedeKamerService` (Eerste Kamer), and like `RiksdagService` — there is
//  no deferred upper chamber.
//
//  Norway has no single "all recent votes" endpoint — votes hang off a case — so
//  `recentVotes(limit:)` walks the most-recently-updated cases and collects their
//  votes, capped by `maxCasesScanned`.
//
//  ---------------------------------------------------------------------------
//  Endpoint shapes — live-verified against real `?format=json` responses
//  ---------------------------------------------------------------------------
//  The `*_liste` envelope keys and the field set below were reconciled with
//  live `data.stortinget.no/eksport` responses. Two things the published docs
//  (which describe the XML export) do NOT make obvious about the JSON export:
//
//    • Several fields the XML renders as string enums come back as **integer
//      codes** in JSON — `kjoenn` (1 = kvinne, 2 = mann), a `sak`'s `status`
//      (1 behandlet · 2 til_behandling · 3 mottatt · 4 varslet · 5 trukket ·
//      6 bortfalt), `type` (1 budsjett · 2 alminneligsak · 3 lovsak),
//      `dokumentgruppe` (0 ikke_spesifisert · 1 proposisjon · 2 melding ·
//      3 redegjorelse · 4 representantforslag · 5 grunnlovsforslag ·
//      6 dokumentserien · 7 innstillingssaker · 8 innberetning), and a
//      `voteringsresultat` row's `votering` (1 = ikke_tilstede · 2 = for ·
//      3 = mot). The `ST*Code` mappers below fold each integer back onto the
//      XML-style token the models and views already expect, and pass an
//      already-textual value straight through so an older/string payload still
//      decodes.
//    • A `voteringer` row dates the vote with `votering_tid` (not `dato`), and
//      reports `antall_for` / `antall_mot` / `antall_ikke_tilstede` as `-1`
//      when the vote was not a personal (roll-call) vote — the mapping clamps
//      those to `0`.
//
//  `STDate` tolerates both the ISO `yyyy-MM-dd'T'HH:mm:ss` form and the legacy
//  `/Date(ms±zone)/` form (dates in the live JSON use the latter). A `/sak`
//  detail names its session `sak_sesjon` where a `/saker` list row uses
//  `behandlet_sesjon_id`; both are read. `STFlexibleList` decodes a `*_liste`
//  value whether it arrives as an array, a bare single object, or `null`.
//  Fields the API returns but the app has no use for are simply left out of the
//  DTOs (every property is optional, so that is safe).
//
//  Scaffolding for the "implement Politica for Norway" expansion; nothing wires
//  these methods into the UI yet.
//

import Foundation

/// Loads Storting representatives, cases, and recorded votes from the Norwegian
/// parliament's keyless open-data API.
struct StortingService {
    var session: URLSession = NetworkingSession.shared

    /// How many recently-updated cases `recentVotes(limit:)` will scan for votes
    /// before giving up.
    var maxCasesScanned = 12

    private static let base = "https://data.stortinget.no/eksport"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a Storting API request."
            case .badResponse(let code):
                "The Storting API returned HTTP \(code)."
            case .decodeFailed:
                "The Storting API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The currently-sitting Storting representatives, sorted by surname.
    ///
    /// `/dagensrepresentanter?format=json` is today's roster including any
    /// substitutes currently standing in; rows without an id / name / party are
    /// dropped defensively.
    func currentMembers() async throws -> [NorwayMember] {
        var components = URLComponents(string: "\(Self.base)/dagensrepresentanter")!
        components.queryItems = [URLQueryItem(name: "format", value: "json")]

        let payload = try await fetch(STRepresentantListResponse.self, url: components.url)
        let rows = payload.dagensrepresentanterListe?.elements ?? []
        let members = rows.compactMap { NorwayMember(dto: $0) }

        return members.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Bills (cases / saker)

    /// The most-recently-updated cases for a session (`/saker?sesjonid=…`),
    /// most-recent first.
    ///
    /// - Parameters:
    ///   - session: the parliamentary session id, e.g. "2024-2025". Defaults to
    ///     the current one.
    ///   - limit: how many cases to keep.
    func recentBills(session sessionID: String = StortingSession.current,
                     limit: Int = 40) async throws -> [NorwayBill] {
        let take = max(limit, 1)
        var components = URLComponents(string: "\(Self.base)/saker")!
        components.queryItems = [
            URLQueryItem(name: "sesjonid", value: sessionID),
            URLQueryItem(name: "format", value: "json"),
        ]

        let payload = try await fetch(STSakerListResponse.self, url: components.url)
        let rows = payload.sakerListe?.elements ?? []
        let bills = rows.compactMap { NorwayBill(dto: $0, fallbackSession: sessionID) }

        return Array(
            bills.sorted { ($0.lastUpdated ?? .distantPast) > ($1.lastUpdated ?? .distantPast) }
                .prefix(take)
        )
    }

    /// Full detail for one case, identified by its numeric `id`. The `/sak`
    /// endpoint carries the same fields as a list row plus the longer text the
    /// feed omits.
    func billDetail(caseID: String) async throws -> NorwayBill {
        let id = caseID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/sak")!
        components.queryItems = [
            URLQueryItem(name: "sakid", value: id),
            URLQueryItem(name: "format", value: "json"),
        ]

        let data = try await fetchData(url: components.url)
        guard let bill = StortingService.decodeBillDetail(data) else {
            throw ServiceError.decodeFailed
        }
        return bill
    }

    // MARK: - Votes (voteringar)

    /// The votes recorded for one case (`/voteringer?sakid=…`) — aggregate rows,
    /// no per-member breakdown (that comes from `voteDetail(voteID:)`).
    func votes(forCaseID caseID: String) async throws -> [NorwayVote] {
        let id = caseID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/voteringer")!
        components.queryItems = [
            URLQueryItem(name: "sakid", value: id),
            URLQueryItem(name: "format", value: "json"),
        ]

        let payload = try await fetch(STVoteringerResponse.self, url: components.url)
        let rows = payload.sakVoteringListe?.elements ?? []
        return rows.compactMap { NorwayVote(aggregateDTO: $0) }
    }

    /// The most recent votes across the current session's cases, most-recent
    /// first. Norway has no single votes feed, so this walks the
    /// most-recently-updated cases (up to `maxCasesScanned`) and collects their
    /// votes.
    ///
    /// - Parameter limit: how many votes to keep.
    func recentVotes(limit: Int = 40) async throws -> [NorwayVote] {
        let take = max(limit, 1)
        let cases = try await recentBills(limit: maxCasesScanned)

        var collected: [NorwayVote] = []
        for bill in cases {
            let caseVotes = (try? await votes(forCaseID: bill.caseID)) ?? []
            collected += caseVotes
            if collected.count >= take * 2 { break }
        }

        return Array(
            collected.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
                .prefix(take)
        )
    }

    /// One recorded vote's per-representative roll, identified by the
    /// `votering_id`. The tallies are recomputed from the roll.
    func voteDetail(voteID: String) async throws -> NorwayVote {
        let id = voteID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/voteringsresultat")!
        components.queryItems = [
            URLQueryItem(name: "voteringid", value: id),
            URLQueryItem(name: "format", value: "json"),
        ]

        let data = try await fetchData(url: components.url)
        guard let vote = StortingService.decodeVoteDetail(data, voteID: id) else {
            throw ServiceError.decodeFailed
        }
        return vote
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `RiksdagService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
        let data = try await fetchData(url: url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }

    /// Performs a GET and returns the raw body.
    private func fetchData(url: URL?) async throws -> Data {
        guard let url else { throw ServiceError.badURL }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.badResponse(-1)
        }
        guard 200..<300 ~= http.statusCode else {
            throw ServiceError.badResponse(http.statusCode)
        }
        return data
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `RiksdagService` / `TweedeKamerService`: the DTOs stay file-private,
// but the decode + mapping path each endpoint runs is reachable from
// `StortingServiceTests` without a live network fixture. Malformed input yields
// an empty array / `nil` rather than throwing.

extension StortingService {
    /// Decodes a `/dagensrepresentanter` response into roster rows.
    static func decodeMembers(_ data: Data) -> [NorwayMember] {
        guard let payload = try? JSONDecoder().decode(STRepresentantListResponse.self, from: data) else { return [] }
        return (payload.dagensrepresentanterListe?.elements ?? []).compactMap { NorwayMember(dto: $0) }
    }

    /// Decodes a `/saker` response into feed rows (without the sort + `prefix`
    /// `recentBills(...)` then applies).
    static func decodeBills(_ data: Data) -> [NorwayBill] {
        guard let payload = try? JSONDecoder().decode(STSakerListResponse.self, from: data) else { return [] }
        return (payload.sakerListe?.elements ?? []).compactMap { NorwayBill(dto: $0, fallbackSession: nil) }
    }

    /// Decodes a `/sak` detail response into one case. The endpoint returns the
    /// case object at the top level; a `sak` wrapper key is tolerated too.
    static func decodeBillDetail(_ data: Data) -> NorwayBill? {
        guard let payload = try? JSONDecoder().decode(STSakDetailResponse.self, from: data) else { return nil }
        guard let row = payload.sak ?? payload.inlineSak else { return nil }
        return NorwayBill(dto: row, fallbackSession: nil)
    }

    /// Decodes a `/voteringer` response into aggregate vote rows.
    static func decodeVotes(_ data: Data) -> [NorwayVote] {
        guard let payload = try? JSONDecoder().decode(STVoteringerResponse.self, from: data) else { return [] }
        return (payload.sakVoteringListe?.elements ?? []).compactMap { NorwayVote(aggregateDTO: $0) }
    }

    /// Decodes a `/voteringsresultat` response (one row per representative) into
    /// a single vote with its per-member roll.
    static func decodeVoteDetail(_ data: Data, voteID: String) -> NorwayVote? {
        guard let payload = try? JSONDecoder().decode(STVoteringsresultatResponse.self, from: data) else { return nil }
        return NorwayVote(
            rollDTOs: payload.voteringsresultatListe?.elements ?? [],
            voteID: payload.voteringID.map { String($0.value) } ?? voteID
        )
    }
}

// MARK: - Session

/// The parliamentary session label the Storting uses, e.g. "2024-2025". A
/// session runs 1 October → 30 September, so before October the current session
/// still starts in the previous calendar year.
enum StortingSession {
    static func label(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let month = calendar.component(.month, from: date)
        let year = calendar.component(.year, from: date)
        let start = month >= 10 ? year : year - 1
        return "\(start)-\(start + 1)"
    }

    static var current: String { label(for: Date()) }
}

// MARK: - Date parsing

/// Storting timestamps come either as ISO "2024-12-05T15:30:00" (Europe/Oslo
/// local time, sometimes with a trailing zone) or in the legacy .NET JSON form
/// "/Date(1733412600000+0100)/". This tries each and returns `nil` rather than
/// throwing so one odd row can't fail a page.
enum STDate {
    private static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Oslo")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Oslo")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let iso = ISO8601DateFormatter()

    static func parse(_ raw: String?) -> Date? {
        guard var raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }

        // Legacy: "/Date(1733412600000+0100)/" or "/Date(1733412600000)/".
        if raw.hasPrefix("/Date(") {
            let inner = raw
                .replacingOccurrences(of: "/Date(", with: "")
                .replacingOccurrences(of: ")/", with: "")
            let millisPart = inner.prefix { $0 == "-" || $0.isNumber }
            if let millis = Double(millisPart) {
                let date = Date(timeIntervalSince1970: millis / 1000)
                // The API's "0001-01-01" sentinel (used for e.g. a living
                // person's date of death) parses to a far-past date — treat it
                // as "no value".
                return date < Date(timeIntervalSince1970: -6_000_000_000) ? nil : date
            }
            return nil
        }

        if let stamp = dateTime.date(from: raw) {
            return stamp.timeIntervalSince1970 < -6_000_000_000 ? nil : stamp
        }
        if raw.count == 10, let stamp = day.date(from: raw) { return stamp }
        if let stamp = iso.date(from: raw) { return stamp }
        // A trailing fractional second or zone the formats above don't cover.
        if let tIndex = raw.firstIndex(of: "T") {
            raw = String(raw[..<tIndex])
            return day.date(from: raw)
        }
        return day.date(from: String(raw.prefix(10)))
    }
}

// MARK: - Wire format
//
// All DTOs are `ST`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. Every field is optional
// so a schema addition can't break decoding.

/// The Storting normally renders a `*_liste` value as a JSON array, but this
/// decodes a bare single object or a missing/`null` value into an array too, so
/// a one-row page can't fail decoding before the live-verification subtask.
private struct STFlexibleList<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            elements = []
        } else if let many = try? container.decode([Element].self) {
            elements = many
        } else if let one = try? container.decode(Element.self) {
            elements = [one]
        } else {
            elements = []
        }
    }
}

/// A value that arrives as either a JSON number or a quoted string. The Storting
/// mixes the two for ids across endpoints.
private struct STLooseID: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let double = try? container.decode(Double.self) {
            value = String(Int(double))
        } else {
            value = ""
        }
    }
}

private struct STNamed: Decodable {
    let id: String?
    let navn: String?
}

// MARK: Integer-code → token mappers
//
// The JSON export encodes as integers several fields the published (XML)
// documentation describes as string enums. Each mapper folds the integer code
// onto the XML-style token the models / views already switch on, and returns an
// already-textual value unchanged so a string payload still decodes.

private enum STGenderCode {
    static func token(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw {
        case "1": return "kvinne"
        case "2": return "mann"
        default: return raw.lowercased()
        }
    }
}

private enum STSakStatusCode {
    static func token(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw {
        case "1": return "behandlet"
        case "2": return "til_behandling"
        case "3": return "mottatt"
        case "4": return "varslet"
        case "5": return "trukket"
        case "6": return "bortfalt"
        default: return raw.lowercased()
        }
    }
}

private enum STSakTypeCode {
    static func token(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw {
        case "1": return "budsjett"
        case "2": return "alminneligsak"
        case "3": return "lovsak"
        default: return raw.lowercased()
        }
    }
}

private enum STDokumentgruppeCode {
    static func token(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw {
        case "0": return "ikke_spesifisert"
        case "1": return "proposisjon"
        case "2": return "melding"
        case "3": return "redegjorelse"
        case "4": return "representantforslag"
        case "5": return "grunnlovsforslag"
        case "6": return "dokumentserien"
        case "7": return "innstillingssaker"
        case "8": return "innberetning"
        default: return raw.lowercased()
        }
    }
}

private enum STVotePositionCode {
    static func token(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw {
        case "1": return "ikke_tilstede"
        case "2": return "for"
        case "3": return "mot"
        default: return raw
        }
    }
}

// MARK: dagensrepresentanter

private struct STRepresentantListResponse: Decodable {
    let dagensrepresentanterListe: STFlexibleList<STRepresentantDTO>?

    enum CodingKeys: String, CodingKey {
        case dagensrepresentanterListe = "dagensrepresentanter_liste"
    }
}

private struct STRepresentantDTO: Decodable {
    let id: String?
    let fornavn: String?
    let etternavn: String?
    /// `kjoenn` arrives as an integer code in the JSON export (1 = kvinne,
    /// 2 = mann) and as a token in the XML-style payloads — `STGenderCode`
    /// normalises both.
    let kjoenn: STLooseID?
    let foedselsdato: String?
    let parti: STNamed?
    let fylke: STNamed?
    let varaRepresentant: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case fornavn
        case etternavn
        case kjoenn
        case foedselsdato
        case parti
        case fylke
        case varaRepresentant = "vara_representant"
    }
}

// MARK: saker / sak

private struct STSakerListResponse: Decodable {
    let sakerListe: STFlexibleList<STSakDTO>?

    enum CodingKeys: String, CodingKey {
        case sakerListe = "saker_liste"
    }
}

/// `/sak` returns the case object at the top level; some shapes wrap it under a
/// `sak` key. Decoding both keeps `decodeBillDetail` tolerant.
private struct STSakDetailResponse: Decodable {
    let sak: STSakDTO?
    let inlineSak: STSakDTO?

    init(from decoder: Decoder) throws {
        let keyed = try decoder.container(keyedBy: CodingKeys.self)
        sak = try keyed.decodeIfPresent(STSakDTO.self, forKey: .sak)
        inlineSak = try? STSakDTO(from: decoder)
    }

    enum CodingKeys: String, CodingKey {
        case sak
    }
}

private struct STSakDTO: Decodable {
    let id: STLooseID?
    let tittel: String?
    let korttittel: String?
    let henvisning: String?
    let parentestekst: String?
    /// `status` / `type` / `dokumentgruppe` are integer codes in the JSON
    /// export and tokens in the XML-style payloads — the `ST*Code` mappers
    /// fold both onto the token vocabulary the models use.
    let status: STLooseID?
    let type: STLooseID?
    let dokumentgruppe: STLooseID?
    /// A `/saker` list row; `/sak` detail names the same thing `sak_sesjon`.
    let behandletSesjonID: String?
    let sakSesjon: String?
    let sistOppdatertDato: String?
    let komite: STNamed?

    enum CodingKeys: String, CodingKey {
        case id
        case tittel
        case korttittel
        case henvisning
        case parentestekst
        case status
        case type
        case dokumentgruppe
        case behandletSesjonID = "behandlet_sesjon_id"
        case sakSesjon = "sak_sesjon"
        case sistOppdatertDato = "sist_oppdatert_dato"
        case komite
    }
}

// MARK: voteringer / voteringsresultat

private struct STVoteringerResponse: Decodable {
    let sakVoteringListe: STFlexibleList<STVoteringDTO>?

    enum CodingKeys: String, CodingKey {
        case sakVoteringListe = "sak_votering_liste"
    }
}

private struct STVoteringDTO: Decodable {
    let voteringID: STLooseID?
    let sakID: STLooseID?
    let antallFor: Int?
    let antallMot: Int?
    let antallIkkeTilstede: Int?
    /// The vote's timestamp — `votering_tid` in the live JSON (there is no
    /// `dato` field on a `voteringer` row).
    let voteringTid: String?
    let vedtatt: Bool?
    let personligVotering: Bool?
    let voteringTema: String?
    let voteringResultatTypeTekst: String?

    enum CodingKeys: String, CodingKey {
        case voteringID = "votering_id"
        case sakID = "sak_id"
        case antallFor = "antall_for"
        case antallMot = "antall_mot"
        case antallIkkeTilstede = "antall_ikke_tilstede"
        case voteringTid = "votering_tid"
        case vedtatt
        case personligVotering = "personlig_votering"
        case voteringTema = "votering_tema"
        case voteringResultatTypeTekst = "votering_resultat_type_tekst"
    }
}

private struct STVoteringsresultatResponse: Decodable {
    let voteringID: STLooseID?
    let voteringsresultatListe: STFlexibleList<STVoteringsresultatDTO>?

    enum CodingKeys: String, CodingKey {
        case voteringID = "votering_id"
        case voteringsresultatListe = "voteringsresultat_liste"
    }
}

private struct STVoteringsresultatDTO: Decodable {
    /// The per-representative position — an integer code in the JSON export
    /// (1 = ikke_tilstede, 2 = for, 3 = mot) and a token in the XML-style
    /// payloads; `STVotePositionCode` normalises both before it reaches
    /// `NorwayVotePosition`.
    let votering: STLooseID?
    let representant: STRepresentantDTO?
}

// MARK: - Mapping

private extension NorwayMember {
    /// - Returns: `nil` when the row is missing the id / name / party a roster
    ///   entry needs.
    init?(dto: STRepresentantDTO) {
        guard let id = dto.id?.trimmedNonEmpty else { return nil }

        let name = [dto.fornavn?.trimmedNonEmpty, dto.etternavn?.trimmedNonEmpty]
            .compactMap { $0 }
            .joined(separator: " ")
        guard !name.isEmpty else { return nil }

        guard let party = (dto.parti?.id ?? dto.parti?.navn)?.trimmedNonEmpty else { return nil }

        let birthYear: Int? = {
            guard let date = STDate.parse(dto.foedselsdato) else { return nil }
            return Calendar(identifier: .gregorian).component(.year, from: date)
        }()

        self.init(
            name: name,
            party: party,
            partyName: dto.parti?.navn?.trimmedNonEmpty,
            constituency: (dto.fylke?.navn ?? dto.fylke?.id)?.trimmedNonEmpty,
            personID: id,
            birthYear: birthYear,
            gender: STGenderCode.token(dto.kjoenn?.value),
            isSubstitute: dto.varaRepresentant ?? false
        )
    }
}

private extension NorwayBill {
    init?(dto: STSakDTO, fallbackSession: String?) {
        guard let caseID = dto.id?.value.trimmedNonEmpty else { return nil }

        let title = (dto.tittel?.trimmedNonEmpty ?? dto.korttittel?.trimmedNonEmpty ?? "Sak \(caseID)")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let shortTitle: String? = {
            guard let short = dto.korttittel?.trimmedNonEmpty else { return nil }
            return short.caseInsensitiveEquals(title) ? nil : short
        }()

        self.init(
            caseID: caseID,
            title: title.isEmpty ? "Sak \(caseID)" : title,
            shortTitle: shortTitle,
            summary: dto.parentestekst?.trimmedNonEmpty,
            reference: dto.henvisning?.trimmedNonEmpty,
            session: dto.behandletSesjonID?.trimmedNonEmpty
                ?? dto.sakSesjon?.trimmedNonEmpty
                ?? fallbackSession?.trimmedNonEmpty,
            caseType: STSakTypeCode.token(dto.type?.value),
            documentGroup: STDokumentgruppeCode.token(dto.dokumentgruppe?.value),
            committee: dto.komite?.navn?.trimmedNonEmpty,
            status: STSakStatusCode.token(dto.status?.value),
            lastUpdated: STDate.parse(dto.sistOppdatertDato)
        )
    }
}

private extension NorwayVote {
    /// Builds an aggregate vote from a `/voteringer` row.
    init?(aggregateDTO dto: STVoteringDTO) {
        guard let id = dto.voteringID?.value.trimmedNonEmpty else { return nil }
        // A non-roll-call row reports the three tallies as -1; clamp to 0.
        func tally(_ n: Int?) -> Int { max(n ?? 0, 0) }
        self.init(
            voteID: id,
            caseID: dto.sakID?.value.trimmedNonEmpty,
            subject: dto.voteringTema?.trimmedNonEmpty,
            resultText: dto.voteringResultatTypeTekst?.trimmedNonEmpty,
            session: nil,
            date: STDate.parse(dto.voteringTid),
            adopted: dto.vedtatt ?? false,
            isRollCall: dto.personligVotering ?? false,
            forVotes: tally(dto.antallFor),
            againstVotes: tally(dto.antallMot),
            absentVotes: tally(dto.antallIkkeTilstede),
            memberVotes: []
        )
    }

    /// Builds one vote from a `/voteringsresultat` roll — one row per member.
    init?(rollDTOs rows: [STVoteringsresultatDTO], voteID: String) {
        let id = voteID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return nil }

        let memberVotes: [NorwayMemberVote] = rows.compactMap { row in
            let positionToken = STVotePositionCode.token(row.votering?.value)
            guard let position = NorwayVotePosition(apiValue: positionToken) else { return nil }
            let rep = row.representant
            let name = [rep?.fornavn?.trimmedNonEmpty, rep?.etternavn?.trimmedNonEmpty]
                .compactMap { $0 }
                .joined(separator: " ")
                .trimmedNonEmpty
                ?? rep?.id?.trimmedNonEmpty
            guard let name else { return nil }
            return NorwayMemberVote(
                id: rep?.id?.trimmedNonEmpty ?? name,
                name: name,
                party: (rep?.parti?.id ?? rep?.parti?.navn)?.trimmedNonEmpty,
                constituency: (rep?.fylke?.navn ?? rep?.fylke?.id)?.trimmedNonEmpty,
                position: position
            )
        }
        guard !memberVotes.isEmpty else { return nil }

        let forVotes = memberVotes.filter { $0.position == .forProposal }.count
        let againstVotes = memberVotes.filter { $0.position == .against }.count

        self.init(
            voteID: id,
            caseID: nil,
            subject: nil,
            resultText: nil,
            session: nil,
            date: nil,
            adopted: forVotes > againstVotes,
            isRollCall: true,
            forVotes: forVotes,
            againstVotes: againstVotes,
            absentVotes: memberVotes.filter { $0.position == .absent }.count,
            memberVotes: memberVotes
        )
    }
}

// MARK: - Helpers

private extension String {
    /// The string trimmed of surrounding whitespace/newlines, or `nil` when that
    /// leaves it empty.
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func caseInsensitiveEquals(_ other: String) -> Bool {
        caseInsensitiveCompare(other) == .orderedSame
    }
}
