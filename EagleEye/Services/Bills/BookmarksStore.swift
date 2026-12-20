//
//  BookmarksStore.swift
//  EagleEye
//
//  Tracks bills the user has bookmarked, and fires a local notification when a
//  bookmarked bill's status changes between refreshes (e.g. it clears a
//  chamber, is defeated, or is enacted).
//

import Foundation
import Observation

@MainActor
@Observable
final class BookmarksStore {
    private(set) var bookmarkedKeys: Set<String> = []

    /// The fully resolved bookmarked bills, newest action first, so a screen
    /// can list them without re-fetching. Populated by `refresh(feedBills:)`
    /// (run on every foreground/scenePhase pass) and kept in sync as the user
    /// toggles bookmarks. Empty until the first refresh resolves the keys.
    private(set) var bookmarkedBills: [Bill] = []

    /// The status snapshot recorded the last time each bookmarked bill was seen,
    /// keyed by `Bill.stableKey`, so a later refresh can tell whether it changed.
    private var lastKnownSnapshots: [String: String] = [:]

    /// Used to re-fetch bookmarked bills that have dropped out of the recent feed.
    private let service: CongressService
    private let defaults: UserDefaults
    /// Injected so tests can capture notifications instead of posting them.
    private let post: (_ title: String, _ body: String) async -> Void

    init(
        service: CongressService = CongressService(),
        defaults: UserDefaults = .standard,
        post: @escaping (_ title: String, _ body: String) async -> Void = { title, body in
            await LocalNotifications.post(title: title, body: body)
        }
    ) {
        self.service = service
        self.defaults = defaults
        self.post = post
        bookmarkedKeys = Self.loadBookmarks(from: defaults)
        lastKnownSnapshots = Self.loadSnapshots(from: defaults)
    }

    /// The bills whose changes this store announces, for the other notifiers to
    /// stand down on: everything bookmarked, plus bookmarked bills that became
    /// law. Those lose their bookmark the moment they're announced, so going by
    /// `bookmarkedKeys` alone let "New Law" announce the same bill again.
    var announcedKeys: Set<String> {
        bookmarkedKeys.union(Self.loadAnnouncedLaws(from: defaults))
    }

    func isBookmarked(_ bill: Bill) -> Bool {
        guard let key = bill.stableKey else { return false }
        return bookmarkedKeys.contains(key)
    }

    /// Toggles the bookmark for a bill, requesting notification permission the
    /// first time the user bookmarks anything.
    func toggleBookmark(for bill: Bill) {
        guard let key = bill.stableKey else { return }
        if bookmarkedKeys.contains(key) {
            bookmarkedKeys.remove(key)
            lastKnownSnapshots.removeValue(forKey: key)
            bookmarkedBills.removeAll { $0.stableKey == key }
        } else {
            bookmarkedKeys.insert(key)
            // Record the bill's current standing so the next refresh only
            // notifies about changes that happen *after* bookmarking it.
            lastKnownSnapshots[key] = Self.snapshot(for: bill)
            bookmarkedBills.removeAll { $0.stableKey == key }
            bookmarkedBills = Self.sortedByLatestAction(bookmarkedBills + [bill])
            Task { await LocalNotifications.ensureAuthorized() }
        }
        saveBookmarks()
        saveSnapshots()
    }

    /// Brings every bookmarked bill up to date and notifies about any that
    /// changed. Bills still present in the recent feed are read straight from
    /// `feedBills`; bookmarks that have since dropped out of the feed are fetched
    /// individually by identifier, so tracking never goes stale just because a
    /// bill scrolled off the top of Congress's recent-activity list. Safe to run
    /// from a background refresh — the store is entirely UserDefaults-backed.
    func refresh(feedBills: [Bill]) async {
        reloadPersistedState()
        guard !bookmarkedKeys.isEmpty else {
            bookmarkedBills = []
            return
        }

        let feedByKey = Dictionary(
            feedBills.compactMap { bill in bill.stableKey.map { ($0, bill) } },
            uniquingKeysWith: { first, _ in first }
        )

        var bills: [Bill] = []
        for key in bookmarkedKeys {
            if let inFeed = feedByKey[key] {
                bills.append(inFeed)
            } else if let reference = Self.reference(fromKey: key),
                      let fetched = await service.billDetail(for: reference) {
                bills.append(fetched)
            }
        }
        await checkForUpdates(in: bills)
        // `checkForUpdates` may drop bookmarks that have reached a dead end, so
        // filter against the surviving keys before publishing the list.
        bookmarkedBills = Self.sortedByLatestAction(
            bills.filter { $0.stableKey.map(bookmarkedKeys.contains) ?? false }
        )
    }

    /// Bookmarked bills ordered newest legislative action first, so the saved
    /// list leads with whatever moved most recently.
    private static func sortedByLatestAction(_ bills: [Bill]) -> [Bill] {
        bills.sorted { $0.latestActionDate > $1.latestActionDate }
    }

    /// Compares freshly fetched bills against the last known status of each
    /// bookmarked bill and fires a local notification for anything that changed.
    /// Once a bookmarked bill reaches a dead end — defeated on the floor, or
    /// signed into law — its bookmark is dropped and the user is notified of
    /// the outcome, since there's no further progress left to track.
    ///
    /// Everything is recorded *before* the first alert is posted. Posting
    /// suspends, and a refresh that overlaps this one (launch starts two) would
    /// otherwise read the old snapshots and announce the same changes again.
    func checkForUpdates(in bills: [Bill]) async {
        reloadPersistedState()
        guard !bookmarkedKeys.isEmpty else { return }
        // The category switch only silences the alerts; the snapshots and the
        // dead-end cleanup still run so tracking stays correct.
        let isAnnouncing = NotificationCategory.savedBills.isEnabled(in: defaults)
        var changed: [Bill] = []
        var terminalKeys: Set<String> = []
        var announcedLaws = Self.loadAnnouncedLaws(from: defaults)
        for bill in bills {
            guard let key = bill.stableKey, bookmarkedKeys.contains(key) else { continue }
            let previous = lastKnownSnapshots[key]
            let current = Self.snapshot(for: bill)
            lastKnownSnapshots[key] = current
            guard let previous, previous != current else { continue }
            changed.append(bill)
            if bill.failed || bill.status == .enacted {
                terminalKeys.insert(key)
            }
            if isAnnouncing, bill.status == .enacted {
                announcedLaws.insert(key)
            }
        }
        if !terminalKeys.isEmpty {
            bookmarkedKeys.subtract(terminalKeys)
            terminalKeys.forEach { lastKnownSnapshots.removeValue(forKey: $0) }
            defaults.set(Array(announcedLaws), forKey: Self.announcedLawsKey)
            saveBookmarks()
        }
        saveSnapshots()

        guard isAnnouncing else { return }
        for bill in changed {
            await post(bill.displayName, Self.notificationBody(for: bill))
        }
    }

    /// A comparable fingerprint of a bill's standing: its stage plus whichever
    /// chamber defeated it, if any.
    private static func snapshot(for bill: Bill) -> String {
        "\(bill.status.rawValue)|\(bill.failedChamber?.rawValue ?? "")"
    }

    /// The notification body for a changed bookmarked bill: which chamber
    /// defeated it, or its new stage label.
    private static func notificationBody(for bill: Bill) -> String {
        bill.failedChamber?.failedLabel ?? bill.status.displayLabel(chamber: bill.chamber)
    }

    /// Rebuilds a `LegislationRef` from a persisted bookmark key (e.g.
    /// "119-HR-1842") so a bookmarked bill can be re-fetched by identifier.
    /// Keys always come from `Bill.stableKey`, which joins the numeric congress,
    /// the alphabetic measure type, and the numeric measure number with hyphens.
    private static func reference(fromKey key: String) -> LegislationRef? {
        let parts = key.split(separator: "-", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, let congress = Int(parts[0]) else { return nil }
        return LegislationRef(
            congress: congress,
            type: String(parts[1]),
            number: String(parts[2]),
            title: ""
        )
    }

    // MARK: - Persistence

    private static let bookmarksKey = "bookmarkedBillKeys"
    private static let snapshotsKey = "bookmarkedBillSnapshots"
    private static let announcedLawsKey = "bookmarksStore.announcedLaws.v1"

    /// Picks up what another instance recorded. The background refresh runs its
    /// own throwaway store in this same process, and may have announced a
    /// bill's outcome and dropped its bookmark since this one last looked.
    /// Every change is saved as it's made, so what's on disk is always current.
    private func reloadPersistedState() {
        let persisted = Self.loadBookmarks(from: defaults)
        // Assigned only when different, so views observing it don't re-render.
        if persisted != bookmarkedKeys { bookmarkedKeys = persisted }
        lastKnownSnapshots = Self.loadSnapshots(from: defaults)
    }

    private static func loadBookmarks(from defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: bookmarksKey) ?? [])
    }

    private func saveBookmarks() {
        defaults.set(Array(bookmarkedKeys), forKey: Self.bookmarksKey)
    }

    private static func loadSnapshots(from defaults: UserDefaults) -> [String: String] {
        defaults.dictionary(forKey: snapshotsKey) as? [String: String] ?? [:]
    }

    private func saveSnapshots() {
        defaults.set(lastKnownSnapshots, forKey: Self.snapshotsKey)
    }

    private static func loadAnnouncedLaws(from defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: announcedLawsKey) ?? [])
    }
}
