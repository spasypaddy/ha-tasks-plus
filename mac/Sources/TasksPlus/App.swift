import AppKit
import Combine
import ServiceManagement
import SwiftUI

@main
struct TasksPlusApp: App {
    @StateObject private var store = TaskStore()

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(store)
        } label: {
            // The tick-list icon, with the number of open tasks beside it
            let count = store.open.count
            HStack(spacing: 3) {
                Image(systemName: "checklist")
                if store.loaded && count > 0 { Text("\(count)") }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: TaskStore
    @State private var showSettings = false
    @State private var expanded: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if showSettings || !store.configured {
                SettingsView(done: { showSettings = false })
            } else {
                AddTaskBar()
                Divider()
                if let error = store.error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                list
            }
        }
        .frame(width: 400, height: 580)
        // Refresh each time the menu bar window opens
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            Task { await store.refresh() }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Tasks").font(.headline)
                Text(store.summary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if store.loading { ProgressView().controlSize(.small) }
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh")
            .disabled(!store.configured)
            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var list: some View {
        let open = store.open
        if open.isEmpty {
            Spacer()
            Text(store.loaded ? "All done!" : (store.error == nil ? "Loading…" : ""))
                .foregroundStyle(.secondary)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(open) { task in
                        TaskRow(task: task, expanded: expanded == task.id) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                expanded = expanded == task.id ? nil : task.id
                            }
                        }
                        Divider().padding(.leading, 16)
                    }
                }
            }
        }
    }
}

// MARK: - Adding a task

struct AddTaskBar: View {
    @EnvironmentObject var store: TaskStore
    @State private var text = ""
    @State private var priority = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Add a task", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Button("Add", action: add)
                    .disabled(text.trimmed.isEmpty || busy)
            }
            HStack(spacing: 8) {
                PriorityPicker(selection: $priority)
                Spacer()
                Toggle("Due", isOn: $hasDue).toggleStyle(.checkbox)
                if hasDue {
                    DatePicker("", selection: $due, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }
            }
        }
        .padding(12)
    }

    private func add() {
        let name = text.trimmed
        guard !name.isEmpty, !busy else { return }
        busy = true
        Task {
            let ok = await store.add(text: name, priority: priority, due: hasDue ? DateUtil.string(due) : "")
            busy = false
            if ok {
                text = ""
                priority = ""
                hasDue = false
            }
        }
    }
}

/// High / Medium / Low chips. Click the chosen one again to clear it.
struct PriorityPicker: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Priority.all, id: \.self) { p in
                Button {
                    selection = selection == p ? "" : p
                } label: {
                    HStack(spacing: 4) {
                        Circle().fill(Priority.color(p)).frame(width: 8, height: 8)
                        Text(Priority.label(p)).font(.caption)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(selection == p ? Priority.color(p).opacity(0.25) : Color.secondary.opacity(0.12))
                    )
                    .overlay(
                        Capsule().stroke(selection == p ? Priority.color(p) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct CheckButton: View {
    let done: Bool
    var size: CGFloat = 17
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: size))
                .foregroundStyle(done ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
        .help(done ? "Mark as not done" : "Mark as done")
    }
}

// MARK: - A task in the list

struct TaskRow: View {
    @EnvironmentObject var store: TaskStore
    let task: TaskItem
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Priority.color(task.priority))
                    .frame(width: 4)
                    .frame(maxHeight: .infinity)
                CheckButton(done: false) {
                    Task { await store.complete(task) }
                }
                .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.text)
                        .fontWeight(.medium)
                        .fixedSize(horizontal: false, vertical: true)
                    MetaLine(task: task)
                    if let notes = task.notes, !notes.isEmpty, !expanded {
                        Text(notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggle)
                Button(action: toggle) {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(expanded ? "Close" : "Edit")
                .padding(.top, 3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
            .padding(.trailing, 12)

            if expanded {
                TaskEditor(task: task)
            } else {
                // Open subtasks, like the Android widget
                ForEach(task.subs.filter { !$0.done }.sorted { Priority.rank($0.priority) < Priority.rank($1.priority) }) { sub in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Priority.color(sub.priority))
                            .frame(width: 3, height: 16)
                        CheckButton(done: false, size: 14) {
                            Task { await store.editSub(task, sub.id) { $0.done = true } }
                        }
                        Text(sub.text).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                    }
                    .padding(.leading, 30)
                    .padding(.trailing, 12)
                    .padding(.bottom, 6)
                }
            }
        }
    }
}

struct MetaLine: View {
    let task: TaskItem

    var body: some View {
        let due = DateUtil.label(task.due)
        let subs = task.subs
        if due != nil || !subs.isEmpty {
            HStack(spacing: 8) {
                if let due {
                    Text(due.0)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(due.1 == .overdue ? Color.red : (due.1 == .soon ? Color.accentColor : Color.secondary))
                }
                if !subs.isEmpty {
                    Text("\(subs.filter { $0.done }.count) of \(subs.count) steps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Editing a task

struct TaskEditor: View {
    @EnvironmentObject var store: TaskStore
    let task: TaskItem
    @State private var title = ""
    @State private var notes = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var newSub = ""
    @State private var ready = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Task name", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(saveTitle)
                Button("Rename", action: saveTitle)
                    .disabled(title.trimmed.isEmpty || title.trimmed == task.text)
            }

            HStack(spacing: 8) {
                Text("Priority").font(.caption).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                PriorityPicker(selection: Binding(
                    get: { task.priority ?? "" },
                    set: { p in Task { await store.update(task, ["priority": p]) { $0.priority = p } } }
                ))
            }

            HStack(spacing: 8) {
                Text("Due").font(.caption).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                Toggle("", isOn: $hasDue).toggleStyle(.checkbox).labelsHidden()
                if hasDue {
                    DatePicker("", selection: $due, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }
                Spacer()
            }
            .onChange(of: hasDue) { _ in saveDue() }
            .onChange(of: due) { _ in saveDue() }

            Text("Subtasks").font(.caption).foregroundStyle(.secondary)
            ForEach(task.subs) { sub in
                SubtaskEditRow(task: task, sub: sub)
            }
            HStack {
                TextField("Add a step", text: $newSub)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addSub)
                Button("Add", action: addSub)
                    .disabled(newSub.trimmed.isEmpty)
            }

            Text("Notes").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $notes)
                .font(.callout)
                .frame(height: 70)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
            HStack {
                Spacer()
                Button("Save notes") {
                    let text = notes.trimmed
                    Task { await store.update(task, ["notes": text]) { $0.notes = text } }
                }
                .disabled(notes.trimmed == (task.notes ?? ""))
            }
        }
        .padding(.leading, 30)
        .padding(.trailing, 12)
        .padding(.bottom, 12)
        .onAppear {
            title = task.text
            notes = task.notes ?? ""
            hasDue = !(task.due ?? "").isEmpty
            due = DateUtil.date(task.due) ?? Date()
            // Don't save anything until the fields hold the task's own values
            DispatchQueue.main.async { ready = true }
        }
    }

    private func saveTitle() {
        let name = title.trimmed
        guard !name.isEmpty, name != task.text else { return }
        Task { await store.update(task, ["text": name]) { $0.text = name } }
    }

    private func saveDue() {
        guard ready else { return }
        let value = hasDue ? DateUtil.string(due) : ""
        guard value != (task.due ?? "") else { return }
        Task { await store.update(task, ["due": value]) { $0.due = value } }
    }

    private func addSub() {
        let text = newSub.trimmed
        guard !text.isEmpty else { return }
        newSub = ""
        Task { await store.addSub(task, text: text) }
    }
}

struct SubtaskEditRow: View {
    @EnvironmentObject var store: TaskStore
    let task: TaskItem
    let sub: SubTask
    @State private var text = ""

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Priority.color(sub.priority))
                .frame(width: 3, height: 18)
            CheckButton(done: sub.done, size: 14) {
                let done = !sub.done
                Task { await store.editSub(task, sub.id) { $0.done = done } }
            }
            TextField("Step", text: $text)
                .textFieldStyle(.plain)
                .strikethrough(sub.done)
                .foregroundStyle(sub.done ? Color.secondary : Color.primary)
                .onSubmit {
                    let value = text.trimmed
                    guard !value.isEmpty, value != sub.text else { text = sub.text; return }
                    Task { await store.editSub(task, sub.id) { $0.text = value } }
                }
            Menu {
                ForEach(Priority.all + [""], id: \.self) { p in
                    Button(Priority.label(p)) {
                        Task { await store.editSub(task, sub.id) { $0.priority = p } }
                    }
                }
            } label: {
                Image(systemName: "flag.fill")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle((sub.priority ?? "").isEmpty ? Color.secondary : Priority.color(sub.priority))
            .help("Priority")
            Button {
                Task { await store.deleteSub(task, sub.id) }
            } label: {
                Image(systemName: "xmark").font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Delete step")
        }
        .onAppear { text = sub.text }
        .onChange(of: sub.text) { newValue in text = newValue }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var store: TaskStore
    let done: () -> Void
    @State private var url = Prefs.url
    @State private var token = Prefs.token
    @State private var status: String?
    @State private var busy = false
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Connect to Home Assistant").font(.headline)
                TextField("Home Assistant address", text: $url)
                    .textFieldStyle(.roundedBorder)
                Text("The address you use in your browser, e.g. https://xxxx.ui.nabu.casa")
                    .font(.caption).foregroundStyle(.secondary)
                SecureField("Long-lived access token", text: $token)
                    .textFieldStyle(.roundedBorder)
                Text("In Home Assistant: your profile > Security > Long-lived access tokens > Create token. You can reuse the one from the Android widget.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(busy ? "Checking…" : "Save and connect", action: connect)
                        .keyboardShortcut(.defaultAction)
                        .disabled(busy || url.trimmed.isEmpty || token.trimmed.isEmpty)
                    if store.configured {
                        Button("Back", action: done)
                    }
                }
                if let status {
                    Text(status).font(.callout).fixedSize(horizontal: false, vertical: true)
                }

                Divider().padding(.vertical, 6)

                Toggle("Open Tasks Plus when you log in", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            status = "Couldn't change that: \(error.localizedDescription)"
                        }
                    }
                Button("Quit Tasks Plus") { NSApplication.shared.terminate(nil) }
            }
            .padding(14)
        }
    }

    private func connect() {
        busy = true
        status = nil
        let t = token.trimmed
        Task {
            do {
                let api = try API(baseURL: url, token: t)
                let tasks = try await api.list()
                Prefs.url = api.base.absoluteString
                Prefs.token = t
                url = Prefs.url
                store.tasks = tasks
                store.loaded = true
                store.error = nil
                store.configured = true
                let n = tasks.filter { !$0.done }.count
                status = "Connected. \(n) \(n == 1 ? "task" : "tasks") to do."
                busy = false
                done()
            } catch {
                status = error.localizedDescription
                busy = false
            }
        }
    }
}
