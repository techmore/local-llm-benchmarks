import SwiftUI

struct ProjectsView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                ForEach(store.projects.filter { !$0.archived }) { p in
                    NavigationLink(value: p.id) { ProjectRow(project: p) }
                        .contextMenu {
                            Button("Archive project") {
                                if let j = store.projects.firstIndex(of: p) { store.projects[j].archived = true }
                            }
                        }
                }
                .onDelete { idx in
                    let active = store.projects.filter { !$0.archived }
                    for i in idx { if let j = store.projects.firstIndex(of: active[i]) { store.projects[j].archived = true } }
                }
            } footer: {
                Text("Swipe left (or right-click) a project to archive it. Everything stays on this device.")
            }
            Section("Due soon") {
                let soon = store.tasks.filter { $0.status != .done && $0.due != nil }.sorted { $0.due! < $1.due! }.prefix(5)
                if soon.isEmpty { Text("Nothing has a due date.").foregroundStyle(.secondary) }
                ForEach(Array(soon)) { t in TaskRow(task: t) }
            }
        }
        .navigationTitle("Projects")
        .navigationDestination(for: UUID.self) { id in ProjectDetail(projectID: id) }
        .toolbar {
            Button { adding = true } label: { Label("New project", systemImage: "plus") }
        }
        .alert("New project", isPresented: $adding) {
            TextField("Name", text: $newName)
            Button("Create") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { store.projects.append(Project(name: n)) }
                newName = ""
            }
            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) { newName = "" }
        } message: { Text("Give the project a short name. You can add notes and tasks next.") }
    }
}

struct ProjectRow: View {
    @Environment(Store.self) private var store
    let project: Project
    var body: some View {
        let tasks = store.tasks.filter { $0.projectID == project.id }
        let done = tasks.filter { $0.status == .done }.count
        HStack(spacing: 12) {
            Image(systemName: project.symbol).font(.title3).foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(project.name).font(.headline)
                if !project.notes.isEmpty { Text(project.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                ProgressView(value: Double(done), total: Double(max(tasks.count, 1))).tint(.green)
                Text(tasks.isEmpty ? "No tasks yet" : "\(done) of \(tasks.count) tasks done (\(done * 100 / tasks.count)%)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct TaskRow: View {
    @Environment(Store.self) private var store
    let task: TaskItem
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { cycle() } label: {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" : task.status == .doing ? "circle.lefthalf.filled" : "circle")
                    .foregroundStyle(task.status == .done ? .green : task.status == .doing ? .orange : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .help("To do → In progress → Done")
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).strikethrough(task.status == .done).foregroundStyle(task.status == .done ? .secondary : .primary)
                HStack(spacing: 6) {
                    if task.priority == .high { Text("High").font(.caption2.bold()).foregroundStyle(.red) }
                    if let d = task.due { Text(d, format: .dateTime.month().day()).font(.caption2).foregroundStyle(d < Date() && task.status != .done ? .red : .secondary) }
                    if !task.notes.isEmpty { Text(task.notes).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
        }
    }
    func cycle() {
        guard let i = store.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        let next: TaskItem.Status = task.status == .todo ? .doing : task.status == .doing ? .done : .todo
        store.tasks[i].status = next
        store.tasks[i].completedAt = next == .done ? Date() : nil
    }
}

struct ProjectDetail: View {
    @Environment(Store.self) private var store
    @Environment(EngineHost.self) private var engine
    let projectID: UUID
    @State private var newTask = ""
    @State private var suggestions: [String] = []
    @State private var asking = false
    @State private var askError: String?
    @State private var editing: TaskItem?

    var project: Project? { store.projects.first { $0.id == projectID } }

    var body: some View {
        List {
            if let p = project {
                Section {
                    TextField("Notes", text: Binding(get: { p.notes }, set: { v in
                        if let i = store.projects.firstIndex(where: { $0.id == projectID }) { store.projects[i].notes = v }
                    }), axis: .vertical)
                    .lineLimit(1...5)
                }
            }
            Section {
                HStack {
                    TextField("Add a task", text: $newTask).onSubmit(add)
                    Button("Add", action: add).disabled(newTask.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            ForEach(TaskItem.Status.allCases) { s in
                let items = store.tasks.filter { $0.projectID == projectID && $0.status == s }
                    .sorted { ($0.priority.rawValue, $1.created) > ($1.priority.rawValue, $0.created) }
                Section(s.label) {
                        if items.isEmpty {
                            Text(s == .todo ? "Nothing to do. Add a task above." : s == .doing ? "Nothing in progress." : "Nothing finished yet.")
                                .font(.callout).foregroundStyle(.tertiary)
                        }
                        ForEach(items) { t in
                            TaskRow(task: t)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { editing = t }
                                .contextMenu {
                                    Button("Edit…") { editing = t }
                                    Button("Delete", role: .destructive) { store.tasks.removeAll { $0.id == t.id } }
                                }
                        }
                        .onDelete { idx in for i in idx { let t = items[i]; store.tasks.removeAll { $0.id == t.id } } }
                }
            }
            Section {
                Button { Task { await ask() } } label: {
                    Label(asking ? "Inkling is thinking…" : "Suggest next steps with Inkling", systemImage: "sparkles")
                }
                .disabled(asking || engine.busy)
                if let e = askError { Text(e).font(.caption).foregroundStyle(.red) }
                ForEach(suggestions, id: \.self) { s in
                    HStack {
                        Text(s)
                        Spacer()
                        Button { addTitle(s); suggestions.removeAll { $0 == s } } label: { Label("Add as task", systemImage: "plus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
            } footer: {
                Text("Inkling reads this project's notes and tasks on this device, with thinking off. Nothing is added until you choose \"Add as task\".")
            }
        }
        .navigationTitle(project?.name ?? "Project")
        .sheet(item: $editing) { t in TaskEditor(task: t) }
    }

    func add() { addTitle(newTask); newTask = "" }
    func addTitle(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { store.tasks.append(TaskItem(projectID: projectID, title: t)) }
    }

    func ask() async {
        guard let p = project else { return }
        asking = true; askError = nil; defer { asking = false }
        let open = store.tasks.filter { $0.projectID == projectID && $0.status != .done }.map { "- \($0.title)" }.joined(separator: "\n")
        let done = store.tasks.filter { $0.projectID == projectID && $0.status == .done }.map { "- \($0.title)" }.joined(separator: "\n")
        let prompt = """
        Project: \(p.name)
        Goal: \(p.notes.isEmpty ? "(none written)" : p.notes)
        Open tasks:
        \(open.isEmpty ? "(none)" : open)
        Done:
        \(done.isEmpty ? "(none)" : done)

        Suggest up to 4 concrete next tasks that are not already listed. One per line, each starting with "- ", at most 12 words, no other text.
        """
        do {
            let res = try await engine.generate(GenRequest(messages: [(.user, prompt)], effort: .none, maxTokens: 160, temperature: 0.3),
                                                settings: store.engine, owner: "projects-\(UUID())") { _, _ in }
            suggestions = res.answer.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }.map { String($0.dropFirst(2)) }.prefix(4).map { $0 }
            if suggestions.isEmpty { askError = "No list came back. Answer was: \(res.answer.prefix(200))" }
        } catch { askError = error.localizedDescription }
    }
}

struct TaskEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var task: TaskItem
    @State private var hasDue = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $task.title)
                TextField("Notes", text: $task.notes, axis: .vertical).lineLimit(2...6)
                Picker("Status", selection: $task.status) { ForEach(TaskItem.Status.allCases) { Text($0.label).tag($0) } }
                Picker("Priority", selection: $task.priority) { ForEach(TaskItem.Priority.allCases) { Text($0.label).tag($0) } }
                Toggle("Due date", isOn: $hasDue)
                if hasDue {
                    DatePicker("Due", selection: Binding(get: { task.due ?? Date() }, set: { task.due = $0 }), displayedComponents: .date)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if !hasDue { task.due = nil } else if task.due == nil { task.due = Date() }
                        if let i = store.tasks.firstIndex(where: { $0.id == task.id }) { store.tasks[i] = task }
                        dismiss()
                    }
                }
            }
            .onAppear { hasDue = task.due != nil }
        }
#if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
#endif
    }
}
