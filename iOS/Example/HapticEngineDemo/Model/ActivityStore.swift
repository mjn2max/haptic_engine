//
// ActivityStore.swift
// HapticEngineDemo
//

import Foundation
import HapticEngine
import SwiftData

/// One pattern played, as saved: see `ActivityStore`.
@Model
final class ActivityRecord {
    #Index<ActivityRecord>([\.date])

    @Attribute(.unique) var id: UUID
    var date: Date
    /// The pattern's raw value. A pattern renamed or removed since is skipped on loading, rather than
    /// failing the whole log.
    var pattern: String

    init(id: UUID, date: Date, pattern: String) {
        self.id = id
        self.date = date
        self.pattern = pattern
    }
}

/// Where the activity log is saved between launches, with SwiftData: the newest `limit` entries, the
/// oldest going first.
///
/// `HapticDemoModel` keeps the log in memory too, for the screen to read, and writes each change through.
/// Saved right away, so a quit or a crash loses nothing.
///
/// All of it on a queue of its own: opening the store held up the launch, and saving each play held up the
/// main thread just as the tapped pattern started animating. Serial, so changes are saved in the order they're
/// made: a delete can't overtake the add before it, as it could from separate tasks calling an actor.
// `@unchecked` because the context and count are only ever touched on `queue`.
final class ActivityStore: @unchecked Sendable {
    static let limit = 1000

    private let queue = DispatchQueue(label: "dev.codepassion.HapticEngineDemo.activity", qos: .userInitiated)
    private let makeContainer: @Sendable () -> ModelContainer
    /// Opened by the first use, on `queue`.
    private lazy var context: ModelContext = {
        let context = ModelContext(makeContainer())
        context.autosaveEnabled = false
        return context
    }()
    /// How many records are saved, kept as they change so a play needn't ask the store.
    private lazy var count = countRecords() ?? 0

    init(container: @escaping @Sendable () -> ModelContainer) {
        makeContainer = container
    }

    /// In the app's Application Support folder. Should that fail, as when the disk is full, in memory:
    /// the log then lasts until the app quits, as it used to, rather than the app failing to launch.
    static func onDisk() -> ActivityStore {
        ActivityStore { (try? ModelContainer(for: ActivityRecord.self)) ?? makeInMemoryContainer() }
    }

    /// For tests, previews and UI tests, which start empty and save nothing.
    static func inMemory() -> ActivityStore {
        ActivityStore { makeInMemoryContainer() }
    }

    private static func makeInMemoryContainer() -> ModelContainer {
        // An in-memory store has no file to fail on.
        try! ModelContainer(for: ActivityRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// Hands over the saved entries, newest first, as they are before any change made after this call.
    func load(then handle: @escaping @MainActor @Sendable ([HapticDemoModel.LogEntry]) -> Void) {
        queue.async {
            let entries = self.fetch()
            Task { @MainActor in handle(entries) }
        }
    }

    /// The saved entries, newest first, once every change so far is saved. Waits, so for tests only.
    func load() -> [HapticDemoModel.LogEntry] {
        queue.sync { fetch() }
    }

    func add(_ entry: HapticDemoModel.LogEntry) {
        queue.async { [self] in
            // Before inserting, which the first count would otherwise include.
            count += 1
            context.insert(ActivityRecord(id: entry.id, date: entry.date, pattern: entry.pattern.rawValue))
            removeOldest()
            save()
        }
    }

    func delete(_ id: UUID) {
        queue.async { [self] in
            try? context.delete(model: ActivityRecord.self, where: #Predicate { $0.id == id })
            count = countRecords() ?? max(count - 1, 0)
            save()
        }
    }

    func deleteAll() {
        queue.async { [self] in
            try? context.delete(model: ActivityRecord.self)
            count = 0
            save()
        }
    }

    // MARK: On `queue`

    private func fetch() -> [HapticDemoModel.LogEntry] {
        var newestFirst = FetchDescriptor<ActivityRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        newestFirst.fetchLimit = Self.limit
        let records = (try? context.fetch(newestFirst)) ?? []
        return records.compactMap { record in
            HapticPattern(rawValue: record.pattern).map {
                HapticDemoModel.LogEntry(id: record.id, date: record.date, pattern: $0)
            }
        }
    }

    private func countRecords() -> Int? {
        try? context.fetchCount(FetchDescriptor<ActivityRecord>())
    }

    /// Down to the limit. Only looks at the store once there's something to remove.
    private func removeOldest() {
        guard count > Self.limit else { return }
        var oldestFirst = FetchDescriptor<ActivityRecord>(sortBy: [SortDescriptor(\.date)])
        oldestFirst.fetchLimit = count - Self.limit
        for record in (try? context.fetch(oldestFirst)) ?? [] {
            context.delete(record)
            count -= 1
        }
    }

    private func save() {
        // Nothing to recover: the log in memory is still right, and the next change tries again.
        try? context.save()
    }
}
