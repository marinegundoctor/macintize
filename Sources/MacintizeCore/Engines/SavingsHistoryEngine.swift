import Foundation

public enum SavingsHistoryEngine {
    public static func loadEvents(from url: URL = SystemPaths.savingsHistoryURL) -> [SavingsEvent] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SavingsEvent].self, from: data)) ?? []
    }

    @discardableResult
    public static func record(
        kind: SavingsEventKind,
        label: String,
        itemCount: Int,
        bytesSaved: Int64,
        timestamp: Date = Date(),
        to url: URL = SystemPaths.savingsHistoryURL
    ) -> SavingsEvent {
        let event = SavingsEvent(
            timestamp: timestamp,
            kind: kind,
            label: label,
            itemCount: itemCount,
            bytesSaved: max(0, bytesSaved)
        )
        var events = loadEvents(from: url)
        events.insert(event, at: 0)
        if events.count > 1000 {
            events = Array(events.prefix(1000))
        }
        try? saveEvents(events, to: url)
        return event
    }

    public static func clearHistory(at url: URL = SystemPaths.savingsHistoryURL) {
        try? FileManager.default.removeItem(at: url)
    }

    public static func summarize(_ events: [SavingsEvent], now: Date = Date(), calendar: Calendar = .current) -> SavingsSummary {
        let startOfToday = calendar.startOfDay(for: now)
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: startOfToday) ?? startOfToday

        var today: Int64 = 0
        var week: Int64 = 0
        var month: Int64 = 0
        var allTime: Int64 = 0
        var byKind: [SavingsEventKind: Int64] = [:]

        for event in events {
            let bytes = max(0, event.bytesSaved)
            allTime += bytes
            byKind[event.kind, default: 0] += bytes
            if event.timestamp >= startOfToday {
                today += bytes
            }
            if event.timestamp >= sevenDaysAgo {
                week += bytes
            }
            if event.timestamp >= thirtyDaysAgo {
                month += bytes
            }
        }

        return SavingsSummary(
            todayBytes: today,
            weekBytes: week,
            monthBytes: month,
            allTimeBytes: allTime,
            totalEvents: events.count,
            byKind: byKind
        )
    }

    private static func saveEvents(_ events: [SavingsEvent], to url: URL) throws {
        try SystemPaths.ensurePrivateDirectory(at: url.deletingLastPathComponent(), permissions: 0o700)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(events)
        try data.write(to: url, options: [.atomic])
    }
}
