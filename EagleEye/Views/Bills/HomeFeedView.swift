//
//  HomeFeedView.swift
//  EagleEye
//
//  The center "Home" tab: a feed of bills moving through Congress.
//

import SwiftUI

struct HomeFeedView: View {
    let bills: [Bill]
    var isLoading: Bool = false /// True while bills are being fetched and there's nothing to show yet.
    var statusMessage: String? = nil /// A note shown above the feed when the latest refresh couldn't replace the data.
    var isLoadingMore: Bool = false /// True while an additional page is being fetched below the current bills.
    var onRefresh: (() async -> Void)? = nil /// Pull-to-refresh handler; omitted in previews and when not applicable.
    var onLoadMore: (() async -> Void)? = nil /// Called when the user scrolls near the bottom, to fetch the next page.
    /// A bill to open immediately, e.g. tapped from the home screen widget.
    /// Consumed (set back to `nil`) once pushed, so tapping the widget again
    /// still navigates even if the feed is already showing that bill.
    @Binding var deepLinkedBill: LegislationRef?

    @State private var path = NavigationPath()
    @State private var isSearchPresented = false
    @State private var isSavedBillsPresented = false

    init(
        bills: [Bill],
        isLoading: Bool = false,
        statusMessage: String? = nil,
        isLoadingMore: Bool = false,
        onRefresh: (() async -> Void)? = nil,
        onLoadMore: (() async -> Void)? = nil,
        deepLinkedBill: Binding<LegislationRef?> = .constant(nil)
    ) {
        self.bills = bills
        self.isLoading = isLoading
        self.statusMessage = statusMessage
        self.isLoadingMore = isLoadingMore
        self.onRefresh = onRefresh
        self.onLoadMore = onLoadMore
        self._deepLinkedBill = deepLinkedBill
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if bills.isEmpty && isLoading {
                    ProgressView("Loading bills…")
                } else if bills.isEmpty {
                    errorCollectingBills
                } else {
                    List {
                        ForEach(bills) { bill in
                            NavigationLink(value: bill) {
                                BillRow(bill: bill)
                            }
                            // Pin the row separator to the leading edge so it
                            // spans the full width; otherwise SwiftUI insets it
                            // to align with the row's content and it only covers
                            // the right portion of the screen.
                            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                            .onAppear {
                                // Fire a bit before the true last row so the next
                                // page is ready before the user hits the bottom.
                                guard let index = bills.firstIndex(where: { $0.id == bill.id }) else { return }
                                if index >= bills.count - 3 {
                                    Task { await onLoadMore?() }
                                }
                            }
                        }
                        if isLoadingMore {
                            HStack {
                                Spacer()
                                ProgressView()
                                Spacer()
                            }
                            .listRowSeparator(.hidden)
                            .accessibilityLabel("Loading more bills")
                        }
                    }
                    .listStyle(.plain)
                    .refreshable {
                        await onRefresh?()
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                // The empty-state below already surfaces `statusMessage` itself,
                // so the banner is only needed when there are bills on screen
                // for it to sit above.
                if let statusMessage, !bills.isEmpty {
                    FeedStatusBanner(text: statusMessage)
                }
            }
            .navigationTitle("Recent Bills")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isSavedBillsPresented = true
                    } label: {
                        Image(systemName: "bookmark")
                    }
                    .accessibilityLabel("Saved Bills")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isSearchPresented = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search Bills")
                }
            }
            .navigationDestination(for: Bill.self) { bill in
                BillDetailView(bill: bill)
            }
            .navigationDestination(for: LegislationRef.self) { reference in
                MemberBillDetailView(reference: reference)
            }
        }
        .onChange(of: deepLinkedBill, initial: true) { _, newValue in
            guard let newValue else { return }
            path.append(newValue)
            deepLinkedBill = nil
        }
        .sheet(isPresented: $isSearchPresented) {
            BillSearchView(bills: bills)
        }
        .sheet(isPresented: $isSavedBillsPresented) {
            SavedBillsView()
        }
    }

    /// Shown when the feed failed to load and there's nothing cached to fall
    /// back on.
    private var errorCollectingBills: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("Error collecting recent bill information")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let onRefresh {
                Button {
                    Task { await onRefresh() }
                } label: {
                    Text("Try Again")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: 200)
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A thin banner shown above the feed when the most recent refresh failed or
/// returned nothing, so the user knows the bills below may be out of date.
private struct FeedStatusBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text(text)
                .font(.footnote)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.orange)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// A single row in the home feed: bill name as the title, summary as the description.
/// Also reused by `BillSearchView`, so results read identically to the feed.
struct BillRow: View {
    let bill: Bill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatusBadge(status: bill.status, chamber: bill.chamber, failedChamber: bill.failedChamber)
                    .layoutPriority(1)

                if bill.topics.isEmpty {
                    Spacer(minLength: 8)
                } else {
                    TopicPillStrip(topics: bill.topics)
                }

                // Kept at full size and laid out first so a wide topic strip
                // fades out before it ever reaches the date.
                Text(bill.latestActionDate, format: .dateTime.month().day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            }

            Text(bill.displayName)
                .font(.headline)

            Text(bill.summary.replacingOccurrences(of: "\n", with: " "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A horizontal row of topic pills that takes the slack between the status
/// badge and the date. When the pills are wider than the available space they
/// overflow to the trailing edge and fade out, rather than pushing into (or
/// hiding) the date.
private struct TopicPillStrip: View {
    let topics: [String]

    var body: some View {
        // A hidden, single-character element drives the height (matching the
        // pills' font + vertical padding, so it scales with Dynamic Type) and
        // gives the strip a tiny minimum width. The real pills live in an
        // overlay so their width never forces the row wider or squashes the
        // status badge — anything past the trailing edge is clipped and faded.
        // The font/padding here must match the pills below, otherwise the mask
        // is shorter than the pills and clips them vertically. It's a Label (not
        // plain text) so the icon's height is accounted for.
        Label(" ", systemImage: "tag")
            .font(.caption)
            .padding(.vertical, 5)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                HStack(spacing: 6) {
                    ForEach(topics, id: \.self) { topic in
                        HStack(spacing: 4) {
                            Image(systemName: PolicyArea.symbolName(for: topic))
                                .accessibilityHidden(true)
                            Text(topic)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.secondary.opacity(0.1), in: .capsule)
                        .fixedSize()
                    }
                }
            }
            .mask(
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 20)
                }
            )
        }
}

/// A colored pill describing where the bill is in the process, with the
/// chamber folded into a single label (e.g. "Introduced to the House"). A
/// defeated bill reads in red as "Failed in {chamber}" instead.
struct StatusBadge: View {
    let status: BillStatus
    let chamber: Chamber
    /// The chamber that voted the bill down, when it was defeated. Overrides the
    /// stage label and tint to a red "Failed in {chamber}" pill.
    var failedChamber: Chamber? = nil

    @Environment(\.colorScheme) private var colorScheme

    /// A brighter blue in dark mode, where the stock system blue reads too dark
    /// against the near-black feed background.
    private var blue: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.66, blue: 1.0) : .blue
    }

    private var label: String {
        if let failedChamber {
            return "Failed in \(failedChamber.rawValue)"
        }
        return status.displayLabel(chamber: chamber)
    }

    private var symbolName: String {
        failedChamber == nil ? status.symbolName(chamber: chamber) : "xmark.circle"
    }

    private var foregroundColor: Color {
        if failedChamber != nil { return .red }
        switch status.tint {
        case "blue": return blue
        case "green": return .green
        default: return .secondary
        }
    }

    private var backgroundColor: Color {
        if failedChamber != nil { return .red.opacity(colorScheme == .dark ? 0.18 : 0.1) }
        switch status.tint {
        case "blue": return blue.opacity(colorScheme == .dark ? 0.18 : 0.1)
        case "green": return .green.opacity(0.1)
        // Distinct gray for the fallback; systemGray5 reads too bright in dark
        // mode, so drop to the darker systemGray6 there.
        default: return colorScheme == .dark ? Color(.systemGray6) : Color(.systemGray5)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text(label)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(backgroundColor, in: .capsule)
    }
}

#if DEBUG
#Preview {
    HomeFeedView(bills: SampleData.bills)
        .environment(BookmarksStore())
}
#endif
