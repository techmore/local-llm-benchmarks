import SwiftUI

@main
struct InklingStudioApp: App {
    @State private var store = Store()
    @State private var engine = EngineHost()
    @State private var bench = BenchRunner()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(engine)
                .environment(bench)
#if os(macOS)
                .frame(minWidth: 960, minHeight: 640)
#endif
        }
#if os(macOS)
        .defaultSize(width: 1200, height: 800)
#endif
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case chat, bench, projects, performance, settings
    var id: String { rawValue }
    var title: String {
        switch self { case .chat: "Chat"; case .bench: "Benchmarks"; case .projects: "Projects"; case .performance: "Performance"; case .settings: "Settings" }
    }
    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.text.bubble.right"; case .bench: "gauge.with.dots.needle.67percent"
        case .projects: "checklist"; case .performance: "chart.xyaxis.line"; case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    @Environment(EngineHost.self) private var engine
    @Environment(BenchRunner.self) private var bench
    @State private var selection: AppSection = AppSection(rawValue: ProcessInfo.processInfo.environment["STUDIO_TAB"] ?? "") ?? .chat
    private let tick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppSection.allCases) { s in
                Tab(s.title, systemImage: s.symbol, value: s) {
                    NavigationStack { content(for: s) }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .onReceive(tick) { _ in
            engine.sample()
#if os(iOS)
            // Keep the screen awake while the model works: a locked iPhone suspends the app mid-run.
            let working = engine.busy || bench.running != nil
            if UIApplication.shared.isIdleTimerDisabled != working { UIApplication.shared.isIdleTimerDisabled = working }
#endif
        }
    }

    @ViewBuilder func content(for s: AppSection) -> some View {
        switch s {
        case .chat: ChatView()
        case .bench: BenchView()
        case .projects: ProjectsView()
        case .performance: PerformanceView()
        case .settings: SettingsView()
        }
    }
}

/// One-line engine state shown at the top of the chat and benchmark screens.
struct EngineStatusBar: View {
    @Environment(EngineHost.self) private var engine

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(line).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
                Label("Heat: \(engine.thermalName)", systemImage: "thermometer.medium")
                    .font(.caption).foregroundStyle(engine.thermal >= 2 ? .red : engine.thermal == 1 ? .orange : .secondary)
            }
            .padding(.horizontal).padding(.vertical, 6)
            .background(.bar)
        }
    }

    var color: Color {
        switch engine.phase { case .idle: engine.loadedName == nil ? .gray : .green; case .loading: .orange; default: .blue }
    }

    var line: String {
        switch engine.phase {
        case .idle: return engine.loadedName.map { "\($0) · ready · using \(String(format: "%.1f", engine.memoryGB)) GB" }
            ?? "Model loads on the first message (\(engine.status.lowercased()))"
        case .loading: return engine.status
        case .reading:
            guard engine.readTotal > 0 else { return "Reading the prompt…" }
            let rate = engine.readRate
            let left = rate > 0 ? Double(engine.readTotal - engine.readDone) / rate : 0
            return String(format: "Reading the prompt · %d of %d tokens · %.1f tok/s · about %@ left", engine.readDone, engine.readTotal, rate, duration(left))
        case .thinking, .answering:
            let rate = engine.writeRate
            let left = rate > 0 ? Double(max(engine.maxTokens - engine.tokens, 0)) / rate : 0
            let what = engine.phase == .thinking ? "Thinking" : engine.thinkingTokens > 0
                ? "Writing the answer (after \(engine.thinkingTokens) thinking tokens)" : "Writing the answer"
            return String(format: "%@ · %d tokens · %.1f tok/s · at most %@ left", what, engine.tokens, rate, duration(left))
        }
    }
}
