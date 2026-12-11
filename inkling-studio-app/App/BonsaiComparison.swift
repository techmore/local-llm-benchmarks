#if os(iOS)
import Foundation
import UIKit

/// Opt-in, fixed comparison run. Preferences and conversations stay in their normal store.
@MainActor
extension BenchRunner {
    func runBonsaiComparison(store: Store, engine: EngineHost) async -> Receipt? {
        let destination = Store.url("bonsai-multi-if-v1.jsonl")
        guard running == nil, !FileManager.default.fileExists(atPath: destination.path) else { return nil }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil),
              let file = try? FileHandle(forWritingTo: destination) else { return nil }
        let began = ProcessInfo.processInfo.systemUptime
        func record(_ event: String, _ fields: [String: Any] = [:]) throws {
            var row = fields
            row["event"] = event
            row["sinceLaunch"] = ProcessInfo.processInfo.systemUptime - began
            let data = try JSONSerialization.data(withJSONObject: row)
            try file.write(contentsOf: data + Data([10]))
            try file.synchronize()
        }
        running = .multiIF
        started = Date(); stopRequested = false
        lines = []; lastAnswer = ""; itemCount = 9; itemIndex = 0
        let previousTimer = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { running = nil; UIApplication.shared.isIdleTimerDisabled = previousTimer; try? file.close() }
        var settings = store.engine
        settings.select(.byID("inkling-2-mini"))
        settings.kind = .smol; settings.contextSize = 2048; settings.cacheMiB = 2048
        settings.ioThreads = 2; settings.deferTau = 0.05; settings.cachePrior = 0.05
        settings.mlock = false; settings.batch = 32; settings.ubatch = 64; settings.threads = 4
        var receipt = Receipt(test: .multiIF, device: DeviceInfo.name, deviceKind: DeviceInfo.kind, engine: settings.kind.label, config: settings.configKey)
        receipt.model = settings.profile.id; receipt.effort = .none; receipt.config += " · Bonsai comparison · 256 cap"
        let owner = UUID().uuidString
        var history: [(role: ChatMessage.Role, text: String)] = []
        var visibleCount = 0, maximumHeat = 0, peak = 0.0
        var stop = ""
        do {
            try record("preflight", ["thermal":ProcessInfo.processInfo.thermalState.rawValue])
            itemLabel = "Waiting for nominal thermal state"
            while ProcessInfo.processInfo.thermalState.rawValue != 0 && !stopRequested && Date().timeIntervalSince(started) < 1200 {
                try await Task.sleep(for: .milliseconds(250))
            }
            guard !stopRequested, ProcessInfo.processInfo.thermalState.rawValue == 0 else { throw ComparisonStop("NominalPreflightTimeoutOrCancelled") }
            try record("runStart", ["system":Fixtures.multiSystem,"channelMode":"forced answer (Studio thinking off)","context":2048,"maxTokens":256,"cacheMiB":2048,"readers":2,"defer":0.05,"prior":0.05,"temperature":0,"strategy":"smol-metal"])
            let open = ProcessInfo.processInfo.systemUptime
            _ = try await engine.ensureLoaded(settings)
            try record("loaded", ["loadSeconds":ProcessInfo.processInfo.systemUptime-open])
            guard Fixtures.multi.count == 9 else { throw ComparisonStop("FixtureMismatch") }
            for (index,t) in Fixtures.multi.enumerated() {
                if stopRequested { throw ComparisonStop("UserCancelled") }
                let reset = index == 0 || t.resetBefore
                if reset { history.removeAll() }
                history.append((.user,t.prompt))
                itemIndex = index+1; itemLabel = t.id; itemStarted = Date(); lastAnswer = ""
                let start = ProcessInfo.processInfo.systemUptime
                let heat = HeatWindow(start: start)
                var first: Double?
                try record("submit", ["id":t.id,"turn":index+1,"resetBefore":reset,"thermal":heat.lastState])
                let watcher = Task { @MainActor in
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .milliseconds(250)) } catch { break }
                        heat.sample()
                        if heat.lower > 30 { engine.cancel() }
                    }
                }
                defer { watcher.cancel() }
                let result = try await engine.generate(GenRequest(system: Fixtures.multiSystem, messages:history, effort:.none, maxTokens:256, temperature:0, continueSession:!reset), settings:settings, owner:owner) { piece,thinking in
                    if !thinking {
                        self.lastAnswer += piece
                        if first == nil && !self.lastAnswer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { first = ProcessInfo.processInfo.systemUptime-start }
                    }
                }
                heat.sample()
                let elapsed = ProcessInfo.processInfo.systemUptime-start
                let stats = result.stats
                let saved = ["stop","length","eos","max tokens","max_tokens"].contains(stats.finish) && heat.lower <= 30 && !stopRequested
                try record("answer", ["id":t.id,"reply":result.answer,"completed":saved,"finishReason":stats.finish,
                    "generatedTokens":stats.generatedTokens,"thinkingTokens":stats.thinkingTokens,"freshTokens":stats.promptTokens,
                    "reusedTokens":stats.reusedTokens,"firstVisibleSeconds":first as Any? ?? NSNull(),"turnSeconds":elapsed,
                    "prefillSeconds":stats.prefillSeconds,"decodeSeconds":stats.decodeSeconds,"cacheHits":stats.cacheHits,"cacheMisses":stats.cacheMisses])
                if saved {
                    visibleCount += result.answer.isEmpty ? 0 : 1
                    history.append((.assistant,result.answer))
                }
                let recovery = ProcessInfo.processInfo.systemUptime
                while saved && !stopRequested && heat.lower <= 30 &&
                     (heat.lastState >= 2 || (index == 8 && ProcessInfo.processInfo.systemUptime-recovery < 30)) {
                    try await Task.sleep(for:.milliseconds(250)); heat.sample()
                }
                watcher.cancel(); heat.sample()
                maximumHeat = max(maximumHeat,heat.maximum)
                peak = max(peak,engine.memoryGB)
                try record("gate",["id":t.id,"hotSecondsLower":heat.lower,"hotSecondsUpper":heat.upper,
                    "maximumThermal":heat.maximum,"maxSampleGapSeconds":heat.gap,"recoverySeconds":ProcessInfo.processInfo.systemUptime-recovery])
                receipt.prefillSeconds += stats.prefillSeconds; receipt.decodeSeconds += stats.decodeSeconds
                receipt.promptTokens += stats.promptTokens; receipt.generatedTokens += stats.generatedTokens
                receipt.details.append(t.id+" · "+stats.finish)
                if heat.lower > 30 { throw ComparisonStop("ThermalRework") }
                if !saved { throw ComparisonStop(stopRequested ? "UserCancelled" : stats.finish) }
            }
        } catch { stop = (error as? ComparisonStop)?.reason ?? error.localizedDescription }
        try? record("end",["status":stop.isEmpty ? "finished":"stopped","reason":stop,"visibleCompleted":visibleCount])
        receipt.completed = stop.isEmpty; receipt.total = 9
        receipt.wallSeconds = Date().timeIntervalSince(started); receipt.maxThermal = maximumHeat; receipt.peakMemoryGB = peak
        receipt.note = "Full visible replies saved for official Multi-IF scoring. " + stop
        return store.record(receipt)
    }
}
private struct ComparisonStop: Error { let reason:String; init(_ reason:String){self.reason=reason} }
@MainActor private final class HeatWindow {
    var last:Double, lastState:Int, maximum:Int
    var lower=0.0, upper=0.0, gap=0.0
    init(start:Double) { last=start; lastState=ProcessInfo.processInfo.thermalState.rawValue; maximum=lastState }
    func sample() {
        let now=ProcessInfo.processInfo.systemUptime, state=ProcessInfo.processInfo.thermalState.rawValue
        let dt=now-last
        if dt>2 { upper+=dt }
        else { if lastState>=2 && state>=2 { lower+=dt }; if lastState>=2 || state>=2 { upper+=dt } }
        gap=max(gap,dt); maximum=max(maximum,state); last=now; lastState=state
    }
}
#endif
