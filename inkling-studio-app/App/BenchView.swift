import SwiftUI

struct BenchView: View {
    @Environment(Store.self) private var store
    @Environment(EngineHost.self) private var engine
    @Environment(BenchRunner.self) private var runner
    @State private var allDevices = false
    @State private var expanded: UUID?

    var body: some View {
        VStack(spacing: 0) {
            EngineStatusBar()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if DeviceInfo.isPhone { compactCards } else { runCards }
                    if runner.running != nil { liveCard }
                    board
                }
                .padding()
                .frame(maxWidth: 980)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Benchmarks")
        .onAppear { autoRun() }
    }

    /// STUDIO_AUTORUN=speed|gsm8k|multiIF starts one suite at launch (used for unattended runs over devicectl).
    private func autoRun() {
        guard let name = ProcessInfo.processInfo.environment["STUDIO_AUTORUN"], let t = BenchTest(rawValue: name),
              runner.running == nil else { return }
        Task { _ = await runner.run(t, store: store, engine: engine) }
    }

    @State private var showInfo: BenchTest?

    /// On the iPhone each test is one compact row, so the history board stays on screen.
    private var compactCards: some View {
        VStack(spacing: 8) {
            ForEach(BenchTest.allCases) { t in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(t.title).font(.headline)
                            Button { showInfo = showInfo == t ? nil : t } label: { Image(systemName: "info.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("About \(t.title)")
                            if let b = bestHere(t) { Text(bestText(b)).font(.caption.monospacedDigit()).foregroundStyle(.green) }
                        }
                        Text(settingsLine(t)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        if showInfo == t { Text(t.blurb).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 4)
                    Button {
                        Task { _ = await runner.run(t, store: store, engine: engine) }
                    } label: { Image(systemName: runner.running == t ? "hourglass" : "play.fill") }
                    .buttonStyle(.borderedProminent)
                    .disabled(runner.running != nil || engine.busy)
                    .accessibilityLabel("Run \(t.title)")
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
            }
        }
    }

    private var runCards: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
            ForEach(BenchTest.allCases) { t in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(t.title).font(.headline)
                        Spacer()
                        if let b = bestHere(t) { Text(bestText(b)).font(.caption.monospacedDigit()).foregroundStyle(.green) }
                    }
                    Text(t.blurb).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text(settingsLine(t)).font(.caption2).foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    Button {
                        Task { _ = await runner.run(t, store: store, engine: engine) }
                    } label: {
                        Label(runner.running == t ? "Running…" : "Run", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(runner.running != nil || engine.busy)
                }
                .padding(12)
                .frame(minHeight: 170, alignment: .top)
                .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
            }
        }
    }

    private func settingsLine(_ t: BenchTest) -> String {
        let b = store.bench
        let who = "\(store.engine.profile.name) on \(store.engine.kind.label)"
        switch t {
        case .speed: return "\(who) · \(store.engine.configKey)"
        case .response: return "\(who) · 3 chat answers up to 300 tokens + 1 hard task · PASS/FAIL vs targets"
        case .gsm8k: return "\(who) · \(b.gsmCount) questions · thinking: \(b.gsmEffort.label.lowercased()) · up to \(b.gsmMaxTokens) tokens each"
        case .prompts: return "\(who) · thinking off · up to \(store.engine.maxTokens) tokens each"
        case .multiIF: return "\(who) · 9 turns · thinking: \(b.multiEffort.label.lowercased()) · up to \(b.multiMaxTokens) tokens each"
        }
    }

    private func bestHere(_ t: BenchTest) -> Receipt? {
        store.receipts.filter { $0.test == t && $0.device == DeviceInfo.name && $0.completed && $0.source == "app" }
            .max { ($0.passed ?? 0, $0.decodeTps) < ($1.passed ?? 0, $1.decodeTps) }
    }

    private func bestText(_ r: Receipt) -> String {
        if let s = r.scoreText { return "best \(s)" }
        return String(format: "best %.2f tok/s", r.decodeTps)
    }

    private var liveCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("\(runner.running?.title ?? "") · \(runner.itemLabel)").font(.headline)
                    Spacer()
                    Button("Stop", role: .destructive) { runner.stop(engine) }
                }
                ProgressView(value: Double(max(runner.itemIndex - 1, 0)), total: Double(max(runner.itemCount, 1)))
                HStack {
                    Text("Item \(runner.itemIndex) of \(runner.itemCount)")
                    Text("· elapsed \(duration(Date().timeIntervalSince(runner.started)))")
                    if let eta = runner.eta { Text("· about \(duration(eta)) left") }
                    if runner.cooling { Text("· cooling down").foregroundStyle(.orange) }
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if !runner.lastAnswer.isEmpty {
                    Text(runner.lastAnswer.suffix(400)).font(.callout).lineLimit(5).foregroundStyle(.secondary)
                }
                ForEach(runner.lines.suffix(6), id: \.self) { Text($0).font(.caption.monospaced()) }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(.tint.opacity(0.5)))
        }
    }

    private var tally: (done: Int, stopped: Int, best: Int, regress: Int) {
        let mine = shown.filter { $0.source == "app" }
        return (mine.filter(\.completed).count, mine.filter { !$0.completed }.count,
                mine.filter { $0.verdict == .newBest }.count, mine.filter { $0.verdict == .regression }.count)
    }

    private var shown: [Receipt] {
        store.receipts.filter { allDevices || $0.device == DeviceInfo.name }.sorted { $0.date > $1.date }
    }

    private var board: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("History").font(.title3.bold())
                Spacer()
                Toggle("All devices", isOn: $allDevices).toggleStyle(.switch).controlSize(.small)
            }
            let t = tally
            Text("\(t.done) done · \(t.stopped) stopped · \(t.best) new best · \(t.regress) regression")
                .font(.caption.bold())
            Legend()
            Text("Tap a run for per-item detail. Right-click (or long-press) a run to delete it.")
                .font(.caption2).foregroundStyle(.secondary)
            if shown.isEmpty {
                Text("No runs on this device yet. Start with Speed: it takes under a minute on the Mac and a few minutes on the phone.")
                    .font(.callout).foregroundStyle(.secondary).padding(.vertical, 20)
            }
            ForEach(shown) { r in
                ReceiptRow(receipt: r, isBest: store.isCurrentBest(r), expanded: expanded == r.id)
                    .onTapGesture { withAnimation { expanded = expanded == r.id ? nil : r.id } }
                    .contextMenu {
                        if r.source == "app" {
                            Button("Delete run", role: .destructive) { store.receipts.removeAll { $0.id == r.id } }
                        }
                    }
            }
        }
    }
}

func duration(_ s: Double) -> String {
    if s < 90 { return String(format: "%.0f s", s) }
    if s < 5400 { return String(format: "%.0f min", s / 60) }
    return String(format: "%.1f h", s / 3600)
}

struct Legend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(.green, "best / matches")
            item(.yellow, "new best")
            item(.red, "regression")
            item(.orange, "stopped")
            item(.purple, "published")
        }
        .font(.caption2).foregroundStyle(.secondary)
    }
    func item(_ c: Color, _ s: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 10, height: 10); Text(s) }
    }
}

extension Receipt.Verdict {
    var label: String {
        switch self {
        case .baseline: "baseline"; case .newBest: "NEW BEST"; case .matchesBest: "matches best"
        case .slightlyBelow: "slightly below best"; case .regression: "regression"; case .stopped: "stopped"; case .published: "published"
        }
    }
    var color: Color {
        switch self {
        case .baseline, .matchesBest: .green; case .newBest: .yellow; case .slightlyBelow: .secondary
        case .regression: .red; case .stopped: .orange; case .published: .purple
        }
    }
}

struct ReceiptRow: View {
    let receipt: Receipt
    let isBest: Bool
    let expanded: Bool

    var body: some View {
        let r = receipt
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(r.test.title).font(.headline)
                Text(r.verdict.label).font(.caption.bold()).foregroundStyle(r.verdict == .newBest ? .primary : r.verdict.color)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(r.verdict.color.opacity(r.verdict == .newBest ? 0.45 : 0.15)))
                if r.test == .response {
                    let pass = r.note.hasPrefix("PASS")
                    Text(pass ? "PASS" : "FAIL").font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                        .background((pass ? Color.green : Color.red).opacity(0.2), in: Capsule()).foregroundStyle(pass ? Color.green : Color.red)
                }
                if isBest && r.verdict != .newBest {
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(.green).help("Current best for these settings")
                }
                Spacer()
                Text(r.date, format: .dateTime.month(.abbreviated).day().hour().minute()).font(.caption).foregroundStyle(.secondary)
            }
            Text("\(ModelProfile.byID(r.model ?? "inkling-2-mini").name) on \(r.engine) · \(r.device) · \(r.config)\(r.effort == .none ? "" : " · thinking \(r.effort.label.lowercased())")")
                .font(.caption).foregroundStyle(.secondary)
            Text(metrics).font(.caption.monospacedDigit())
            if !r.note.isEmpty { Text(r.note).font(.caption2).foregroundStyle(.secondary) }
            if expanded {
                ForEach(r.details, id: \.self) { Text($0).font(.caption2.monospaced()).textSelection(.enabled) }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(background))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(r.verdict.color.opacity(0.6), lineWidth: r.verdict == .regression || r.verdict == .newBest ? 1.5 : 0))
        .contentShape(Rectangle())
    }

    var background: Color {
        switch receipt.verdict {
        case .newBest: .yellow.opacity(0.22)
        case .regression: .red.opacity(0.08)
        case .stopped: .orange.opacity(0.08)
        default: isBest ? .green.opacity(0.08) : Color.secondary.opacity(0.06)
        }
    }

    var metrics: String {
        let r = receipt
        var parts: [String] = []
        if let s = r.scoreText { parts.append("score \(s)") }
        if r.source == "published" {
            if r.prefillTps > 0 { parts.append(String(format: "read %.1f tok/s", r.prefillTps)) }
            parts.append(String(format: "write %.2f tok/s", r.decodeTps))
        } else {
            if let b = r.bestBefore, b > 0 {
                parts.append(String(format: "write %.2f tok/s vs best %.2f (%+.0f%%)", r.decodeTps, b, (r.decodeTps / b - 1) * 100))
            } else {
                parts.append(String(format: "write %.2f tok/s", r.decodeTps))
            }
            parts.append(String(format: "%d tokens in %.1f s · read %d tokens at %.1f tok/s", r.generatedTokens, r.decodeSeconds, r.promptTokens, r.prefillTps))
            parts.append("took \(duration(r.wallSeconds))")
            if r.peakMemoryGB > 0 { parts.append(String(format: "%.1f GB", r.peakMemoryGB)) }
            if r.maxThermal > 0 { parts.append(["cool", "fair", "serious", "critical"][min(r.maxThermal, 3)]) }
        }
        return parts.joined(separator: " · ")
    }
}
