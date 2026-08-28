import Foundation
import SwiftData
import Combine

@MainActor
final class GridViewModel: ObservableObject {
    private let context: ModelContext
    private let calendar: Calendar

    /// Today in the user's current calendar/timezone, normalized to start of day.
    let today: Date

    /// Currently selected month (1...12).
    @Published var selectedMonth: Int {
        didSet { refreshMonth() }
    }

    /// Currently selected year (e.g., 2026).
    @Published var selectedYear: Int {
        didSet { refreshMonth() }
    }

    /// All entries in the selected month, keyed by `TimeEntry.dayHourKey`.
    /// Populated in one batched fetch by `refreshMonth()` instead of a
    /// per-cell SwiftData query.
    @Published private(set) var entriesByKey: [String: TimeEntry] = [:]

    /// All days in the selected month (each normalized to start of day).
    /// This is derived from `selectedYear` and `selectedMonth` so it always
    /// stays in sync when either of those values change.
    var daysInSelectedMonth: [Date] {
        guard let startOfMonth = calendar.date(from: DateComponents(year: selectedYear, month: selectedMonth, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: startOfMonth) else {
            return []
        }

        let days: [Date] = range.compactMap { day -> Date? in
            calendar.date(from: DateComponents(year: selectedYear, month: selectedMonth, day: day))?.startOfDay
        }
        return days
    }

    convenience init() {
        let schema = Schema([TimeEntry.self])
        let container = try! ModelContainer(for: schema)
        let context = ModelContext(container)
        self.init(context: context)
    }

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar

        let today = Date().startOfDay
        self.today = today
        let comps = calendar.dateComponents([.year, .month], from: today)
        self.selectedYear = comps.year ?? 2000
        self.selectedMonth = comps.month ?? 1

        refreshMonth()
    }

    // MARK: - Month handling

    /// Convenience helpers to adjust the current month from the UI.
    func setMonth(year: Int, month: Int) {
        selectedYear = year
        selectedMonth = month
    }

    func incrementMonth(by offset: Int) {
        guard let date = calendar.date(from: DateComponents(year: selectedYear, month: selectedMonth, day: 1)),
              let newDate = calendar.date(byAdding: .month, value: offset, to: date) else { return }
        let comps = calendar.dateComponents([.year, .month], from: newDate)
        selectedYear = comps.year ?? selectedYear
        selectedMonth = comps.month ?? selectedMonth
    }

    /// Fetches every `TimeEntry` in the selected month in one query and
    /// rebuilds `entriesByKey`. Called on init and whenever the selected
    /// month/year changes.
    func refreshMonth() {
        guard let start = calendar.date(from: DateComponents(year: selectedYear, month: selectedMonth, day: 1)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else {
            entriesByKey = [:]
            return
        }

        let descriptor = FetchDescriptor<TimeEntry>(
            predicate: #Predicate { $0.date >= start && $0.date < end }
        )

        let entries = (try? context.fetch(descriptor)) ?? []
        entriesByKey = Dictionary(uniqueKeysWithValues: entries.map { ($0.dayHourKey, $0) })
    }

    // MARK: - Public API used by Views

    /// Returns the persisted entry for a given logical day + hour, if one exists.
    func entry(for date: Date, hour: Int) -> TimeEntry? {
        entriesByKey[TimeEntry.makeDayHourKey(for: date, hour: hour)]
    }

    /// Sets the activity for a given (date, hour) slot by updating or inserting
    /// a `TimeEntry` in SwiftData, then saving the `ModelContext`.
    func set(category: ActivityCategory, for date: Date, hour: Int) {
        let day = date.startOfDay
        let clampedHour = max(0, min(23, hour))
        let key = TimeEntry.makeDayHourKey(for: day, hour: clampedHour)

        let entry: TimeEntry
        if let existing = entriesByKey[key] {
            existing.category = category
            entry = existing
        } else {
            let new = TimeEntry(date: day, hour: clampedHour, category: category)
            context.insert(new)
            entry = new
        }

        // In case of a rare race that violates the unique constraint,
        // SwiftData will throw here; for the MVP we ignore the error.
        try? context.save()
        entriesByKey[key] = entry
    }

    /// Deletes the `TimeEntry` for a given (date, hour) slot, if one exists.
    func clear(date: Date, hour: Int) {
        let day = date.startOfDay
        let clampedHour = max(0, min(23, hour))
        let key = TimeEntry.makeDayHourKey(for: day, hour: clampedHour)

        guard let existing = entriesByKey[key] else { return }
        context.delete(existing)
        try? context.save()
        entriesByKey.removeValue(forKey: key)
    }
}
