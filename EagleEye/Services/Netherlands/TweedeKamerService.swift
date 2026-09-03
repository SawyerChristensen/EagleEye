//
//  TweedeKamerService.swift
//  EagleEye
//
//  A thin client for the Tweede Kamer der Staten-Generaal (the directly-elected
//  lower house of the Dutch parliament) via its official open-data API — an
//  OData v4 service at `gegevensmagazijn.tweedekamer.nl/OData/v4/2.0`, mirroring
//  how `CongressService` consumes Congress.gov and how `BrazilCongressService` /
//  `OireachtasService` / `BundestagParliamentService` consume their national
//  sources. The API is keyless (no key plumbing, like the UK / Ireland / Brazil
//  clients) and returns JSON when asked with `$format=json`.
//
//  ---------------------------------------------------------------------------
//  Entities used
//  ---------------------------------------------------------------------------
//    • Persoon                — a person; `Functie eq 'Tweede Kamerlid'` selects
//                               sitting members. `FractieZetelPersoon` →
//                               `FractieZetel` → `Fractie` gives the current
//                               party (row with `TotEnMet eq null` is active).
//    • Zaak                   — a parliamentary matter; `Soort eq 'Wetgeving'`
//                               selects legislation. `Kamerstukdossier` gives the
//                               dossier number, `ZaakActor` the submitters.
//    • Besluit + Stemming     — a decision and its votes. Most `Stemming` rows
//                               are per-party (`Fractie_Id` + `FractieGrootte`,
//                               `Soort` "Voor"/"Tegen"); a roll-call yields
//                               per-member rows (`Persoon_Id`).
//
//  ---------------------------------------------------------------------------
//  Scope
//  ---------------------------------------------------------------------------
//  Tweede Kamer only for now. The 75-seat Eerste Kamer (Senate) is indirectly
//  elected and served by the same OData portal under different filters; it is
//  deferred to a later subtask — the same "one primary chamber first" call made
//  for the Seanad (`OireachtasService`), the Bundesrat
//  (`BundestagParliamentService`), and the Senado (`BrazilCongressService`).
//
//  ---------------------------------------------------------------------------
//  Endpoint shapes
//  ---------------------------------------------------------------------------
//  The DTOs / mapping / `decode*` seams below were modelled from the published
//  OData `$metadata` and probed against real responses on 2026-09-03, but a
//  dedicated live-verification pass (the expand chain, `@odata.nextLink`
//  pagination, single-entity-by-GUID, the `Besluit`+`Stemming` join, a real
//  plenary vote date) is tracked as its own subtask in `TO DO.md` — treat the
//  field set as provisional until then.
//
//  Scaffolding for the "implement Politica for the Netherlands" expansion (see
//  `docs/InternationalExpansion.md`); nothing wires these methods into the UI
//  yet.
//

import Foundation

/// Loads Tweede Kamer members, legislation, and recorded votes from the Dutch
/// parliament's keyless OData API.
struct TweedeKamerService {
    var session: URLSession = NetworkingSession.shared

    private static let base = "https://gegevensmagazijn.tweedekamer.nl/OData/v4/2.0"

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse(Int)
        case decodeFailed

        var errorDescription: String? {
            switch self {
            case .badURL:
                "Could not build a Tweede Kamer API request."
            case .badResponse(let code):
                "The Tweede Kamer API returned HTTP \(code)."
            case .decodeFailed:
                "The Tweede Kamer API returned an unexpected response."
            }
        }
    }

    // MARK: - Members

    /// The currently-sitting Tweede Kamer members, sorted by surname.
    ///
    /// `Persoon` filtered to `Functie eq 'Tweede Kamerlid'` is the ~150-row
    /// current roster; the `FractieZetelPersoon` expand (kept to the active row,
    /// `TotEnMet eq null`) supplies each member's current party. A member with no
    /// active seat row is dropped. `@odata.nextLink` is followed defensively even
    /// though the roster fits one page.
    func currentMembers() async throws -> [NetherlandsMember] {
        var components = URLComponents(string: "\(Self.base)/Persoon")!
        components.queryItems = [
            URLQueryItem(name: "$format", value: "json"),
            URLQueryItem(name: "$filter", value: "Functie eq 'Tweede Kamerlid' and Verwijderd eq false"),
            URLQueryItem(name: "$orderby", value: "Achternaam,Roepnaam"),
            URLQueryItem(name: "$expand", value: "FractieZetelPersoon($expand=FractieZetel($expand=Fractie))"),
        ]

        var url = components.url
        var members: [NetherlandsMember] = []

        for _ in 0..<10 {
            let payload = try await fetch(TKListResponse<TKPersoonDTO>.self, url: url)
            members += payload.value.compactMap { NetherlandsMember(dto: $0) }

            guard let next = payload.nextLink, let nextURL = URL(string: next), nextURL != url else { break }
            url = nextURL
        }

        return members.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Bills (legislation)

    /// The most recently started pieces of legislation (`Zaak` of `Soort`
    /// "Wetgeving"), most-recent first.
    ///
    /// - Parameter limit: how many matters to keep.
    func recentBills(limit: Int = 40) async throws -> [NetherlandsBill] {
        var components = URLComponents(string: "\(Self.base)/Zaak")!
        components.queryItems = [
            URLQueryItem(name: "$format", value: "json"),
            URLQueryItem(name: "$filter", value: "Soort eq 'Wetgeving' and Verwijderd eq false"),
            URLQueryItem(name: "$orderby", value: "GestartOp desc"),
            URLQueryItem(name: "$top", value: String(max(limit, 1))),
            URLQueryItem(name: "$expand", value: "ZaakActor,Kamerstukdossier"),
        ]

        let payload = try await fetch(TKListResponse<TKZaakDTO>.self, url: components.url)
        return Array(payload.value.compactMap { NetherlandsBill(dto: $0) }.prefix(limit))
    }

    /// Full detail for one matter, identified by its `Zaak` GUID — adds the
    /// submitters and the dossier number the list endpoint may omit.
    func billDetail(zaakID: String) async throws -> NetherlandsBill {
        let id = zaakID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/Zaak(\(id))")!
        components.queryItems = [
            URLQueryItem(name: "$format", value: "json"),
            URLQueryItem(name: "$expand", value: "ZaakActor,Kamerstukdossier"),
        ]

        let dto = try await fetch(TKZaakDTO.self, url: components.url)
        guard let bill = NetherlandsBill(dto: dto) else { throw ServiceError.decodeFailed }
        return bill
    }

    // MARK: - Votes (besluiten)

    /// The most recent recorded votes (`Besluit` rows that carry a
    /// `StemmingsSoort` and at least one `Stemming`), most-recent first. The list
    /// rows already carry the per-party `Stemming` breakdown via `$expand`.
    ///
    /// - Parameter limit: how many votes to keep.
    func recentVotes(limit: Int = 40) async throws -> [NetherlandsVote] {
        var components = URLComponents(string: "\(Self.base)/Besluit")!
        components.queryItems = [
            URLQueryItem(name: "$format", value: "json"),
            URLQueryItem(name: "$filter", value: "Verwijderd eq false and StemmingsSoort ne null and Stemming/any()"),
            URLQueryItem(name: "$orderby", value: "GewijzigdOp desc"),
            URLQueryItem(name: "$top", value: String(max(limit, 1))),
            URLQueryItem(name: "$expand", value: "Stemming"),
        ]

        let payload = try await fetch(TKListResponse<TKBesluitDTO>.self, url: components.url)
        return Array(payload.value.compactMap { NetherlandsVote(dto: $0) }.prefix(limit))
    }

    /// One recorded vote in full: its metadata plus the `Stemming` breakdown,
    /// identified by the `Besluit` GUID.
    func voteDetail(besluitID: String) async throws -> NetherlandsVote {
        let id = besluitID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { throw ServiceError.badURL }

        var components = URLComponents(string: "\(Self.base)/Besluit(\(id))")!
        components.queryItems = [
            URLQueryItem(name: "$format", value: "json"),
            URLQueryItem(name: "$expand", value: "Stemming"),
        ]

        let dto = try await fetch(TKBesluitDTO.self, url: components.url)
        guard let vote = NetherlandsVote(dto: dto) else { throw ServiceError.decodeFailed }
        return vote
    }

    // MARK: - Request plumbing

    /// Performs a GET and decodes the JSON body, mirroring
    /// `BrazilCongressService.fetch(_:url:)` / `OireachtasService.fetch(_:url:)`.
    private func fetch<T: Decodable>(_ type: T.Type, url: URL?) async throws -> T {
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

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.decodeFailed
        }
    }
}

// MARK: - Testable decoding
//
// Pure `Data` -> mapped-model seams over the file-private wire-format DTOs,
// mirroring `BrazilCongressService` / `OireachtasService`: the DTOs stay
// file-private, but the decode + mapping path each endpoint runs is reachable
// from `TweedeKamerServiceTests` without a live network fixture. Malformed input
// yields an empty array / `nil` rather than throwing.

extension TweedeKamerService {
    /// Decodes a `Persoon` list page into roster rows, matching what
    /// `currentMembers()` maps each page through.
    static func decodeMembers(_ data: Data) -> [NetherlandsMember] {
        guard let payload = try? JSONDecoder().decode(TKListResponse<TKPersoonDTO>.self, from: data) else { return [] }
        return payload.value.compactMap { NetherlandsMember(dto: $0) }
    }

    /// Decodes a `Zaak` list page into feed rows (without the `prefix(limit)`
    /// `recentBills(limit:)` then applies).
    static func decodeBills(_ data: Data) -> [NetherlandsBill] {
        guard let payload = try? JSONDecoder().decode(TKListResponse<TKZaakDTO>.self, from: data) else { return [] }
        return payload.value.compactMap { NetherlandsBill(dto: $0) }
    }

    /// Decodes a single-entity `Zaak(GUID)` response into one matter.
    static func decodeBillDetail(_ data: Data) -> NetherlandsBill? {
        guard let dto = try? JSONDecoder().decode(TKZaakDTO.self, from: data) else { return nil }
        return NetherlandsBill(dto: dto)
    }

    /// Decodes a `Besluit` list page into vote rows (with their `Stemming`
    /// breakdown from `$expand`).
    static func decodeVotes(_ data: Data) -> [NetherlandsVote] {
        guard let payload = try? JSONDecoder().decode(TKListResponse<TKBesluitDTO>.self, from: data) else { return [] }
        return payload.value.compactMap { NetherlandsVote(dto: $0) }
    }

    /// Decodes a single-entity `Besluit(GUID)` response into one vote.
    static func decodeVoteDetail(_ data: Data) -> NetherlandsVote? {
        guard let dto = try? JSONDecoder().decode(TKBesluitDTO.self, from: data) else { return nil }
        return NetherlandsVote(dto: dto)
    }
}

// MARK: - Date parsing

/// Tweede Kamer OData timestamps come in a few shapes — an ISO-8601 with an
/// hour offset ("2026-09-02T00:00:00+02:00"), an ISO-8601 with fractional
/// seconds and a "Z" ("2026-09-03T20:18:14.9546733Z"), or a bare date
/// ("1983-02-27"). This tries each and returns `nil` rather than throwing so one
/// odd row can't fail a page.
enum TweedeKamerDate {
    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain = ISO8601DateFormatter()

    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.count == 10 { return day.date(from: raw) }
        if let stamp = withFraction.date(from: raw) { return stamp }
        if let stamp = plain.date(from: raw) { return stamp }
        return day.date(from: String(raw.prefix(10)))
    }
}

// MARK: - Wire format
//
// All DTOs are `TK`-prefixed and file-private so they can't collide with the
// wire-format types of the other legislature services. OData property names are
// PascalCase, so each DTO declares `CodingKeys`. Every field is optional so a
// schema addition can't break decoding. A list response is
// `{ "value": [ … ], "@odata.nextLink": "…" }`; a single entity is the bare
// object.

private struct TKListResponse<Element: Decodable>: Decodable {
    let value: [Element]
    let nextLink: String?

    enum CodingKeys: String, CodingKey {
        case value
        case nextLink = "@odata.nextLink"
    }
}

// MARK: Persoon

private struct TKPersoonDTO: Decodable {
    let id: String?
    let nummer: Int?
    let roepnaam: String?
    let voornamen: String?
    let tussenvoegsel: String?
    let achternaam: String?
    let geslacht: String?
    let woonplaats: String?
    let fractieZetelPersoon: [TKFractieZetelPersoonDTO]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case nummer = "Nummer"
        case roepnaam = "Roepnaam"
        case voornamen = "Voornamen"
        case tussenvoegsel = "Tussenvoegsel"
        case achternaam = "Achternaam"
        case geslacht = "Geslacht"
        case woonplaats = "Woonplaats"
        case fractieZetelPersoon = "FractieZetelPersoon"
    }
}

private struct TKFractieZetelPersoonDTO: Decodable {
    let van: String?
    let totEnMet: String?
    let fractieZetel: TKFractieZetelDTO?

    enum CodingKeys: String, CodingKey {
        case van = "Van"
        case totEnMet = "TotEnMet"
        case fractieZetel = "FractieZetel"
    }
}

private struct TKFractieZetelDTO: Decodable {
    let fractie: TKFractieDTO?

    enum CodingKeys: String, CodingKey {
        case fractie = "Fractie"
    }
}

private struct TKFractieDTO: Decodable {
    let afkorting: String?
    let naamNL: String?
    let datumInactief: String?

    enum CodingKeys: String, CodingKey {
        case afkorting = "Afkorting"
        case naamNL = "NaamNL"
        case datumInactief = "DatumInactief"
    }
}

// MARK: Zaak

private struct TKZaakDTO: Decodable {
    let id: String?
    let nummer: String?
    let titel: String?
    let citeertitel: String?
    let onderwerp: String?
    let status: String?
    let huidigeBehandelstatus: String?
    let vergaderjaar: String?
    let gestartOp: String?
    let afgedaan: Bool?
    let zaakActor: [TKZaakActorDTO]?
    let kamerstukdossier: [TKKamerstukdossierDTO]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case nummer = "Nummer"
        case titel = "Titel"
        case citeertitel = "Citeertitel"
        case onderwerp = "Onderwerp"
        case status = "Status"
        case huidigeBehandelstatus = "HuidigeBehandelstatus"
        case vergaderjaar = "Vergaderjaar"
        case gestartOp = "GestartOp"
        case afgedaan = "Afgedaan"
        case zaakActor = "ZaakActor"
        case kamerstukdossier = "Kamerstukdossier"
    }
}

private struct TKZaakActorDTO: Decodable {
    let actorNaam: String?
    let relatie: String?

    enum CodingKeys: String, CodingKey {
        case actorNaam = "ActorNaam"
        case relatie = "Relatie"
    }
}

private struct TKKamerstukdossierDTO: Decodable {
    let nummer: Int?

    enum CodingKeys: String, CodingKey {
        case nummer = "Nummer"
    }
}

// MARK: Besluit / Stemming

private struct TKBesluitDTO: Decodable {
    let id: String?
    let stemmingsSoort: String?
    let besluitSoort: String?
    let besluitTekst: String?
    let gewijzigdOp: String?
    let stemming: [TKStemmingDTO]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case stemmingsSoort = "StemmingsSoort"
        case besluitSoort = "BesluitSoort"
        case besluitTekst = "BesluitTekst"
        case gewijzigdOp = "GewijzigdOp"
        case stemming = "Stemming"
    }
}

private struct TKStemmingDTO: Decodable {
    let soort: String?
    let fractieGrootte: Int?
    let actorNaam: String?
    let actorFractie: String?
    let vergissing: Bool?
    let persoonID: String?
    let fractieID: String?

    enum CodingKeys: String, CodingKey {
        case soort = "Soort"
        case fractieGrootte = "FractieGrootte"
        case actorNaam = "ActorNaam"
        case actorFractie = "ActorFractie"
        case vergissing = "Vergissing"
        case persoonID = "Persoon_Id"
        case fractieID = "Fractie_Id"
    }
}

// MARK: - Mapping

private extension NetherlandsMember {
    /// - Returns: `nil` when the row is missing the id / name a roster entry
    ///   needs, or has no active party seat.
    init?(dto: TKPersoonDTO) {
        guard let id = dto.id?.trimmingCharacters(in: .whitespaces).nonEmpty else { return nil }

        let given = dto.roepnaam?.nonEmpty ?? dto.voornamen?.nonEmpty
        let parts = [given, dto.tussenvoegsel?.nonEmpty, dto.achternaam?.nonEmpty].compactMap { $0 }
        let name = parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }

        // The active seat is the `FractieZetelPersoon` row with no end date.
        let activeSeat = dto.fractieZetelPersoon?.first { $0.totEnMet == nil }
        guard let fractie = activeSeat?.fractieZetel?.fractie,
              let afkorting = fractie.afkorting?.nonEmpty else { return nil }

        self.init(
            name: name,
            party: afkorting,
            partyName: fractie.naamNL?.nonEmpty,
            personID: id,
            personNumber: dto.nummer,
            residence: dto.woonplaats?.nonEmpty,
            gender: dto.geslacht?.nonEmpty
        )
    }
}

private extension NetherlandsBill {
    init?(dto: TKZaakDTO) {
        guard let id = dto.id?.trimmingCharacters(in: .whitespaces).nonEmpty else { return nil }
        let number = dto.nummer?.trimmingCharacters(in: .whitespaces).nonEmpty ?? id

        let title = (dto.titel?.nonEmpty ?? dto.onderwerp?.nonEmpty ?? number)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let submitters = (dto.zaakActor ?? [])
            .filter { ($0.relatie ?? "").localizedCaseInsensitiveContains("indiener") }
            .compactMap { $0.actorNaam?.trimmingCharacters(in: .whitespaces).nonEmpty }

        self.init(
            zaakID: id,
            number: number,
            title: title.nonEmpty ?? number,
            citationTitle: dto.citeertitel?.trimmingCharacters(in: .whitespaces).nonEmpty,
            status: dto.status?.trimmingCharacters(in: .whitespaces).nonEmpty,
            handlingStatus: dto.huidigeBehandelstatus?.trimmingCharacters(in: .whitespaces).nonEmpty,
            parliamentaryYear: dto.vergaderjaar?.trimmingCharacters(in: .whitespaces).nonEmpty,
            dossierNumber: dto.kamerstukdossier?.compactMap(\.nummer).first,
            startedOn: TweedeKamerDate.parse(dto.gestartOp),
            concluded: dto.afgedaan ?? false,
            submitters: submitters
        )
    }
}

private extension NetherlandsVote {
    init?(dto: TKBesluitDTO) {
        guard let id = dto.id?.trimmingCharacters(in: .whitespaces).nonEmpty else { return nil }

        let rows = (dto.stemming ?? []).filter { $0.vergissing != true }

        let fractieVotes: [NetherlandsFractieVote] = rows.compactMap { row in
            guard row.persoonID == nil,
                  let position = NetherlandsVotePosition(apiValue: row.soort) else { return nil }
            let party = row.actorFractie?.nonEmpty ?? row.actorNaam?.nonEmpty ?? "—"
            return NetherlandsFractieVote(
                id: row.fractieID?.nonEmpty ?? party,
                party: party,
                seats: row.fractieGrootte ?? 0,
                position: position
            )
        }

        let memberVotes: [NetherlandsMemberVote] = rows.compactMap { row in
            guard let personID = row.persoonID?.nonEmpty,
                  let position = NetherlandsVotePosition(apiValue: row.soort) else { return nil }
            let name = row.actorNaam?.nonEmpty ?? personID
            return NetherlandsMemberVote(
                id: personID,
                name: name,
                party: row.actorFractie?.nonEmpty,
                position: position
            )
        }

        let forSeats = fractieVotes.filter { $0.position == .inFavour }.reduce(0) { $0 + $1.seats }
            + memberVotes.filter { $0.position == .inFavour }.count
        let againstSeats = fractieVotes.filter { $0.position == .against }.reduce(0) { $0 + $1.seats }
            + memberVotes.filter { $0.position == .against }.count

        self.init(
            besluitID: id,
            subject: dto.besluitTekst?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Stemming",
            voteKind: dto.stemmingsSoort?.trimmingCharacters(in: .whitespaces).nonEmpty,
            decision: dto.besluitSoort?.trimmingCharacters(in: .whitespaces).nonEmpty,
            date: TweedeKamerDate.parse(dto.gewijzigdOp),
            forSeats: forSeats,
            againstSeats: againstSeats,
            fractieVotes: fractieVotes,
            memberVotes: memberVotes
        )
    }
}

// MARK: - Helpers

private extension String {
    /// `nil` when the string is empty, itself otherwise.
    var nonEmpty: String? { isEmpty ? nil : self }
}
