import Foundation
import SwiftUI

/// Holds the list and sends every change to Home Assistant.
@MainActor
final class TaskStore: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var error: String?
    @Published var loading = false
    @Published var configured: Bool
    @Published var loaded = false

    private var timer: Timer?

    init() {
        configured = !Prefs.url.isEmpty && !Prefs.token.isEmpty
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        Task { await refresh() }
    }

    private var api: API? {
        guard configured else { return nil }
        return try? API(baseURL: Prefs.url, token: Prefs.token)
    }

    var open: [TaskItem] {
        tasks.filter { !$0.done }.sorted(by: TaskItem.order)
    }

    var summary: String {
        if !loaded { return error == nil ? "Loading…" : "Not connected" }
        let o = open
        if tasks.isEmpty { return "Nothing yet" }
        if o.isEmpty { return "All done" }
        let overdue = o.filter { DateUtil.label($0.due)?.1 == .overdue }.count
        return "\(o.count) to do" + (overdue > 0 ? " · \(overdue) overdue" : "")
    }

    func refresh() async {
        guard let api else {
            if !configured { error = nil }
            return
        }
        loading = true
        defer { loading = false }
        do {
            tasks = try await api.list()
            loaded = true
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Returns true when the task was added.
    func add(text: String, priority: String, due: String) async -> Bool {
        guard let api else { return false }
        do {
            try await api.add(["text": text, "priority": priority, "due": due])
            await refresh()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    /// Shows the change at once, saves it, then reloads the real list.
    func update(_ task: TaskItem, _ changes: [String: Any], local: (inout TaskItem) -> Void) async {
        guard let api else { return }
        if let i = tasks.firstIndex(where: { $0.id == task.id }) { local(&tasks[i]) }
        do {
            try await api.update(task.id, changes)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        await refresh()
    }

    func complete(_ task: TaskItem) async {
        await update(task, ["done": true]) { t in
            t.done = true
            t.subtasks = t.subtasks?.map { var s = $0; s.done = true; return s }
        }
    }

    func setSubtasks(_ task: TaskItem, _ subs: [SubTask]) async {
        await update(task, ["subtasks": subs.map { $0.json }]) { $0.subtasks = subs }
    }

    func editSub(_ task: TaskItem, _ subId: String, _ change: (inout SubTask) -> Void) async {
        guard let current = tasks.first(where: { $0.id == task.id }) else { return }
        let subs = current.subs.map { s -> SubTask in
            var s = s
            if s.id == subId { change(&s) }
            return s
        }
        await setSubtasks(current, subs)
    }

    func addSub(_ task: TaskItem, text: String) async {
        guard let current = tasks.first(where: { $0.id == task.id }) else { return }
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        await setSubtasks(current, current.subs + [SubTask(id: id, text: text, done: false, priority: "")])
    }

    func deleteSub(_ task: TaskItem, _ subId: String) async {
        guard let current = tasks.first(where: { $0.id == task.id }) else { return }
        await setSubtasks(current, current.subs.filter { $0.id != subId })
    }
}
