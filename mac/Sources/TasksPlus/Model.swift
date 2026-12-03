import Foundation
import SwiftUI

struct SubTask: Codable, Identifiable, Equatable {
    var id: String
    var text: String
    var done: Bool
    var priority: String?

    var json: [String: Any] {
        ["id": id, "text": text, "done": done, "priority": priority ?? ""]
    }
}

struct TaskItem: Codable, Identifiable, Equatable {
    var id: String
    var text: String
    var done: Bool
    var created: Double?
    var due: String?
    var priority: String?
    var notes: String?
    var subtasks: [SubTask]?

    var subs: [SubTask] { subtasks ?? [] }

    /// Same order as the Home Assistant page: priority, then soonest date, then when added.
    static func order(_ a: TaskItem, _ b: TaskItem) -> Bool {
        a.sortKey < b.sortKey
    }

    private var sortKey: (Int, Int, Int, String, Double) {
        let d = due ?? ""
        return (done ? 1 : 0, Priority.rank(priority), d.isEmpty ? 1 : 0, d, created ?? 0)
    }
}

struct TaskListResponse: Codable {
    var tasks: [TaskItem]
}

enum Priority {
    static let all = ["high", "medium", "low"]

    static func rank(_ p: String?) -> Int {
        switch p {
        case "high": return 0
        case "medium": return 1
        case "low": return 2
        default: return 3
        }
    }

    static func label(_ p: String?) -> String {
        switch p {
        case "high": return "High"
        case "medium": return "Medium"
        case "low": return "Low"
        default: return "None"
        }
    }

    static func color(_ p: String?) -> Color {
        switch p {
        case "high": return Color(red: 0.90, green: 0.22, blue: 0.21)
        case "medium": return Color(red: 0.98, green: 0.55, blue: 0.0)
        case "low": return Color(red: 0.26, green: 0.63, blue: 0.28)
        default: return Color.clear
        }
    }
}

enum DueKind { case overdue, soon, later }

/// Dates are stored as "YYYY-MM-DD" in your own calendar.
enum DateUtil {
    private static let storage: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func display(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate(format)
        return f
    }

    static func string(_ date: Date) -> String { storage.string(from: date) }

    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return storage.date(from: s)
    }

    static func label(_ s: String?) -> (String, DueKind)? {
        guard let date = date(s) else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        let sameYear = cal.component(.year, from: date) == cal.component(.year, from: Date())
        let pretty = display(sameYear ? "EEEdMMM" : "dMMMyyyy").string(from: date)
        if days < 0 { return ("Overdue · \(pretty)", .overdue) }
        if days == 0 { return ("Due today", .soon) }
        if days == 1 { return ("Due tomorrow", .soon) }
        if days < 7 { return ("Due \(display("EEEE").string(from: date))", .later) }
        return ("Due \(pretty)", .later)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
