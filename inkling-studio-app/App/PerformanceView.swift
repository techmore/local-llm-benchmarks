import SwiftUI
import Charts

/// Compares receipts from the iPhone and the Mac: best results side by side, a speed timeline, and the gap between them.
struct PerformanceView: View {
    @Environment(Store.self) private var store
    @State private var syncMessage: String?
    @State private var syncing = false
    @State private var includePublished = true

    private var receipts: [Receipt] {
        store.receipts.filter { $0.completed && (includePublished || $0.source == "app") }
    }
    private var devices: [String] {
        Array(Set(receipts.map(\.device))).sorted { (kind($0) == "phone" ? 0 : 1, $0) < (kind($1) == "phone" ? 0 : 1, $1) }
    }
    private func kind(_ device: String) -> String { receipts.first { $0.device == device }?.deviceKind ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                bestGrid
                speedChart
                gapCard
                engineTable
            }
            .padding()
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Performance")
        .toolbar {
#if os(macOS)
            Button { Task { await sync() } } label: { Label(syncing ? "Syncing…" : "Sync with iPhone", systemImage: "arrow.triangle.2.circlepath") }
                .disabled(syncing)
#endif
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("iPhone and Mac, side by side").font(.title2.bold())
            Text("Every run on either device leaves a receipt. Published results from the benchmark repo are included so a new run has something to beat.")
                .font(.callout).foregroundStyle(.secondary)
            Toggle("Include published results", isOn: $includePublished).toggleStyle(.switch).controlSize(.small)
#if os(iOS)
            Text("Receipts from the Mac arrive when the Mac app syncs with this phone.").font(.caption).foregroundStyle(.secondary)
#endif
            if let m = syncMessage { Text(m).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func best(_ device: String, _ test: BenchTest) -> Receipt? {
        receipts.filter { $0.device == device && $0.test == test && !$0.config.contains("lossy") }
            .max { (rate($0), $0.decodeTps) < (rate($1), $1.decodeTps) }
    }
    private func rate(_ r: Receipt) -> Double {
        guard let p = r.passed, let t = r.total, t > 0 else { return 0 }
        return Double(p) / Double(t)
    }

    private var bestGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                Text("")
                ForEach(devices, id: \.self) { d in
                    Label(DeviceInfo.isPhone ? (kind(d) == "phone" ? "iPhone" : "Mac") : d,
                          systemImage: kind(d) == "phone" ? "iphone" : "laptopcomputer").font(.headline).help(d)
                }
            }
            Divider()
            ForEach(BenchTest.allCases) { t in
                GridRow(alignment: .top) {
                    Text(t.title).font(.subheadline.bold())
                    ForEach(devices, id: \.self) { d in
                        if let r = best(d, t) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.scoreText.map { "\($0) passed" } ?? String(format: "%.2f tok/s", r.decodeTps))
                                    .font(.title3.monospacedDigit().bold())
                                Text("\(r.engine) · \(r.config)").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                Text(r.source == "published" ? "published" : "your run · " + r.date.formatted(.dateTime.month().day()))
                                    .font(.caption2).foregroundStyle(r.source == "published" ? .purple : .secondary)
                                if t == .speed, let lossy = receipts.filter({ $0.device == d && $0.test == .speed && $0.config.contains("lossy") })
                                    .max(by: { $0.decodeTps < $1.decodeTps }) {
                                    Text(String(format: "Lossy GPU routing: %.1f tok/s, quality not yet checked, so it is left out of comparisons", lossy.decodeTps))
                                        .font(.caption2).foregroundStyle(.orange)
                                }
                            }
                        } else {
                            Text("no run yet").font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
    }

    private var speedChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Writing speed over time").font(.headline)
            let pts = receipts.filter { $0.decodeTps > 0 }
            if pts.isEmpty {
                Text("No speed results yet.").foregroundStyle(.secondary)
            } else {
                Chart(pts) { r in
                    PointMark(x: .value("Date", r.date), y: .value("tok/s", r.decodeTps))
                        .foregroundStyle(by: .value("Device", r.device))
                        .symbol(by: .value("Engine", r.engine))
                        .symbolSize(r.source == "published" ? 40 : 70)
                }
                .chartYScale(type: .log)
                .chartYAxisLabel("tok/s, log scale (higher is faster)")
                .frame(height: 240)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
    }

    private var gapCard: some View {
        let phone = devices.first { kind($0) == "phone" }, mac = devices.first { kind($0) == "mac" }
        let pb = phone.flatMap { d in receipts.filter { $0.device == d && $0.test == .speed && !$0.config.contains("lossy") }.max { $0.decodeTps < $1.decodeTps } }
        let mb = mac.flatMap { d in receipts.filter { $0.device == d && $0.test == .speed }.max { $0.decodeTps < $1.decodeTps } }
        return VStack(alignment: .leading, spacing: 6) {
            Text("The gap").font(.headline)
            if let p = pb, let m = mb, p.decodeTps > 0 {
                Text(String(format: "The Mac writes %.1f× faster than the phone (%.2f vs %.2f tok/s). Exact and deferred modes count; the GPU-routing result is left out until its quality is checked.", m.decodeTps / p.decodeTps, m.decodeTps, p.decodeTps))
                Text(String(format: "At %.2f tok/s a 200-token answer takes about %@ on the phone, and about %@ on the Mac.",
                            p.decodeTps, duration(200 / p.decodeTps), duration(200 / m.decodeTps)))
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Run Speed on both devices to compare them.").foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
    }

    private var engineTable: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("All speed results by engine").font(.headline)
            let rows = Dictionary(grouping: receipts.filter { $0.test == .speed }, by: { "\($0.device) · \($0.engine) · \($0.config)" })
                .map { (key: $0.key, runs: $0.value) }.sorted { $0.key < $1.key }
            ForEach(rows, id: \.key) { row in
                let speeds = row.runs.map(\.decodeTps)
                HStack {
                    Text(row.key).font(.caption)
                    Spacer()
                    Text(String(format: "best %.2f · median %.2f · %d run%@", speeds.max() ?? 0, median(speeds), speeds.count, speeds.count == 1 ? "" : "s"))
                        .font(.caption.monospacedDigit())
                }
                Divider()
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(.background.secondary))
    }

    private func median(_ v: [Double]) -> Double {
        let s = v.sorted(); guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

#if os(macOS)
    private func sync() async {
        syncing = true; defer { syncing = false }
        do {
            let r = try await PhoneSync.sync(store: store)
            syncMessage = r
        } catch { syncMessage = "Sync failed: \(error.localizedDescription)" }
    }
#endif
}

#if os(macOS)
/// Exchanges receipts with the iPhone app over CoreDevice (`xcrun devicectl`): pull, merge, push back.
enum PhoneSync {
    static var udid: String { UserDefaults.standard.string(forKey: "phoneUDID") ?? "00008120-000955893AE2201E" }
    static let bundleID = "com.techmore.inklingstudio"

    static func run(_ args: [String]) async throws -> (Int32, String) {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            p.arguments = ["devicectl"] + args
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
            p.terminationHandler = { proc in
                let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                cont.resume(returning: (proc.terminationStatus, out))
            }
            do { try p.run() } catch { cont.resume(throwing: error) }
        }
    }

    static func sync(store: Store) async throws -> String {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("phone-receipts-\(UUID().uuidString).json")
        let (code, out) = try await run(["device", "copy", "from", "--device", udid, "--domain-type", "appDataContainer",
                                         "--domain-identifier", bundleID, "--source", "Documents/receipts.json",
                                         "--destination", tmp.path, "--timeout", "60"])
        var pulled = 0
        if code == 0, let data = try? Data(contentsOf: tmp), let rs = Store.decodeReceipts(data) {
            pulled = await MainActor.run { store.merge(rs) }
        } else if !out.contains("No such file") && code != 0 {
            throw NSError(domain: "Sync", code: Int(code), userInfo: [NSLocalizedDescriptionKey: String(out.suffix(300))])
        }
        guard let data = await MainActor.run(body: { store.encodedReceipts() }) else { return "Nothing to send" }
        try data.write(to: tmp)
        let (c2, o2) = try await run(["device", "copy", "to", "--device", udid, "--domain-type", "appDataContainer",
                                      "--domain-identifier", bundleID, "--source", tmp.path,
                                      "--destination", "Documents/receipts.json", "--timeout", "60"])
        if c2 != 0 { throw NSError(domain: "Sync", code: Int(c2), userInfo: [NSLocalizedDescriptionKey: String(o2.suffix(300))]) }
        return "Synced: \(pulled) new receipt\(pulled == 1 ? "" : "s") from the iPhone; \(store.receipts.count) sent back. Reopen the phone app to see them."
    }
}
#endif
