//
//  RepresentativeDetailView+MoneyTab.swift
//  EagleEye
//
//  The Money tab's sections — the (currently hidden) "Beats the Market" meter,
//  STOCK Act stock-trade disclosures, and top PAC / individual funders. Split
//  out of RepresentativeDetailView.swift with no behavior change.
//

import SwiftUI

extension RepresentativeDetailView {
    // MARK: - Money tab

    /// The published year-end report the "Beats the Market" figures come from,
    /// linked from the states where the member isn't ranked.
    var tradingReportURL: URL? {
        URL(string: "https://unusualwhales.com/congress-trading-report-2025")
    }

    /// The distinct things the "Beats the Market" section can show, in priority
    /// order: a ranked return, a "doesn't trade" note, or one of the not-ranked
    /// explanations.
    enum MarketState {
        /// Listed in the year-end snapshot — show the return card.
        case ranked(MarketPerformance)
        /// Publicly known not to trade individual stocks (blind trust / funds).
        case abstains(note: String)
        /// Trades, but disclosed nothing in the past year (House members only).
        case noRecentTrades
        /// Has recent disclosed trades but isn't in the year-end snapshot.
        case tradesUnranked
        /// Trading can't be classified here (e.g. senators) — point at the report.
        case unranked
    }

    /// Resolves which state to show from the snapshot, the curated abstainer
    /// list, and the member's disclosed-trade count.
    var marketState: MarketState {
        if let performance = member.marketPerformance {
            return .ranked(performance)
        }
        if let note = MarketPerformanceService().abstention(for: member) {
            return .abstains(note: note)
        }
        // Both chambers' disclosure sources give a real recent-trade count; if
        // that source couldn't be reached, fall through to the generic link.
        if let activity = member.tradingActivity, activity.isCovered {
            return activity.recentReportCount > 0 ? .tradesUnranked : .noRecentTrades
        }
        return .unranked
    }

    /// The "Beats the Market" indicator. Shows the member's estimated annual
    /// return vs. the S&P 500 when the year-end report lists them; otherwise a
    /// state that reflects what we do know about their trading.
    @ViewBuilder
    var marketMeterSection: some View {
        ProfileSection(title: "Beats the Market", systemImage: "gauge.medium") {
            switch marketState {
            case .ranked(let performance):
                MarketMeter(performance: performance)

            case .abstains(let note):
                VStack(alignment: .leading, spacing: 6) {
                    Label {
                        Text("Doesn't trade individual stocks")
                            .font(.subheadline.weight(.semibold))
                    } icon: {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    }
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .noRecentTrades:
                EmptyNote("No individual stock trades disclosed in the past year.")

            case .tradesUnranked:
                VStack(alignment: .leading, spacing: 10) {
                    EmptyNote("Has disclosed stock trades, but isn't among the top performers named in the latest year-end report.")
                    ContactRow(systemImage: "arrow.up.right.square", text: "View the trading report", url: tradingReportURL)
                }

            case .unranked:
                VStack(alignment: .leading, spacing: 10) {
                    EmptyNote("Isn't among the members named in the latest year-end trading report, which highlights the most notable market-beating traders.")
                    ContactRow(systemImage: "arrow.up.right.square", text: "View the trading report", url: tradingReportURL)
                }
            }
        }
    }

    /// STOCK Act stock-trade disclosures — a real count of Periodic Transaction
    /// Reports from the House Clerk's index or the Senate eFD search, whichever
    /// covers the member's chamber.
    @ViewBuilder
    var tradingSection: some View {
        if let activity = member.tradingActivity {
            ProfileSection(title: "Stock Trades", systemImage: "chart.line.uptrend.xyaxis") {
                VStack(alignment: .leading, spacing: 10) {
                    if !activity.isCovered {
                        EmptyNote("Stock-trade filings aren't available right now — view them on the disclosure portal.")
                    } else if activity.recentReportCount > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(activity.recentReportCount)")
                                .font(.title.bold())
                                .contentTransition(.numericText())
                            Text(activity.recentReportCount == 1
                                ? String(localized: "stock-trade disclosure in the past year", comment: "Label next to a count of 1, describing a stock-trade disclosure filed in the past year.")
                                : String(localized: "stock-trade disclosures in the past year", comment: "Label next to a count greater than 1, describing stock-trade disclosures filed in the past year."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        if let date = activity.latestReportDate {
                            Text("Most recent: \(date.formatted(.dateTime.month().day().year()))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } /*else {
                        EmptyNote("No stock-trade disclosures filed in the past year.")
                    }*/

                    if let url = activity.disclosureURL {
                        ContactRow(
                            systemImage: "arrow.up.right.square",
                            text: activity.isCovered ? "View latest filing" : "View disclosure portal",
                            url: url
                        )
                    }

                    Text("Periodic Transaction Reports disclosed under the STOCK Act.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    var pacFundersSection: some View {
        ProfileSection(title: "Top PAC Funders", systemImage: "dollarsign.circle") {
            if member.funders.isEmpty {
                if isEnriching {
                    loadingNote
                } else if !isFinanceConfigured {
                    EmptyNote("Add an OpenFEC API key to load top PAC funders.")
                } else {
                    EmptyNote("Funding data unavailable.")
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(member.funders, id: \.self) { funder in
                        FunderRow(funder: funder)
                    }
                    Text("Direct contributions from each organization's political action committee (PAC). Federal law bars companies and unions from donating to candidates directly.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
        }
    }

    /// Top individual contributors, grouped by employer or occupation.
    var individualFundersSection: some View {
        ProfileSection(title: "Top Individual Funders", systemImage: "person.2") {
            if member.individualFunders.isEmpty {
                if isEnriching {
                    loadingNote
                } else if !isFinanceConfigured {
                    EmptyNote("Add an OpenFEC API key to load top individual funders.")
                } else {
                    EmptyNote("Individual contributor data unavailable.")
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(member.individualFunders, id: \.self) { funder in
                        FunderRow(funder: funder)
                    }
                    Text("Individual donations totaled by the employer or occupation each contributor reported. \"Employees\" means staff of that organization gave personally — the organization itself cannot.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
        }
    }
}
