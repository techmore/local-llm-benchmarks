import Foundation

// MARK: - Chat

enum Effort: String, Codable, CaseIterable, Identifiable {
    case none, minimal, low, medium, high
    var id: String { rawValue }
    /// The value the Inkling chat template writes into "Thinking effort level: …".
    var level: String {
        switch self { case .none: "0"; case .minimal: "0.1"; case .low: "0.2"; case .medium: "0.7"; case .high: "0.9" }
    }
    var label: String {
        switch self { case .none: "Off"; case .minimal: "Minimal"; case .low: "Low"; case .medium: "Medium"; case .high: "High" }
    }
    /// Default thinking-token budget before the app closes thinking and asks for the answer.
    var defaultBudget: Int {
        switch self { case .none: 0; case .minimal: 256; case .low: 512; case .medium: 1024; case .high: 2048 }
    }
}

struct ChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant, system }
    var id = UUID()
    var role: Role
    var text: String
    var thinking: String = ""
    var stats: TurnStats?
    var date = Date()
}

struct TurnStats: Codable, Equatable {
    var engine: String
    var promptTokens: Int
    var reusedTokens: Int
    var prefillSeconds: Double
    var generatedTokens: Int
    var thinkingTokens: Int
    var decodeSeconds: Double
    var firstAnswerSeconds: Double?
    var finish: String
    var thinkingCut: Bool = false
    var engineSeconds: Double = 0   // local engines: part of decodeSeconds inside the engine
    var cacheHits = 0
    var cacheMisses = 0
    var decodeTps: Double { decodeSeconds > 0 ? Double(generatedTokens) / decodeSeconds : 0 }
    var prefillTps: Double { prefillSeconds > 0 ? Double(promptTokens) / prefillSeconds : 0 }
}

extension TurnStats {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        engine = try c.decode(String.self, forKey: .engine)
        promptTokens = try c.decode(Int.self, forKey: .promptTokens)
        reusedTokens = try c.decodeIfPresent(Int.self, forKey: .reusedTokens) ?? 0
        prefillSeconds = try c.decode(Double.self, forKey: .prefillSeconds)
        generatedTokens = try c.decode(Int.self, forKey: .generatedTokens)
        thinkingTokens = try c.decodeIfPresent(Int.self, forKey: .thinkingTokens) ?? 0
        decodeSeconds = try c.decode(Double.self, forKey: .decodeSeconds)
        firstAnswerSeconds = try c.decodeIfPresent(Double.self, forKey: .firstAnswerSeconds)
        finish = try c.decodeIfPresent(String.self, forKey: .finish) ?? ""
        thinkingCut = try c.decodeIfPresent(Bool.self, forKey: .thinkingCut) ?? false
        engineSeconds = try c.decodeIfPresent(Double.self, forKey: .engineSeconds) ?? 0
        cacheHits = try c.decodeIfPresent(Int.self, forKey: .cacheHits) ?? 0
        cacheMisses = try c.decodeIfPresent(Int.self, forKey: .cacheMisses) ?? 0
    }
}

struct Conversation: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = "New chat"
    var messages: [ChatMessage] = []
    var effort: Effort = .none
    var created = Date()
    var updated = Date()
}

// MARK: - Benchmarks

enum BenchTest: String, Codable, CaseIterable, Identifiable {
    case speed, response, gsm8k, multiIF, prompts
    var id: String { rawValue }
    var title: String {
        switch self { case .speed: "Speed"; case .response: "Response time"; case .gsm8k: "GSM8K"; case .multiIF: "Multi-IF"; case .prompts: "Prompt set" }
    }
    var blurb: String {
        switch self {
        case .speed: "One fixed prompt (how a refrigerator moves heat), thinking skipped, 48 tokens, greedy. Measures how fast the model reads the prompt and writes the answer."
        case .response: "Functional response time: first words, three 200-300 token chat answers and one hard task (a GSM8K question, thinking low), timed end to end against the device's targets (phone 8 s / 90 s / 5 min, Mac 3 s / 30 s / 2 min). Serious heat on the phone fails it."
        case .gsm8k: "Grade-school maths from the fixed 30-question sample (seed 20261208). Scored on the #### final line."
        case .prompts: "Varied prompts written by Inkling on the Mac (prompts.jsonl in the app's documents). Answers are saved to answers.jsonl so the Mac helper can grade them."
        case .multiIF: "A fixed 9-turn instruction-following test: three conversations whose rules add up turn by turn. Scored by the app's rule checker."
        }
    }
}

struct Receipt: Codable, Identifiable, Equatable {
    enum Verdict: String, Codable { case baseline, newBest, matchesBest, slightlyBelow, regression, stopped, published }
    var id = UUID()
    var date = Date()
    var test: BenchTest
    var device: String          // "iPhone 14 Pro", "MacBook Pro (M1 Pro)"
    var deviceKind: String      // "phone" or "mac"
    var engine: String          // "smol-metal", "llama.cpp", "server"
    var model: String?          // ModelProfile.id, e.g. "inkling-2-mini", "lfm3"
    var config: String          // settings that make results comparable
    var effort: Effort = .none
    var promptTokens = 0
    var prefillSeconds = 0.0
    var generatedTokens = 0
    var decodeSeconds = 0.0
    var passed: Int?
    var total: Int?
    var wallSeconds = 0.0
    var maxThermal = 0
    var startThermal: Int?      // thermal state when the measured part began (after any cool-down)
    var coolWaitS: Double?      // seconds spent waiting for nominal heat first
    var peakMemoryGB = 0.0
    var completed = true
    var verdict: Verdict = .baseline
    var bestBefore: Double?     // decode tok/s best at the time, for the board
    var note = ""
    var source = "app"          // "app" or "published"
    var details: [String] = []  // per-item lines

    var decodeTps: Double { decodeSeconds > 0 ? Double(generatedTokens) / decodeSeconds : 0 }
    var prefillTps: Double { prefillSeconds > 0 ? Double(promptTokens) / prefillSeconds : 0 }
    var comparisonKey: String { "\(model ?? "inkling-2-mini")|\(test.rawValue)|\(device)|\(engine)|\(config)|\(effort.rawValue)" }
    var scoreText: String? { passed.flatMap { p in total.map { "\(p)/\($0)" } } }
}

// MARK: - Projects

struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var notes = ""
    var symbol = "folder"
    var created = Date()
    var archived = false
}

struct TaskItem: Codable, Identifiable, Equatable {
    enum Status: String, Codable, CaseIterable, Identifiable {
        case todo, doing, done
        var id: String { rawValue }
        var label: String { switch self { case .todo: "To do"; case .doing: "In progress"; case .done: "Done" } }
    }
    enum Priority: Int, Codable, CaseIterable, Identifiable {
        case low = 0, normal = 1, high = 2
        var id: Int { rawValue }
        var label: String { switch self { case .low: "Low"; case .normal: "Normal"; case .high: "High" } }
    }
    var id = UUID()
    var projectID: UUID
    var title: String
    var notes = ""
    var status: Status = .todo
    var priority: Priority = .normal
    var due: Date?
    var created = Date()
    var completedAt: Date?
}

// MARK: - Settings

enum EngineKind: String, Codable, CaseIterable, Identifiable {
    case smol, llama, server
    var id: String { rawValue }
    var label: String { switch self { case .smol: "smol-metal"; case .llama: "llama.cpp"; case .server: "Mac server" } }
}

struct EngineSettings: Codable, Equatable {
    var kind: EngineKind = .smol
    var modelPath = DeviceInfo.defaultModelPath
    var contextSize = DeviceInfo.isPhone ? 4096 : 8192
    var cacheMiB = DeviceInfo.isPhone ? 2048 : 6144   // the Mac holds every expert at 6 GiB: 16-20 tok/s vs 6.6-10 at 2 GiB
    var ioThreads = DeviceInfo.isPhone ? 4 : 8
    var ubatch = DeviceInfo.isPhone ? 64 : 256
    var mlock = !DeviceInfo.isPhone          // a locked 2 GB cache collapses the phone to 0.2 tok/s
    var threads = DeviceInfo.isPhone ? 4 : 8
    var batch = DeviceInfo.isPhone ? 32 : 256
    var serverURL = "http://127.0.0.1:8098"
    var temperature = 0.6
    var maxTokens = DeviceInfo.isPhone ? 768 : 4096
    var modelID: String?
    /// smol-metal INK_DEFER: skip an uncached expert whose routing share is below this (0 = exact). nil = device default.
    var deferTau: Double?
    var missDefer: Double { deferTau ?? (DeviceInfo.isPhone ? 0.05 : 0) }
    /// smol-metal INK_CACHE_PRIOR: favour experts already in the cache when routing (0 = off). nil = device default.
    var cachePrior: Double?
    var missPrior: Double { cachePrior ?? (DeviceInfo.isPhone ? 0.05 : 0) }

    var profile: ModelProfile { ModelProfile.byID(modelID ?? "inkling-2-mini") }

    /// Switch model: point at its file and start on its preferred engine (smol-metal runs Inkling only).
    mutating func select(_ p: ModelProfile) {
        modelID = p.id
        modelPath = p.defaultPath
        kind = p.engines.first ?? .llama   // a model's first engine is its best one (smol-metal for Inkling)
    }

    /// The model path to open. iOS moves the app's container between installs, so a stored absolute path
    /// is re-pointed at the same file name in the current documents folder.
    var resolvedModelPath: String {
        if FileManager.default.fileExists(atPath: modelPath) { return modelPath }
        let local = Store.documents.appendingPathComponent((modelPath as NSString).lastPathComponent).path
        return FileManager.default.fileExists(atPath: local) ? local : modelPath
    }

    var configKey: String {
        switch kind {
        case .smol: "\(cacheMiB >= 1024 && cacheMiB % 1024 == 0 ? "\(cacheMiB / 1024) GiB" : "\(cacheMiB) MiB") cache\(mlock ? " locked" : "") · \(ioThreads) readers · batch \(ubatch)\(missDefer > 0 ? String(format: " · defer %.2f", missDefer) : "")\(missPrior > 0 ? String(format: " · prior %.2f", missPrior) : "")"
        case .llama: "\(threads) threads · batch \(batch)"
        case .server: serverURL
        }
    }
}

struct BenchSettings: Codable, Equatable {
    var gsmCount = DeviceInfo.isPhone ? 5 : 30
    var gsmEffort: Effort = DeviceInfo.isPhone ? .none : .low
    var gsmMaxTokens = DeviceInfo.isPhone ? 512 : 4096
    var multiEffort: Effort = .none
    var multiMaxTokens = DeviceInfo.isPhone ? 256 : 1024
    var coolBetween = DeviceInfo.isPhone
}
