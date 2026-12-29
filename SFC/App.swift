import SwiftUI
import UniformTypeIdentifiers

@main
struct SFCApp: App {
    @StateObject private var ledger = Ledger()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if let error = ledger.loadingError {
                    VStack(spacing: 16) {
                        Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle)
                        Text("本地账本暂时无法读取").font(.headline)
                        Text(error).font(.subheadline).foregroundStyle(.secondary)
                        Button("重新读取") { ledger.load(); ledger.refresh() }
                    }.padding()
                } else {
                    MainTabs()
                }
            }
            .environmentObject(ledger)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(.ocean)
            .onChange(of: phase) { value in
                if value == .active { ledger.refresh() }
            }
        }
    }
}

extension Color {
    static let ocean = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.30, green: 0.77, blue: 1, alpha: 1)
        : UIColor(red: 0.015, green: 0.39, blue: 0.78, alpha: 1) })
    static let page = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}

extension Kind {
    var symbol: String {
        switch self {
        case .ride: return "car.fill"
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .milkTea: return "cup.and.saucer.fill"
        case .coffee: return "mug.fill"
        case .charge: return "bolt.fill"
        case .fuel: return "fuelpump.fill"
        case .toll: return "road.lanes"
        case .parking: return "parkingsign.circle.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }
    var tint: Color {
        switch self {
        case .ride: return .ocean
        case .breakfast: return .orange
        case .lunch: return .pink
        case .dinner: return .indigo
        case .milkTea: return .mint
        case .coffee: return .brown
        case .charge: return .green
        case .fuel: return .red
        case .parking: return .purple
        case .toll: return .teal
        case .other: return .gray
        }
    }
}

extension Date {
    func label(_ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = pattern
        return f.string(from: self)
    }

    func shift(_ unit: Calendar.Component, _ step: Int) -> Date {
        Calendar.current.date(byAdding: unit, value: step, to: self) ?? self
    }
}

struct Draft: Identifiable {
    let id = UUID()
    var kind: Kind
    var date: Date
    var original: Entry? = nil
}

struct MainTabs: View {
    @EnvironmentObject var ledger: Ledger
    @State private var tab = 0
    @State private var day = Date()
    @State private var month = Date()
    @State private var draft: Draft?
    @State private var showCloud = false
    @State private var showCalendar = false
    @State private var today = Date()
    @Environment(\.scenePhase) private var phase

    func updateDay() {
        if Calendar.current.isDate(day, inSameDayAs: today) { day = Date() }
        today = Date()
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                Dashboard(day: $day, draft: $draft, calendar: { showCalendar = true },
                          cloud: { showCloud = true }, more: { month = day; tab = 1 })
            }.tabItem { Label("账本", systemImage: "book.closed.fill") }.tag(0)
            NavigationStack {
                History(month: $month, draft: $draft)
            }.tabItem { Label("明细", systemImage: "list.bullet.rectangle.fill") }.tag(1)
            NavigationStack {
                Statistics()
            }.tabItem { Label("统计", systemImage: "chart.bar.fill") }.tag(2)
        }
        .onChange(of: phase) { if $0 == .active { updateDay() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in updateDay() }
        #if DEBUG && targetEnvironment(simulator)
        .task {
            // A sheet needs a presenter already attached to the window.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            switch CommandLine.arguments.last {
            case "order": draft = Draft(kind: .ride, date: Date())
            case "expense": draft = Draft(kind: .charge, date: Date())
            case "cloud": showCloud = true
            case "history": tab = 1
            case "stats": tab = 2
            default: break
            }
        }
        #endif
        .sheet(item: $draft) { item in
            Editor(item: item) { savedDate in
                if tab == 0 { day = savedDate } else { month = savedDate }
            }
        }
        .sheet(isPresented: $showCloud) { SyncSettings() }
        .sheet(isPresented: $showCalendar) {
            NavigationStack {
                DatePicker("选择日期", selection: $day, in: Date(timeIntervalSince1970: 0)...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical).padding()
                    .navigationTitle("选择日期").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("今天") { day = Date(); showCalendar = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showCalendar = false }
                        }
                    }
            }.presentationDetents([.height(470), .large])
        }
    }
}

struct SyncSettings: View {
    @EnvironmentObject var ledger: Ledger
    @Environment(\.dismiss) private var dismiss
    @State private var picker = false
    @State private var error: String?
    @State private var disconnect = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("本机已保存 \(ledger.entries.count) 笔", systemImage: "iphone")
                    if let folder = ledger.folderName {
                        LabeledContent("同步文件夹", value: folder)
                        if let last = ledger.lastSync {
                            LabeledContent("上次合并", value: last.label("M月d日 HH:mm:ss"))
                        }
                        if let message = ledger.syncError {
                            Text(message).font(.footnote).foregroundStyle(.red)
                        }
                        Button { ledger.refresh() } label: {
                            HStack {
                                Label("立即同步", systemImage: "arrow.triangle.2.circlepath")
                                if ledger.syncing { Spacer(); ProgressView() }
                            }
                        }
                    }
                } header: { Text("顺风账本") } footer: {
                    Text("每笔账先存本机。连接后，保存、打开应用或回到前台时会合并文件夹中的账目。跨设备传输由 iCloud 云盘完成。")
                }
                Section {
                    Button { picker = true } label: {
                        Label(ledger.folderName == nil ? "选择同步文件夹" : "重新选择文件夹", systemImage: "folder.badge.plus")
                    }
                    if ledger.folderName != nil {
                        Button("停止同步", role: .destructive) { disconnect = true }
                    }
                } header: { Text("iCloud 云盘") } footer: {
                    Text("在「浏览」中进入 iCloud 云盘，新建并选择一个私人文件夹。其他设备选择同一目录。选「我的 iPhone」仅会写到本机。\n\n连接会合并双方全部账目，包括删除记录。文件为可读的 JSON，请勿使用共享目录。停止同步会保留两端文件。")
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .disabled(ledger.syncing)
            .navigationTitle("数据与同步").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("保留本机和文件夹中的账目？", isPresented: $disconnect) {
                Button("保留并停止同步", role: .destructive) { ledger.disconnect() }
            }
            .fileImporter(isPresented: $picker, allowedContentTypes: [.folder]) { result in
                do {
                    error = nil
                    try ledger.connect(result.get())
                } catch { self.error = error.localizedDescription }
            }
        }
    }
}
