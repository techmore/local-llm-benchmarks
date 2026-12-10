import Foundation
import Observation

enum DeviceInfo {
#if os(iOS)
    static let isPhone = true
#else
    static let isPhone = false
#endif
    static let kind = isPhone ? "phone" : "mac"

    static func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
        return String(cString: buf)
    }

    static let machine: String = {
        var u = utsname(); uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }()

    static let name: String = {
#if os(iOS)
        let phones = ["iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone16,1": "iPhone 15 Pro",
                      "iPhone16,2": "iPhone 15 Pro Max", "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max"]
        return phones[machine] ?? machine
#else
        let chip = sysctlString("machdep.cpu.brand_string").replacingOccurrences(of: "Apple ", with: "")
        let model = sysctlString("hw.model")
        let family = model.hasPrefix("MacBookPro") ? "MacBook Pro" : model.hasPrefix("MacBookAir") ? "MacBook Air"
            : model.hasPrefix("Mac") ? "Mac" : model
        return chip.isEmpty ? family : "\(family) (\(chip))"
#endif
    }()

    static let memoryGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824

    static let modelFile = "Inkling-2-Mini-Bonsai-QAT-v2-Mobile-IQ2_XXS.gguf"
    static var defaultModelPath: String {
#if os(iOS)
        return Store.documents.appendingPathComponent(modelFile).path
#else
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".inkling/mobile/\(modelFile)").path
#endif
    }
}

/// JSON files in the app's documents folder (Application Support/Inkling Studio on the Mac).
@Observable
final class Store {
    static var documents: URL {
#if os(iOS)
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
#else
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Inkling Studio")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
#endif
    }

    var conversations: [Conversation] = [] { didSet { save(conversations, "conversations.json") } }
    var receipts: [Receipt] = [] { didSet { save(receipts, "receipts.json") } }
    var projects: [Project] = [] { didSet { save(projects, "projects.json") } }
    var tasks: [TaskItem] = [] { didSet { save(tasks, "tasks.json") } }
    var engine = EngineSettings() { didSet { save(engine, "engine.json") } }
    var bench = BenchSettings() { didSet { save(bench, "bench.json") } }

    init() {
        conversations = load("conversations.json") ?? []
        receipts = load("receipts.json") ?? Seeds.receipts
        projects = load("projects.json") ?? Seeds.projects
        tasks = load("tasks.json") ?? Seeds.tasks(for: projects)
        engine = load("engine.json") ?? EngineSettings()
        bench = load("bench.json") ?? BenchSettings()
        // STUDIO_MODEL=<profile id> picks the model for this launch (unattended runs and tests).
        if let id = ProcessInfo.processInfo.environment["STUDIO_MODEL"], ModelProfile.all.contains(where: { $0.id == id }) {
            engine.select(ModelProfile.byID(id))
        }
        // STUDIO_ENGINE=smol|llama|server overrides the engine for this launch, if the model can run on it.
        if let k = ProcessInfo.processInfo.environment["STUDIO_ENGINE"].flatMap(EngineKind.init(rawValue:)), engine.profile.engines.contains(k) {
            engine.kind = k
        }
        // STUDIO_CTX=<tokens> sets the context size for this launch.
        if let c = ProcessInfo.processInfo.environment["STUDIO_CTX"].flatMap({ Int($0) }), c >= 256 { engine.contextSize = c }
        // STUDIO_IO=<n> sets smol-metal's storage read threads for this launch.
        if let n = ProcessInfo.processInfo.environment["STUDIO_IO"].flatMap({ Int($0) }), (1...16).contains(n) { engine.ioThreads = n }
        // One-time move of saved Mac settings from the old 2 GiB cache to 6 GiB (all experts resident).
        if !DeviceInfo.isPhone && engine.cacheMiB == 2048 && !UserDefaults.standard.bool(forKey: "cache6144Applied") {
            engine.cacheMiB = 6144
            UserDefaults.standard.set(true, forKey: "cache6144Applied")
        }
    }

    static func url(_ name: String) -> URL { documents.appendingPathComponent(name) }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: Store.url(name)) else { return nil }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        do { return try d.decode(T.self, from: data) } catch {
            // Never let a file this build can't read be overwritten by defaults: keep a copy next to it.
            let keep = Store.url(name + ".unreadable-" + String(Int(Date().timeIntervalSince1970)))
            try? data.write(to: keep, options: .atomic)
            return nil
        }
    }

    private func save<T: Encodable>(_ value: T, _ name: String) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? e.encode(value) { try? data.write(to: Store.url(name), options: .atomic) }
    }

    // MARK: receipts

    /// Best decode speed (or score) recorded so far for the same test, device, engine settings and effort.
    func best(for r: Receipt, excluding id: UUID? = nil) -> Receipt? {
        receipts.filter { $0.id != id && $0.comparisonKey == r.comparisonKey && $0.completed && $0.source == "app" }
            .max { ($0.passed ?? 0, $0.decodeTps) < ($1.passed ?? 0, $1.decodeTps) }
    }

    /// Classify a finished run against the established best, then keep it.
    func record(_ r: Receipt) -> Receipt {
        var r = r
        if !r.completed { r.verdict = .stopped }
        else if let b = best(for: r) {
            r.bestBefore = b.decodeTps
            let speed = b.decodeTps > 0 ? r.decodeTps / b.decodeTps : 1
            let scoreDrop = (r.passed ?? 0) < (b.passed ?? 0) && r.total == b.total
            if scoreDrop || speed < 0.90 { r.verdict = .regression }
            else if speed > 1.03 || ((r.passed ?? 0) > (b.passed ?? 0) && r.total == b.total) { r.verdict = .newBest }
            else if speed >= 0.97 { r.verdict = .matchesBest }
            else { r.verdict = .slightlyBelow }
        } else { r.verdict = .baseline }
        receipts.append(r)
        return r
    }

    /// The receipt that currently holds the best result for its comparison key.
    func isCurrentBest(_ r: Receipt) -> Bool { best(for: r)?.id == r.id }

    func merge(_ incoming: [Receipt]) -> Int {
        let known = Set(receipts.map(\.id))
        let fresh = incoming.filter { !known.contains($0.id) }
        if !fresh.isEmpty { receipts = (receipts + fresh).sorted { $0.date < $1.date } }
        return fresh.count
    }

    func encodedReceipts() -> Data? {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? e.encode(receipts)
    }

    static func decodeReceipts(_ data: Data) -> [Receipt]? {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try? d.decode([Receipt].self, from: data)
    }
}

/// Starting data: measured results already published in techmore/local-llm-benchmarks, and a starter project.
enum Seeds {
    static func day(_ s: String) -> Date { ISO8601DateFormatter().date(from: s) ?? Date() }

    static let receipts: [Receipt] = [
        Receipt(date: day("2026-12-09T11:50:00Z"), test: .speed, device: "iPhone 14 Pro", deviceKind: "phone", engine: "llama.cpp",
                config: "t4 b32, dense weights locked", promptTokens: 48, prefillSeconds: 48 / 2.285, generatedTokens: 48, decodeSeconds: 48 / 2.006,
                verdict: .published, note: "CPU, memory-mapped; mac-inkling-hillclimb-round2.md", source: "published"),
        Receipt(date: day("2026-12-09T13:40:00Z"), test: .speed, device: "iPhone 14 Pro", deviceKind: "phone", engine: "smol-metal",
                config: "cache2048 io4 ub64", generatedTokens: 48, decodeSeconds: 48 / 2.42,
                verdict: .published, note: "Exact; 2 GB unlocked expert cache (locking it drops to 0.2 tok/s)", source: "published"),
        Receipt(date: day("2026-12-09T14:30:00Z"), test: .speed, device: "iPhone 14 Pro", deviceKind: "phone", engine: "smol-metal",
                config: "GPU routing (lossy)", generatedTokens: 48, decodeSeconds: 48 / 9.0,
                verdict: .published, note: "Lossy GPU-routing mode; quality not yet established", source: "published"),
        Receipt(date: day("2026-12-09T09:00:00Z"), test: .speed, device: "MacBook Pro (M1 Pro)", deviceKind: "mac", engine: "smol-metal",
                config: "cache2048 locked", promptTokens: 906, prefillSeconds: 10, generatedTokens: 1837, decodeSeconds: 100,
                verdict: .published, note: "90.6 tok/s prefill, 18.37 tok/s decode, 3.3 GB", source: "published"),
        Receipt(date: day("2026-12-09T09:30:00Z"), test: .gsm8k, device: "MacBook Pro (M1 Pro)", deviceKind: "mac", engine: "smol-metal",
                config: "cache2048 locked", effort: .low, generatedTokens: 1440, decodeSeconds: 100, passed: 29, total: 30,
                verdict: .published, note: "Median decode in the eval 14.4 tok/s", source: "published"),
        Receipt(date: day("2026-12-09T09:45:00Z"), test: .multiIF, device: "MacBook Pro (M1 Pro)", deviceKind: "mac", engine: "smol-metal",
                config: "cache2048 locked", effort: .low, generatedTokens: 1440, decodeSeconds: 100, passed: 4, total: 9,
                verdict: .published, note: "Strict, scored by the Multi-IF harness", source: "published"),
        Receipt(date: day("2026-12-09T08:00:00Z"), test: .gsm8k, device: "MacBook Pro (M1 Pro)", deviceKind: "mac", engine: "llama.cpp",
                config: "Metal, fully resident", effort: .low, generatedTokens: 1620, decodeSeconds: 100, passed: 29, total: 30,
                verdict: .published, note: "Median decode 16.2 tok/s", source: "published"),
        Receipt(date: day("2026-12-09T08:10:00Z"), test: .multiIF, device: "MacBook Pro (M1 Pro)", deviceKind: "mac", engine: "llama.cpp",
                config: "Metal, fully resident", effort: .low, generatedTokens: 1620, decodeSeconds: 100, passed: 7, total: 9,
                verdict: .published, note: "Strict, scored by the Multi-IF harness", source: "published"),
    ]

    static let projects: [Project] = [
        Project(name: "Inkling on iPhone", notes: "Get Inkling 2 Mini fast and correct on the iPhone 14 Pro (A16, 6 GB) with smol-metal.", symbol: "iphone"),
        Project(name: "Inkling Studio app", notes: "Chat, benchmarks, projects and performance tracking for iOS and macOS.", symbol: "hammer"),
    ]

    static func tasks(for projects: [Project]) -> [TaskItem] {
        guard projects.count >= 2 else { return [] }
        let p = projects[0].id, a = projects[1].id
        return [
            TaskItem(projectID: p, title: "Quality-test the GPU-routing mode (9 tok/s) on GSM8K and Multi-IF", status: .doing, priority: .high),
            TaskItem(projectID: p, title: "Try speculative decoding with the dspark drafter", priority: .high),
            TaskItem(projectID: p, title: "Exact event-chained GPU pipeline", priority: .normal),
            TaskItem(projectID: p, title: "Keep the 2 GB expert cache unlocked (mlock drops to 0.2 tok/s)", status: .done, priority: .normal, completedAt: Date()),
            TaskItem(projectID: a, title: "Run the speed test on both devices and sync receipts", status: .todo, priority: .high),
            TaskItem(projectID: a, title: "Review screens with Inkling on the Mac", status: .doing),
        ]
    }
}
