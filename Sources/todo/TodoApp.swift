import SwiftUI

@main
struct TodoApp: App {
    @State private var store = TodoStore.load()

    var body: some Scene {
        WindowGroup {
            ContentView(store: $store)
                .frame(minWidth: 1100, minHeight: 680)
                .onChange(of: store) { _, newValue in
                    newValue.save()
                }
        }
        .windowStyle(.titleBar)
    }
}

struct ContentView: View {
    @Binding var store: TodoStore
    @State private var selection: SidebarSelection = .today
    @State private var selectedTaskID: TaskItem.ID?
    @State private var detailTab: ProjectDetailTab = .overview

    private var selectedTaskBinding: Binding<TaskItem>? {
        guard let selectedTaskID else { return nil }

        return Binding(
            get: {
                guard let location = store.location(of: selectedTaskID) else {
                    return TaskItem(title: "", note: "", when: .next, status: .todo)
                }
                return store.projects[location.projectIndex].tasks[location.taskIndex]
            },
            set: { updatedTask in
                guard let location = store.location(of: selectedTaskID) else { return }
                store.projects[location.projectIndex].tasks[location.taskIndex] = updatedTask
            }
        )
    }

    private var selectedProjectBinding: Binding<Project>? {
        guard case .project(let id) = selection,
              let index = store.projects.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        return $store.projects[index]
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(
                store: store,
                selection: $selection,
                onAddProject: addProject,
                onDeleteProject: deleteSelectedProject
            )
        } content: {
            TaskColumnView(
                title: selection.title(in: store),
                tasks: tasks(for: selection),
                selectedTaskID: $selectedTaskID,
                onToggle: toggleTask,
                onAddTask: addTask,
                onDeleteTask: deleteSelectedTask
            )
        } detail: {
            if let selectedTaskBinding, !selectedTaskBinding.wrappedValue.title.isEmpty {
                TaskDetailView(task: selectedTaskBinding)
            } else if let selectedProjectBinding {
                ProjectDetailView(project: selectedProjectBinding, detailTab: $detailTab)
            } else {
                FocusSummaryView(tasks: tasks(for: selection), projects: store.projects)
            }
        }
        .onChange(of: selection) {
            selectedTaskID = nil
        }
    }

    private func tasks(for selection: SidebarSelection) -> [TaskItem] {
        switch selection {
        case .today:
            return store.projects.flatMap(\.tasks).filter { $0.status != .done && $0.when == .today }
        case .next:
            return store.projects.flatMap(\.tasks).filter { $0.status != .done && $0.when == .next }
        case .project(let projectID):
            return store.projects.first(where: { $0.id == projectID })?.tasks ?? []
        }
    }

    private func toggleTask(_ taskID: TaskItem.ID) {
        guard let location = store.location(of: taskID) else { return }
        let task = store.projects[location.projectIndex].tasks[location.taskIndex]
        store.projects[location.projectIndex].tasks[location.taskIndex].status = task.status == .done ? .todo : .done
    }

    private func addTask() {
        let newTask = TaskItem(title: "新任务", note: "", when: selection.defaultWhen, status: .todo)

        switch selection {
        case .project(let projectID):
            guard let projectIndex = store.projects.firstIndex(where: { $0.id == projectID }) else { return }
            store.projects[projectIndex].tasks.insert(newTask, at: 0)
        case .today, .next:
            ensureDefaultProjectExists()
            store.projects[0].tasks.insert(newTask, at: 0)
        }

        selectedTaskID = newTask.id
    }

    private func deleteSelectedTask() {
        guard let selectedTaskID, let location = store.location(of: selectedTaskID) else { return }
        store.projects[location.projectIndex].tasks.remove(at: location.taskIndex)
        self.selectedTaskID = nil
    }

    private func addProject() {
        let project = Project(
            name: "新项目",
            icon: "folder",
            summary: "",
            details: "",
            background: "",
            interfaces: "",
            tools: "",
            issues: "",
            tasks: []
        )
        store.projects.insert(project, at: 0)
        selection = .project(project.id)
    }

    private func deleteSelectedProject() {
        guard case .project(let projectID) = selection,
              let index = store.projects.firstIndex(where: { $0.id == projectID }) else {
            return
        }

        store.projects.remove(at: index)
        selection = .today
        selectedTaskID = nil
    }

    private func ensureDefaultProjectExists() {
        guard store.projects.isEmpty else { return }
        store.projects.append(
            Project(
                name: "收件箱",
                icon: "tray",
                summary: "临时收集还没归入项目的任务。",
                details: "",
                background: "",
                interfaces: "",
                tools: "",
                issues: "",
                tasks: []
            )
        )
    }
}

struct SidebarView: View {
    let store: TodoStore
    @Binding var selection: SidebarSelection
    let onAddProject: () -> Void
    let onDeleteProject: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                Section("焦点") {
                    Label("今天该做", systemImage: "sun.max")
                        .tag(SidebarSelection.today)
                    Label("接下来", systemImage: "arrow.forward.circle")
                        .tag(SidebarSelection.next)
                }

                Section("项目") {
                    ForEach(store.projects) { project in
                        Label(project.name, systemImage: project.icon)
                            .tag(SidebarSelection.project(project.id))
                    }
                }
            }
            .navigationTitle("Todo")
            .listStyle(.sidebar)

            HStack {
                Button(action: onAddProject) {
                    Label("新增项目", systemImage: "plus")
                }

                Spacer()

                Button(action: onDeleteProject) {
                    Image(systemName: "trash")
                }
                .disabled(!selection.isProject)
                .help("删除当前项目")
            }
            .padding(10)
        }
    }
}

struct TaskColumnView: View {
    let title: String
    let tasks: [TaskItem]
    @Binding var selectedTaskID: TaskItem.ID?
    let onToggle: (TaskItem.ID) -> Void
    let onAddTask: () -> Void
    let onDeleteTask: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Button(action: onAddTask) {
                    Label("添加任务", systemImage: "plus")
                }
                Button(action: onDeleteTask) {
                    Image(systemName: "trash")
                }
                .disabled(selectedTaskID == nil)
                .help("删除选中任务")
            }
            .padding()

            List(tasks, selection: $selectedTaskID) { task in
                TaskRow(task: task, onToggle: { onToggle(task.id) })
                    .tag(task.id)
            }
        }
    }
}

struct TaskRow: View {
    let task: TaskItem
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.status == .done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 5) {
                Text(task.title)
                    .font(.headline)
                    .strikethrough(task.status == .done)
                if !task.note.isEmpty {
                    Text(task.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(task.when.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 6)
    }
}

struct TaskDetailView: View {
    @Binding var task: TaskItem

    var body: some View {
        Form {
            Section("任务") {
                TextField("任务标题", text: $task.title)
                TextField("备注", text: $task.note, axis: .vertical)
                    .lineLimit(4...8)
            }

            Section("安排") {
                Picker("时间位置", selection: $task.when) {
                    ForEach(TaskTiming.allCases, id: \.self) { timing in
                        Text(timing.label).tag(timing)
                    }
                }

                Picker("状态", selection: $task.status) {
                    Text("待办").tag(TaskStatus.todo)
                    Text("完成").tag(TaskStatus.done)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("任务详情")
    }
}

struct ProjectDetailView: View {
    @Binding var project: Project
    @Binding var detailTab: ProjectDetailTab

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("项目名称", text: $project.name)
                    .font(.title2)
                    .textFieldStyle(.plain)

                TextField("一句话说明这个项目为什么存在", text: $project.summary, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
            }
            .padding()

            Picker("详情", selection: $detailTab) {
                ForEach(ProjectDetailTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            detailEditor
                .padding()
        }
    }

    @ViewBuilder
    private var detailEditor: some View {
        switch detailTab {
        case .overview:
            ProjectTextEditor(title: "项目详情", text: $project.details)
        case .background:
            ProjectTextEditor(title: "项目背景", text: $project.background)
        case .interfaces:
            ProjectTextEditor(title: "接口", text: $project.interfaces)
        case .tools:
            ProjectTextEditor(title: "工具", text: $project.tools)
        case .issues:
            ProjectTextEditor(title: "问题", text: $project.issues)
        }
    }
}

struct ProjectTextEditor: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct FocusSummaryView: View {
    let tasks: [TaskItem]
    let projects: [Project]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("个人工作台")
                .font(.title2)
                .fontWeight(.semibold)

            SummaryMetric(label: "当前列表任务", value: "\(tasks.count)", icon: "checklist")
            SummaryMetric(label: "进行中项目", value: "\(projects.filter { !$0.tasks.allSatisfy { $0.status == .done } }.count)", icon: "folder")

            Text("选择左侧项目后，可以编辑项目详情、背景、接口、工具和问题。")
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding()
    }
}

struct SummaryMetric: View {
    let label: String
    let value: String
    let icon: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .frame(width: 28)
            Text(label)
            Spacer()
            Text(value)
                .font(.title3)
                .fontWeight(.semibold)
        }
        .padding(12)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct TodoStore: Codable, Hashable {
    var projects: [Project]

    func location(of taskID: TaskItem.ID) -> (projectIndex: Int, taskIndex: Int)? {
        for projectIndex in projects.indices {
            if let taskIndex = projects[projectIndex].tasks.firstIndex(where: { $0.id == taskID }) {
                return (projectIndex, taskIndex)
            }
        }
        return nil
    }

    static func load() -> TodoStore {
        let url = storageURL
        guard let data = try? Data(contentsOf: url) else {
            return .sample
        }

        do {
            return try JSONDecoder().decode(TodoStore.self, from: data)
        } catch {
            return .sample
        }
    }

    func save() {
        let url = Self.storageURL

        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder.prettyPrinted.encode(self)
            try data.write(to: url, options: [.atomic])
        } catch {
            assertionFailure("Failed to save todo data: \(error.localizedDescription)")
        }
    }

    private static var storageURL: URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SoloTodo", directoryHint: .isDirectory)
        return directory.appending(path: "todo-store.json")
    }
}

struct Project: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var icon: String
    var summary: String
    var details: String
    var background: String
    var interfaces: String
    var tools: String
    var issues: String
    var tasks: [TaskItem]

    init(
        id: UUID = UUID(),
        name: String,
        icon: String = "folder",
        summary: String,
        details: String,
        background: String,
        interfaces: String,
        tools: String,
        issues: String,
        tasks: [TaskItem]
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.summary = summary
        self.details = details
        self.background = background
        self.interfaces = interfaces
        self.tools = tools
        self.issues = issues
        self.tasks = tasks
    }
}

struct TaskItem: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var note: String
    var when: TaskTiming
    var status: TaskStatus

    init(id: UUID = UUID(), title: String, note: String, when: TaskTiming, status: TaskStatus) {
        self.id = id
        self.title = title
        self.note = note
        self.when = when
        self.status = status
    }
}

enum TaskTiming: String, CaseIterable, Codable, Hashable {
    case today
    case next
    case later

    var label: String {
        switch self {
        case .today: "今天"
        case .next: "下一步"
        case .later: "以后"
        }
    }
}

enum TaskStatus: String, Codable, Hashable {
    case todo
    case done
}

enum SidebarSelection: Hashable {
    case today
    case next
    case project(Project.ID)

    var defaultWhen: TaskTiming {
        switch self {
        case .today: .today
        case .next, .project: .next
        }
    }

    func title(in store: TodoStore) -> String {
        switch self {
        case .today:
            return "今天该做"
        case .next:
            return "接下来"
        case .project(let projectID):
            return store.projects.first(where: { $0.id == projectID })?.name ?? "项目"
        }
    }

    var isProject: Bool {
        if case .project = self {
            return true
        }
        return false
    }
}

extension JSONEncoder {
    static var prettyPrinted: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

enum ProjectDetailTab: String, CaseIterable, Identifiable {
    case overview
    case background
    case interfaces
    case tools
    case issues

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "详情"
        case .background: "背景"
        case .interfaces: "接口"
        case .tools: "工具"
        case .issues: "问题"
        }
    }

    var icon: String {
        switch self {
        case .overview: "doc.text"
        case .background: "book.closed"
        case .interfaces: "point.3.connected.trianglepath.dotted"
        case .tools: "wrench.and.screwdriver"
        case .issues: "exclamationmark.triangle"
        }
    }
}

extension TodoStore {
    static let sample = TodoStore(
        projects: [
            Project(
                name: "Mac Todo App",
                icon: "macwindow",
                summary: "一个面向单人的项目化待办工具，帮你判断现在该做什么。",
                details: "核心问题：任务不能只是一串清单，还要知道它属于哪个项目，以及这个项目还缺什么。",
                background: "适合一个人管理开发、学习、生活项目。不考虑团队协作、成员分工、权限或评论。",
                interfaces: "后续可接本地 JSON、SQLite/SwiftData、日历提醒、快捷指令。",
                tools: "SwiftUI, SwiftData 或 JSON 本地存储, macOS 菜单栏/通知。",
                issues: "需要避免复杂团队化功能；优先把“今天”和“下一步”的判断做清楚。",
                tasks: [
                    TaskItem(title: "确定信息结构", note: "项目、任务、背景、接口、工具、问题。", when: .today, status: .todo),
                    TaskItem(title: "做可编辑项目详情页", note: "先跑通单人项目知识库。", when: .next, status: .todo),
                    TaskItem(title: "加入本地持久化", note: "保存项目和任务。", when: .later, status: .todo)
                ]
            ),
            Project(
                name: "个人工作流整理",
                icon: "tray.full",
                summary: "把零散想法变成可执行的项目和下一步。",
                details: "每天只看两件事：今天必须做什么，接下来推动哪个项目。",
                background: "为了减少上下文切换，把项目资料和任务放在同一个地方。",
                interfaces: "暂不需要外部接口。",
                tools: "Markdown 风格文本、标签、筛选。",
                issues: "需要控制输入成本，不能变成另一个复杂管理系统。",
                tasks: [
                    TaskItem(title: "列出正在推进的项目", note: "", when: .today, status: .todo),
                    TaskItem(title: "给每个项目写一句目标", note: "", when: .next, status: .todo)
                ]
            )
        ]
    )
}
