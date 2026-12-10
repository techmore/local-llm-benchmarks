import Foundation
import Observation

/// What one generation request asks for, whichever engine serves it.
struct GenRequest {
    var system: String? = nil
    var messages: [(role: ChatMessage.Role, text: String)]
    var effort: Effort = .none
    var thinkBudget: Int? = nil
    var maxTokens: Int
    var temperature: Double
    /// Local engines: continue the context of the previous turn and send only the newest user message.
    var continueSession = false
    var seed: UInt64 = 42
}

struct GenResult {
    var answer: String
    var thinking: String
    var stats: TurnStats
}

enum Phase: Equatable { case idle, loading, reading, thinking, answering }

/// Inkling's native chat format, as written by the model's embedded template.
enum InklingPrompt {
    static func roleToken(_ r: ChatMessage.Role) -> String {
        switch r { case .user: "<|message_user|>"; case .assistant: "<|message_model|>"; case .system: "<|message_system|>" }
    }
    static func message(_ r: ChatMessage.Role, _ text: String) -> String {
        roleToken(r) + "<|content_text|>" + text + "<|end_message|>" + (r == .assistant ? "<|content_model_end_sampling|>" : "")
    }
    /// With effort off the answer channel is opened directly, which skips thinking entirely.
    static func generationTail(_ effort: Effort) -> String { effort == .none ? "<|message_model|><|content_text|>" : "" }

    static func render(_ q: GenRequest) -> String {
        var s = ""
        if let sys = q.system, !sys.isEmpty { s += message(.system, sys) }
        s += message(.system, "Thinking effort level: \(q.effort.level)")
        for m in q.messages { s += message(m.role, m.text) }
        return s + generationTail(q.effort)
    }
    static func continuation(_ q: GenRequest) -> String {
        guard let last = q.messages.last else { return "" }
        return message(last.role, last.text) + generationTail(q.effort)
    }
}

/// ChatML with <think>, as written by Nanbeige's and Qwen's templates. Thinking off pre-fills an empty think block.
enum ChatMLPrompt {
    static let defaultSystem = "你是南北阁，一款由BOSS直聘自主研发并训练的专业大语言模型。"
    static func message(_ r: ChatMessage.Role, _ text: String) -> String { "<|im_start|>\(r.rawValue)\n\(text)<|im_end|>\n" }
    static func generationTail(_ effort: Effort) -> String {
        "<|im_start|>assistant\n" + (effort == .none ? "<think>\n\n</think>\n\n" : "<think>\n")
    }
    static func render(_ q: GenRequest) -> String {
        var s = message(.system, q.system?.isEmpty == false ? q.system! : defaultSystem)
        for m in q.messages where m.role != .system { s += message(m.role, m.text) }
        return s + generationTail(q.effort)
    }
    static func continuation(_ q: GenRequest) -> String {
        guard let last = q.messages.last else { return "" }
        return message(last.role, last.text) + generationTail(q.effort)
    }
}

/// Owns the loaded engine and the live state the screens show while it runs.
@MainActor @Observable
final class EngineHost {
    var phase: Phase = .idle
    var status = "Engine not loaded"
    var loadedName: String?
    var loadSeconds: Double?
    var error: String?
    // live counters for the current turn
    var readDone = 0
    var readTotal = 0
    var tokens = 0
    var thinkingTokens = 0
    var turnStart = Date()
    var writeStart = Date()
    var readStart = Date()
    var maxTokens = 0
    var thermal = ProcessInfo.processInfo.thermalState.rawValue
    var memoryGB = 0.0

    @ObservationIgnored private var runner: InkRunner?
    @ObservationIgnored private var runnerSettings: EngineSettings?
    @ObservationIgnored private let queue = DispatchQueue(label: "ink.engine", qos: .userInitiated)
    @ObservationIgnored private var serverTask: Task<Void, Never>?
    @ObservationIgnored private var cancelServer = false
    /// Identifies whose context the local engine currently holds (a conversation id, or a bench run).
    @ObservationIgnored var sessionOwner: String?
    @ObservationIgnored var sessionTurns = 0
    @ObservationIgnored var sessionEffort: Effort?

    var busy: Bool { phase != .idle }
    var writeRate: Double {
        let t = Date().timeIntervalSince(writeStart); return tokens > 0 && t > 0 ? Double(tokens) / t : 0
    }
    var readRate: Double {
        let t = Date().timeIntervalSince(readStart); return readDone > 0 && t > 0 ? Double(readDone) / t : 0
    }

    func sample() {
        thermal = ProcessInfo.processInfo.thermalState.rawValue
        memoryGB = Double(InkRunner.footprintBytes()) / 1e9
    }

    func unload() {
        runner = nil; runnerSettings = nil; loadedName = nil; loadSeconds = nil
        sessionOwner = nil; status = "Engine unloaded"
    }

    var thermalName: String { ["cool", "fair", "serious", "critical"][min(max(thermal, 0), 3)] }

    /// Load (or reuse) the local engine for these settings.
    func ensureLoaded(_ s: EngineSettings) async throws -> InkRunner {
        if let r = runner, runnerSettings == s { return r }
        runner = nil; loadedName = nil; sessionOwner = nil
        guard FileManager.default.fileExists(atPath: s.resolvedModelPath) else {
            throw NSError(domain: "Ink", code: 2, userInfo: [NSLocalizedDescriptionKey:
                "Model file not found at \(s.resolvedModelPath). Copy \(DeviceInfo.modelFile) into the app's documents (Finder › iPhone › Files on the phone)."])
        }
        phase = .loading; status = "Loading \(s.kind.label)…"
        let cfg = InkConfig()
        cfg.modelPath = s.resolvedModelPath
        cfg.shaderDir = Bundle.main.resourceURL!.appendingPathComponent("SmolShaders").path
        cfg.backend = s.kind == .llama ? .llama : .smol
        cfg.contextSize = s.contextSize; cfg.cacheMiB = s.cacheMiB; cfg.ioThreads = s.ioThreads
        cfg.ubatch = s.ubatch; cfg.mlock = s.mlock; cfg.threads = s.threads; cfg.batch = s.batch
        cfg.chatFormat = s.profile.format == .chatml ? 1 : 0
        // smol-metal reads INK_DEFER from the environment.
        if s.kind == .smol && s.missDefer > 0 { setenv("INK_DEFER", String(s.missDefer), 1) } else { unsetenv("INK_DEFER") }
        if s.kind == .smol && s.missPrior > 0 { setenv("INK_CACHE_PRIOR", String(s.missPrior), 1) } else { unsetenv("INK_CACHE_PRIOR") }
        let result: Result<InkRunner, Error> = await withCheckedContinuation { cont in
            queue.async {
                do { cont.resume(returning: .success(try InkRunner(config: cfg))) }
                catch { cont.resume(returning: .failure(error)) }
            }
        }
        phase = .idle
        switch result {
        case .success(let r):
            runner = r; runnerSettings = s; loadedName = "\(s.profile.name) · \(r.engineName)"; loadSeconds = r.loadSeconds
            status = String(format: "%@ loaded in %.1f s", r.engineName, r.loadSeconds)
            sample()
            return r
        case .failure(let e):
            status = "Load failed"; error = e.localizedDescription
            throw e
        }
    }

    func cancel() {
        runner?.cancel()
        cancelServer = true
        serverTask?.cancel()
    }

    /// Generate a reply. `onPiece` receives answer and thinking text as it streams.
    func generate(_ q: GenRequest, settings s: EngineSettings, owner: String,
                  onPiece: @escaping @MainActor (String, Bool) -> Void) async throws -> GenResult {
        error = nil
        if s.kind == .server { return try await generateServer(q, settings: s, onPiece: onPiece) }
        let r = try await ensureLoaded(s)
        let canContinue = q.continueSession && sessionOwner == owner && sessionEffort == q.effort
            && sessionTurns == q.messages.count - 1 && r.position > 0
        let chatml = s.profile.format == .chatml
        let prompt = canContinue ? (chatml ? ChatMLPrompt.continuation(q) : InklingPrompt.continuation(q))
                                 : (chatml ? ChatMLPrompt.render(q) : InklingPrompt.render(q))
        let budget = q.thinkBudget ?? q.effort.defaultBudget
        readDone = 0; readTotal = 0; tokens = 0; thinkingTokens = 0; maxTokens = q.maxTokens
        turnStart = Date(); readStart = Date(); writeStart = Date()
        phase = .reading; status = canContinue ? "Reading your message" : "Reading the conversation"
        let out: InkTurnResult = await withCheckedContinuation { cont in
            queue.async {
                let res = r.runPrompt(prompt, append: canContinue, maxTokens: q.maxTokens, thinkBudget: budget,
                                      temperature: q.temperature, seed: q.seed,
                                      onPiece: { piece, ch, gen, think in
                                          let thinking = ch == .thinking
                                          Task { @MainActor in
                                              if self.phase == .reading { self.writeStart = Date() }
                                              self.phase = thinking ? .thinking : .answering
                                              self.tokens = gen; self.thinkingTokens = think
                                              if !piece.isEmpty { onPiece(piece, thinking) }
                                          }
                                      },
                                      onPrefill: { done, total in
                                          Task { @MainActor in self.readDone = done; self.readTotal = total }
                                      })
                cont.resume(returning: res)
            }
        }
        // Let queued piece callbacks land before reporting.
        await Task.yield()
        phase = .idle
        sample()
        let clean = out.finishReason == "stop"
        sessionOwner = owner; sessionEffort = q.effort
        sessionTurns = clean ? q.messages.count + 1 : -1   // an interrupted turn forces a full re-read next time
        if out.finishReason == "context full" { sessionOwner = nil }
        var stats = TurnStats(engine: s.kind.label, promptTokens: out.promptTokens, reusedTokens: out.reusedTokens,
                              prefillSeconds: out.prefillSeconds, generatedTokens: out.generatedTokens,
                              thinkingTokens: out.thinkingTokens, decodeSeconds: out.decodeSeconds,
                              firstAnswerSeconds: out.firstAnswerSeconds >= 0 ? out.firstAnswerSeconds : nil,
                              finish: out.finishReason, thinkingCut: out.thinkingCut)
        stats.engineSeconds = out.engineSeconds
        stats.cacheHits = Int(out.cacheHits); stats.cacheMisses = Int(out.cacheMisses)
        status = String(format: "Done: %.2f tok/s writing, %.1f tok/s reading", stats.decodeTps, stats.prefillTps)
        return GenResult(answer: out.answer, thinking: out.thinking, stats: stats)
    }

    // MARK: OpenAI-style server (smol-server on the Mac)

    private func generateServer(_ q: GenRequest, settings s: EngineSettings,
                                onPiece: @escaping @MainActor (String, Bool) -> Void) async throws -> GenResult {
        guard let url = URL(string: s.serverURL.trimmingCharacters(in: .whitespaces) + "/v1/chat/completions") else {
            throw NSError(domain: "Ink", code: 3, userInfo: [NSLocalizedDescriptionKey: "Bad server address"])
        }
        var msgs: [[String: String]] = []
        if let sys = q.system, !sys.isEmpty { msgs.append(["role": "system", "content": sys]) }
        for m in q.messages { msgs.append(["role": m.role.rawValue, "content": m.text]) }
        var body: [String: Any] = ["messages": msgs, "max_tokens": q.maxTokens, "temperature": q.temperature, "stream": true,
                                   "stream_options": ["include_usage": true]]
        if s.profile.format == .inkling {
            body["reasoning_effort"] = q.effort == .none ? "0.0" : q.effort.level
        } else {
            body["chat_template_kwargs"] = ["enable_thinking": q.effort != .none]
        }
        var req = URLRequest(url: url); req.httpMethod = "POST"; req.timeoutInterval = 1800
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        readDone = 0; readTotal = 0; tokens = 0; thinkingTokens = 0; maxTokens = q.maxTokens
        turnStart = Date(); readStart = Date(); writeStart = Date(); cancelServer = false
        phase = .reading; status = "Waiting for the server"
        defer { phase = .idle }
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw NSError(domain: "Ink", code: 4, userInfo: [NSLocalizedDescriptionKey: "Server answered \((resp as? HTTPURLResponse)?.statusCode ?? 0)"])
        }
        var answer = "", thinking = "", finish = "length", first: Double?, firstToken: Date?
        var promptTokens = 0, completion = 0
        for try await line in bytes.lines {
            if cancelServer { finish = "cancelled"; break }
            guard line.hasPrefix("data: ") else { continue }
            let payload = line.dropFirst(6)
            if payload == "[DONE]" { break }
            guard let obj = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else { continue }
            if let u = obj["usage"] as? [String: Any] {
                promptTokens = u["prompt_tokens"] as? Int ?? promptTokens
                completion = u["completion_tokens"] as? Int ?? completion
            }
            guard let ch = (obj["choices"] as? [[String: Any]])?.first else { continue }
            if let f = ch["finish_reason"] as? String { finish = f }
            let delta = ch["delta"] as? [String: Any] ?? [:]
            if firstToken == nil, delta["content"] != nil || delta["reasoning_content"] != nil {
                firstToken = Date(); writeStart = Date()
            }
            if let t = delta["reasoning_content"] as? String, !t.isEmpty {
                thinking += t; thinkingTokens += 1; tokens += 1; phase = .thinking; onPiece(t, true)
            }
            if let t = delta["content"] as? String, !t.isEmpty {
                answer += t; tokens += 1; phase = .answering; onPiece(t, false)
                if first == nil, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { first = Date().timeIntervalSince(turnStart) }
            }
        }
        let end = Date()
        let prefill = firstToken.map { $0.timeIntervalSince(turnStart) } ?? end.timeIntervalSince(turnStart)
        let stats = TurnStats(engine: "server", promptTokens: promptTokens, reusedTokens: 0, prefillSeconds: prefill,
                              generatedTokens: max(completion, tokens), thinkingTokens: thinkingTokens,
                              decodeSeconds: end.timeIntervalSince(firstToken ?? end), firstAnswerSeconds: first,
                              finish: finish == "stop" ? "stop" : finish)
        status = String(format: "Done: %.2f tok/s writing", stats.decodeTps)
        return GenResult(answer: answer, thinking: thinking, stats: stats)
    }
}
