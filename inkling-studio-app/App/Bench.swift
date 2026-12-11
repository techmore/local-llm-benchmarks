import Foundation
import NaturalLanguage
import Observation

struct GSMQuestion: Codable { let index: Int; let question: String; let answer: Int }
struct MultiTurn: Codable { let id: String; let prompt: String; let resetBefore: Bool; let maxTokens: Int }

enum Fixtures {
    static let speedPrompt = "Explain how a refrigerator moves heat out of its interior, step by step, for a curious teenager."
    static let multiSystem = "You are running entirely on this iPhone through the TensorFold engine. You work offline and need no internet connection. The app reads your answers aloud when the user asks by voice."
    static func load<T: Decodable>(_ name: String) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    static let gsm: [GSMQuestion] = load("gsm8k30") ?? []
    static let multi: [MultiTurn] = load("multi") ?? []
    static func gsmPrompt(_ q: GSMQuestion) -> String {
        q.question + "\nWork it out briefly. On the final line write #### followed by just the numeric answer."
    }
    /// Same rule as inkling_bench.final_answer: the last line must be "#### <integer>".
    static func finalAnswer(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let line = t.split(separator: "\n", omittingEmptySubsequences: false).last else { return nil }
        let re = try! NSRegularExpression(pattern: #"^\s*####\s*\**\s*([-+]?\d[\d,]*)(?:\.0+)?\**\s*$"#)
        let s = String(line)
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) else { return nil }
        return Int(s[r].replacingOccurrences(of: ",", with: ""))
    }
}

/// Rule checks for the pinned 9-turn Multi-IF slice. Instructions add up within a conversation,
/// so turn n must satisfy every instruction from turns 1…n (the "strict" reading).
enum MultiIFChecker {
    typealias Check = (name: String, test: (String) -> Bool)

    static func language(_ s: String) -> NLLanguage? { NLLanguageRecognizer.dominantLanguage(for: s) }

    static func checks(forTurn id: String) -> [Check] {
        let parts = id.split(separator: "/"); guard parts.count == 2, let turn = Int(parts[1]) else { return [] }
        let convo = String(parts[0])
        var all: [[Check]] = []
        switch convo {
        case "1582:0:en":
            all = [
                [("two critiques split by ******", { s in
                    s.components(separatedBy: "******").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.count == 2
                      && !s.contains("*******") }),
                 ("in Vietnamese", { language($0) == .vietnamese }),
                 ("no commas", { !$0.contains(",") })],
                [("keywords hước, gia, chung", { s in ["hước", "gia", "chung"].allSatisfy { s.lowercased().contains($0) } })],
                [("ends with the phrase", { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("thế giới sẽ như thế nào nhỉ?") })],
            ]
        case "2268:7:en":
            all = [
                [("ends with the closing question", { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("Is there anything else I can help with?") })],
                [("<<title>>", { $0.range(of: #"<<[^\n<>]+>>"#, options: .regularExpression) != nil })],
                [],
            ]
        case "3204:2:en":
            all = [
                [("no commas", { !$0.contains(",") }),
                 ("in English", { language($0) == .english }),
                 ("all capitals", { $0 == $0.uppercased() })],
                [("2+ sections split by Audience", { $0.components(separatedBy: "Audience").count >= 2 })],
                [("keywords freedom, morality, amendment", { s in ["freedom", "morality", "amendment"].allSatisfy { s.lowercased().contains($0) } })],
            ]
        default: return []
        }
        return all.prefix(turn).flatMap { $0 }
    }

    static func score(id: String, reply: String) -> (pass: Bool, failed: [String]) {
        let failed = checks(forTurn: id).filter { !$0.test(reply) }.map(\.name)
        return (failed.isEmpty && !reply.isEmpty, failed)
    }
}

/// Runs a benchmark suite through the engine and turns it into a receipt.
@MainActor @Observable
final class BenchRunner {
    var hotSeconds = 0.0   // seconds at thermal state serious or worse during the current Speed run
    var running: BenchTest?
    var itemIndex = 0
    var itemCount = 0
    var itemLabel = ""
    var started = Date()
    var itemStarted = Date()
    var finishedItemSeconds: [Double] = []
    var lastAnswer = ""
    var lines: [String] = []
    var stopRequested = false
    var cooling = false

    /// Expected seconds left: average finished item × remaining, less time spent on the current one.
    var eta: Double? {
        guard running != nil, !finishedItemSeconds.isEmpty else { return nil }
        let avg = finishedItemSeconds.reduce(0, +) / Double(finishedItemSeconds.count)
        let remaining = Double(itemCount - itemIndex) * avg - Date().timeIntervalSince(itemStarted)
        return max(remaining, 0)
    }

#if os(macOS)
    /// Another inference engine using real CPU right now (it also competes for the GPU and SSD).
    static func otherEngineBusy() -> String? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/ps"); p.arguments = ["-Ao", "pcpu=,comm="]
        let pipe = Pipe(); p.standardOutput = pipe
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        for line in out.split(separator: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let cpu = Double(parts[0]), cpu > 30 else { continue }
            let name = (String(parts[1]) as NSString).lastPathComponent
            if ["smol-server", "llama-server", "ollama", "mlx-serve"].contains(where: { name.hasPrefix($0) }) { return name }
        }
        return nil
    }
#endif

    func stop(_ engine: EngineHost) { stopRequested = true; engine.cancel() }

    private func coolDown() async {
        guard ProcessInfo.processInfo.thermalState.rawValue >= 1 else { return }
        cooling = true
        let t0 = Date()
        while ProcessInfo.processInfo.thermalState.rawValue >= 1, Date().timeIntervalSince(t0) < 900, !stopRequested {
            try? await Task.sleep(for: .seconds(2))
        }
        cooling = false
    }

    /// Response-time heat gate: wait for nominal, re-checking every 30 s, for up to 10 minutes. Returns the seconds waited.
    private func coolGate() async -> Double {
        let t0 = Date()
        guard ProcessInfo.processInfo.thermalState.rawValue >= 1 else { return 0 }
        cooling = true; itemLabel = "Cooling down"
        while ProcessInfo.processInfo.thermalState.rawValue >= 1, Date().timeIntervalSince(t0) < 600, !stopRequested {
            try? await Task.sleep(for: .seconds(30))
        }
        cooling = false
        return Date().timeIntervalSince(t0)
    }

    func run(_ test: BenchTest, store: Store, engine: EngineHost) async -> Receipt? {
#if os(iOS)
        if test == .multiIF && ProcessInfo.processInfo.environment["STUDIO_OFFICIAL_BONSAI"] == "1" {
            return await runBonsaiComparison(store: store, engine: engine)
        }
#endif
        guard running == nil else { return nil }
        running = test; stopRequested = false; lines = []; finishedItemSeconds = []; lastAnswer = ""
        started = Date(); itemIndex = 0
        defer { running = nil; cooling = false }
        let es = store.engine, bs = store.bench
        var r = Receipt(test: test, device: DeviceInfo.name, deviceKind: DeviceInfo.kind, engine: es.kind.label, config: es.configKey)
        r.model = es.profile.id
        var maxThermal = ProcessInfo.processInfo.thermalState.rawValue
        var peak = 0.0
        var completed = true
        let owner = "bench-\(UUID().uuidString)"

        func turn(_ q: GenRequest) async -> GenResult? {
            itemStarted = Date()
            lastAnswer = ""
            do {
                let res = try await engine.generate(q, settings: es, owner: owner) { piece, thinking in
                    if !thinking { self.lastAnswer += piece }
                }
                maxThermal = max(maxThermal, ProcessInfo.processInfo.thermalState.rawValue)
                peak = max(peak, engine.memoryGB)
                r.promptTokens += res.stats.promptTokens; r.prefillSeconds += res.stats.prefillSeconds
                r.generatedTokens += res.stats.generatedTokens; r.decodeSeconds += res.stats.decodeSeconds
                finishedItemSeconds.append(Date().timeIntervalSince(itemStarted))
                if res.stats.finish == "cancelled" { completed = false; return nil }
                return res
            } catch {
                lines.append("Error: \(error.localizedDescription)")
                completed = false
                return nil
            }
        }

        switch test {
        case .speed:
            // STUDIO_SPEED_TOKENS=<n> writes a longer answer (default 48).
            let n = Int(ProcessInfo.processInfo.environment["STUDIO_SPEED_TOKENS"] ?? "") ?? 48
            if n != 48 { r.config += " · \(n) tokens" }
            itemCount = 1; itemIndex = 1; itemLabel = "Refrigerator prompt, \(n) tokens"
            if bs.coolBetween { itemLabel = "Waiting for the device to cool"; await coolDown(); itemLabel = "Refrigerator prompt, \(n) tokens" }
            hotSeconds = 0
            let watch = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    if ProcessInfo.processInfo.thermalState.rawValue >= 2 { self.hotSeconds += 1 }
                }
            }
            defer { watch.cancel() }
            let res = await turn(GenRequest(messages: [(.user, Fixtures.speedPrompt)], effort: .none, maxTokens: n, temperature: 0))
            watch.cancel()
            r.note += String(format: "%.0f s at serious heat or worse. ", hotSeconds)
            if let res {
                lines.append(String(format: "read %d tok in %.1f s (%.2f tok/s) · wrote %d tok in %.1f s (%.2f tok/s) · %@",
                                    res.stats.promptTokens, res.stats.prefillSeconds, res.stats.prefillTps,
                                    res.stats.generatedTokens, res.stats.decodeSeconds, res.stats.decodeTps, res.stats.finish))
                r.details = [res.answer]
                let s = res.stats
                let lookups = s.cacheHits + s.cacheMisses
                r.note += String(format: "Engine %.1f s of %.1f s writing (other %.1f s). Cache hits %.0f%%. ",
                                  s.engineSeconds, s.decodeSeconds, s.decodeSeconds - s.engineSeconds,
                                  lookups > 0 ? 100.0 * Double(s.cacheHits) / Double(lookups) : 0)
            }
        case .gsm8k:
            r.effort = bs.gsmEffort
            r.config += " · \(bs.gsmCount) questions · cap \(bs.gsmMaxTokens)"
            let qs = Array(Fixtures.gsm.prefix(bs.gsmCount))
            itemCount = qs.count
            var passed = 0
            for (i, q) in qs.enumerated() {
                if stopRequested { completed = false; break }
                if bs.coolBetween { await coolDown() }
                itemIndex = i + 1; itemLabel = "Question \(q.index)"
                guard let res = await turn(GenRequest(messages: [(.user, Fixtures.gsmPrompt(q))], effort: bs.gsmEffort,
                                                      maxTokens: bs.gsmMaxTokens, temperature: 0)) else { break }
                let got = Fixtures.finalAnswer(res.answer)
                let ok = got == q.answer
                if ok { passed += 1 }
                let line = String(format: "%@ q%d: expected %d, got %@ · %d tok, %.1f s, %.2f tok/s%@", ok ? "✓" : "✗", q.index, q.answer,
                                  got.map(String.init) ?? "none", res.stats.generatedTokens, res.stats.decodeSeconds + res.stats.prefillSeconds,
                                  res.stats.decodeTps, res.stats.thinkingCut ? " · thinking cut" : "")
                lines.append(line); r.details.append(line)
            }
            r.passed = passed; r.total = completed ? qs.count : itemIndex
        case .multiIF:
            r.effort = bs.multiEffort
            r.config += " · cap \(bs.multiMaxTokens) · fixture multi.json 9 turns sha dad86991"
            let turns = Fixtures.multi
            itemCount = turns.count
            var passed = 0
            var history: [(role: ChatMessage.Role, text: String)] = []
            for (i, t) in turns.enumerated() {
                if stopRequested { completed = false; break }
                if bs.coolBetween { await coolDown() }
                itemIndex = i + 1; itemLabel = "Turn \(t.id)"
                if i == 0 || t.resetBefore { history = [] }
                history.append((.user, t.prompt))
                guard let res = await turn(GenRequest(system: Fixtures.multiSystem, messages: history, effort: bs.multiEffort,
                                                      maxTokens: bs.multiMaxTokens, temperature: 0, continueSession: !history.isEmpty)) else { break }
                history.append((.assistant, res.answer))
                let s = MultiIFChecker.score(id: t.id, reply: res.answer)
                if s.pass { passed += 1 }
                let line = "\(s.pass ? "✓" : "✗") \(t.id) · \(res.stats.generatedTokens) tok, \(String(format: "%.2f", res.stats.decodeTps)) tok/s, \(res.stats.finish)"
                    + (s.failed.isEmpty ? "" : " · failed: " + s.failed.joined(separator: ", "))
                lines.append(line); r.details.append(line)
                r.details.append("   reply: " + String(res.answer.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(400)))
            }
            r.passed = passed; r.total = completed ? turns.count : itemIndex
        case .response:
            // Functional response time against the device's targets: first words, a 200-300 token answer, one hard task.
            let target = DeviceInfo.isPhone ? (first: 8.0, chat: 90.0, hard: 300.0) : (first: 3.0, chat: 30.0, hard: 120.0)
            itemCount = 4
            var firsts: [Double] = [], chats: [Double] = []
            for i in 0..<3 {
                if stopRequested { completed = false; break }
                if i == 0 {
                    if DeviceInfo.isPhone { r.coolWaitS = await coolGate() }
                    r.startThermal = ProcessInfo.processInfo.thermalState.rawValue
                    maxThermal = r.startThermal ?? 0   // judge heat from the measured start, not before the cool-down
                    r.note += String(format: "Started at heat %d after %.0f s of cool-down. ", r.startThermal ?? 0, r.coolWaitS ?? 0)
                }
                itemIndex = i + 1; itemLabel = "Chat answer \(i + 1) of 3"
                guard let res = await turn(GenRequest(messages: [(.user, Fixtures.speedPrompt)], effort: .none, maxTokens: 300, temperature: 0)) else { break }
                let e2e = res.stats.prefillSeconds + res.stats.decodeSeconds
                firsts.append(res.stats.firstAnswerSeconds ?? e2e); chats.append(e2e)
                let line = String(format: "chat %d: first words %.1f s · %d tok in %.1f s end to end · %.2f tok/s", i + 1, firsts[i], res.stats.generatedTokens, e2e, res.stats.decodeTps)
                lines.append(line); r.details.append(line)
            }
            var hard: Double? = nil
            if completed, !stopRequested, let q = Fixtures.gsm.first {
                itemIndex = 4; itemLabel = "Hard task (GSM8K q\(q.index), thinking low, up to 2048 tokens)"
                if let res = await turn(GenRequest(messages: [(.user, Fixtures.gsmPrompt(q))], effort: .low, maxTokens: 2048, temperature: 0)) {
                    let e2e = res.stats.prefillSeconds + res.stats.decodeSeconds
                    let answered = Fixtures.finalAnswer(res.answer) != nil
                    if answered { hard = e2e }
                    let line = String(format: "hard: %.1f s end to end · %d tok · %@", e2e, res.stats.generatedTokens, answered ? "answered" : "no final answer (cap hit)")
                    lines.append(line); r.details.append(line)
                }
            }
            let sortedFirsts = firsts.sorted(), sortedChats = chats.sorted()
            let checks: [(String, Bool)] = [
                ("first words", (sortedFirsts.last ?? .infinity) <= target.first),
                ("chat answer", chats.count == 3 && (sortedChats.last ?? .infinity) <= target.chat),
                ("hard task", (hard ?? .infinity) <= target.hard),
                ("heat", !(DeviceInfo.isPhone && maxThermal >= 2)),
            ]
            r.passed = checks.filter { $0.1 }.count; r.total = checks.count
            let fails = checks.filter { !$0.1 }.map { $0.0 }
            r.note += (fails.isEmpty ? "PASS. " : "FAIL: " + fails.joined(separator: ", ") + ". ")
                + String(format: "First words median %.1f s, worst %.1f s (target %.0f s). Chat median %.1f s, worst %.1f s (target %.0f s). ",
                         sortedFirsts.isEmpty ? 0 : sortedFirsts[sortedFirsts.count / 2], sortedFirsts.last ?? 0, target.first,
                         sortedChats.isEmpty ? 0 : sortedChats[sortedChats.count / 2], sortedChats.last ?? 0, target.chat)
                + "Hard task " + (hard.map { String(format: "%.0f s", $0) } ?? "failed") + String(format: " (target %.0f s). ", target.hard)
            r.config += DeviceInfo.isPhone ? " · phone targets" : " · Mac targets"
        case .prompts:
            let url = Store.url("prompts.jsonl")
            let items: [[String: String]] = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").compactMap {
                (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: String]
            }
            if items.isEmpty { lines.append("No prompts.jsonl found. Run scripts/inkling_helper.py prompts on the Mac first."); completed = false }
            itemCount = items.count
            var out = ""
            for (i, item) in items.enumerated() {
                if stopRequested { completed = false; break }
                if bs.coolBetween { await coolDown() }
                itemIndex = i + 1; itemLabel = item["kind"].map { "Prompt \(i + 1) (\($0))" } ?? "Prompt \(i + 1)"
                guard let p = item["prompt"], let res = await turn(GenRequest(messages: [(.user, p)], effort: .none,
                                                                                maxTokens: es.maxTokens, temperature: 0)) else { break }
                var row = item; row["answer"] = res.answer; row["finish"] = res.stats.finish
                row["decodeTps"] = String(format: "%.2f", res.stats.decodeTps); row["device"] = DeviceInfo.name
                if let d = try? JSONSerialization.data(withJSONObject: row), let s = String(data: d, encoding: .utf8) { out += s + "\n" }
                let line = String(format: "%d. %@ · %d tok, %.2f tok/s, %@", i + 1, String(p.prefix(60)), res.stats.generatedTokens, res.stats.decodeTps, res.stats.finish)
                lines.append(line); r.details.append(line)
            }
            try? out.write(to: Store.url("answers.jsonl"), atomically: true, encoding: .utf8)
            r.config += " · \(items.count) prompts"
        }
#if os(macOS)
        if let busy = BenchRunner.otherEngineBusy() { r.note = "Shared machine: \(busy) was busy during this run, so speeds are understated" }
#endif
        r.completed = completed
        r.wallSeconds = Date().timeIntervalSince(started)
        r.maxThermal = maxThermal
        r.peakMemoryGB = peak
        return store.record(r)
    }
}
