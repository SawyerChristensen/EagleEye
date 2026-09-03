//
//  BrazilVote.swift
//  EagleEye
//
//  A recorded vote (votação) in the Câmara dos Deputados — the Brazilian
//  equivalent of `UKDivision` / `CanadaVote` / `IrelandDivision` /
//  `GermanyVote`, kept separate for the same reasons.
//
//  Unlike the DIP API (which records that a Bundestag roll-call happened but not
//  the per-member breakdown), the Câmara open-data API DOES expose the per-member
//  result: `/votacoes/{id}` gives the vote's metadata and `/votacoes/{id}/votos`
//  gives one row per deputy with a `tipoVoto` of "Sim" / "Não" / "Abstenção" /
//  "Obstrução" / "Artigo 17" (values confirmed against live responses). So this
//  model is populated for real, via a list-then-detail fetch (mirroring
//  `recentBills` / `billDetail`), rather than standing in for a missing source.
//
//  Scaffolding for the "implement Politica for Brazil" expansion (see
//  `docs/InternationalExpansion.md`). No UI consumes this model yet.
//

import Foundation

/// How a deputy voted in a Câmara roll-call.
enum BrazilVotePosition: String, Codable, Hashable {
    case yes = "Sim"
    case no = "Não"
    case abstain = "Abstenção"
    /// "Obstrução" — a recorded procedural stance that counts against quorum for
    /// the vote rather than as a Yes/No.
    case obstruction = "Obstrução"
    /// "Artigo 17" — the Câmara President, who votes only to break a tie. Live
    /// responses spell this "Artigo 17"; older docs / other sources use "Art. 17".
    case presiding = "Artigo 17"

    /// Maps the API's `tipoVoto` string onto a case, tolerating spacing/casing
    /// and the accent-free spellings some rows use.
    init?(apiValue raw: String?) {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "sim": self = .yes
        case "não", "nao": self = .no
        case "abstenção", "abstencao": self = .abstain
        case "obstrução", "obstrucao": self = .obstruction
        case "artigo 17", "art. 17", "art.17", "art 17": self = .presiding
        default: return nil
        }
    }
}

/// One deputy's recorded position in a Câmara roll-call.
struct BrazilMemberVote: Identifiable, Codable, Hashable {
    /// The deputy's Câmara id, or their name when no id is available; also keys a
    /// SwiftUI list.
    let id: String
    let name: String
    /// The deputy's party at the time of the vote, when known.
    let party: String?
    /// The deputy's state sigla at the time of the vote, when known.
    let uf: String?
    let position: BrazilVotePosition
}

/// A single recorded vote in the Câmara dos Deputados.
struct BrazilVote: Identifiable, Codable, Hashable {
    let id: UUID
    /// The Câmara's vote identifier, e.g. "2265603-43" — a proposal id plus a
    /// sequence number. Stable within a legislatura.
    let voteID: String
    /// What was voted on, from the votação's `descricao`.
    let subject: String
    /// The body that held the vote, e.g. "PLEN" (plenário) or a committee sigla.
    let organ: String?
    /// The outcome as reported (`descricaoResultado`), e.g. "Aprovada",
    /// "Rejeitada". `nil` when not reported — `passed` then falls back to
    /// `approvalFlag` / the tally.
    let outcome: String?
    /// The API's `aprovacao` flag (1 = approved, 0 = rejected), when present.
    let approvalFlag: Int?
    let date: Date?
    let yesCount: Int
    let noCount: Int
    let abstainCount: Int
    let otherCount: Int
    /// Per-member breakdown, from `/votacoes/{id}/votos`. Empty on a row that
    /// only came from the `/votacoes` list (the feed) and hasn't been expanded.
    let memberVotes: [BrazilMemberVote]

    init(
        id: UUID = UUID(),
        voteID: String,
        subject: String,
        organ: String? = nil,
        outcome: String? = nil,
        approvalFlag: Int? = nil,
        date: Date? = nil,
        yesCount: Int = 0,
        noCount: Int = 0,
        abstainCount: Int = 0,
        otherCount: Int = 0,
        memberVotes: [BrazilMemberVote] = []
    ) {
        self.id = id
        self.voteID = voteID
        self.subject = subject
        self.organ = organ
        self.outcome = outcome
        self.approvalFlag = approvalFlag
        self.date = date
        self.yesCount = yesCount
        self.noCount = noCount
        self.abstainCount = abstainCount
        self.otherCount = otherCount
        self.memberVotes = memberVotes
    }

    /// Whether the motion carried.
    var passed: Bool {
        if let outcome {
            let lower = outcome.lowercased()
            if lower.contains("aprovad") { return true }
            if lower.contains("rejeitad") || lower.contains("prejudicad") { return false }
        }
        if let approvalFlag { return approvalFlag == 1 }
        return yesCount > noCount
    }

    /// e.g. "Sim 402 · Não 98 · Abstenção 3".
    var tallyDescription: String {
        "Sim \(yesCount) · Não \(noCount) · Abstenção \(abstainCount)"
    }
}
