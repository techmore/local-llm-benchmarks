import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(EngineHost.self) private var engine

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Picker("Model", selection: Binding(get: { store.engine.profile.id },
                                                   set: { store.engine.select(ModelProfile.byID($0)) })) {
                    ForEach(ModelProfile.all) { Text($0.name).tag($0.id) }
                }
                Picker("Engine", selection: $store.engine.kind) {
                    ForEach(store.engine.profile.engines) { Text($0.label).tag($0) }
                }
                LabeledContent("Model file") {
                    Text(modelStatus).font(.caption).foregroundStyle(modelExists ? .secondary : Color.red).multilineTextAlignment(.trailing)
                }
                TextField("Model path", text: $store.engine.modelPath).font(.caption.monospaced())
                if store.engine.kind == .server {
                    TextField("Server address", text: $store.engine.serverURL)
                }
            } header: { Text("Engine") } footer: {
                Text(engineHelp)
            }

            if store.engine.kind == .smol {
                Section("smol-metal") {
                    Stepper("Expert cache: \(store.engine.cacheMiB) MiB", value: $store.engine.cacheMiB, in: 256...8192, step: 256)
                    Toggle("Lock the cache in memory", isOn: $store.engine.mlock)
                    Picker("Uncached experts", selection: Binding(get: { store.engine.missDefer }, set: { store.engine.deferTau = $0 })) {
                        Text("Always read (exact)").tag(0.0)
                        Text("Defer under 5% (balanced)").tag(0.05)
                        Text("Defer under 12% (fast)").tag(0.12)
                    }
                    Text("Deferring skips an expert that is not in the cache when its share of the routing is small, and reads it in the background for later tokens. iPhone 14 Pro: exact 1.48 tok/s and hot; 5% 2.99 tok/s and cool, GSM8K 29/30 like exact; 12% 4.27 tok/s, GSM8K 27/30.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Prefer cached experts (prior 0.05)", isOn: Binding(get: { store.engine.missPrior > 0 }, set: { store.engine.cachePrior = $0 ? 0.05 : 0 }))
                    if DeviceInfo.isPhone && store.engine.mlock && store.engine.cacheMiB >= 2048 {
                        Text("On the iPhone 14 Pro a locked 2 GB cache dropped writing to 0.2 tok/s. Leave this off.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Stepper("Storage readers: \(store.engine.ioThreads)", value: $store.engine.ioThreads, in: 1...16)
                    Stepper("Prompt batch: \(store.engine.ubatch)", value: $store.engine.ubatch, in: 16...512, step: 16)
                }
            }
            if store.engine.kind == .llama {
                Section("llama.cpp") {
                    Stepper("Threads: \(store.engine.threads)", value: $store.engine.threads, in: 1...16)
                    Stepper("Prompt batch: \(store.engine.batch)", value: $store.engine.batch, in: 8...512, step: 8)
                }
            }
            Section("Generation") {
                Stepper("Context: \(store.engine.contextSize) tokens", value: $store.engine.contextSize, in: 1024...32768, step: 1024)
                Stepper("Reply cap: \(store.engine.maxTokens) tokens", value: $store.engine.maxTokens, in: 64...8192, step: 64)
                VStack(alignment: .leading) {
                    Text("Temperature: \(store.engine.temperature, specifier: "%.2f")")
                    Slider(value: $store.engine.temperature, in: 0...1.2, step: 0.05)
                }
            }
            Section("Benchmarks") {
                Button("Use the comparable GSM8K preset (30 questions · thinking low · cap 4096)") {
                    store.bench.gsmCount = 30; store.bench.gsmEffort = .low; store.bench.gsmMaxTokens = 4096
                }
                Stepper("GSM8K questions: \(store.bench.gsmCount)", value: $store.bench.gsmCount, in: 1...30)
                Picker("GSM8K thinking", selection: $store.bench.gsmEffort) { ForEach(Effort.allCases) { Text($0.label).tag($0) } }
                Stepper("GSM8K cap: \(store.bench.gsmMaxTokens) tokens", value: $store.bench.gsmMaxTokens, in: 128...8192, step: 128)
                Picker("Multi-IF thinking", selection: $store.bench.multiEffort) { ForEach(Effort.allCases) { Text($0.label).tag($0) } }
                Stepper("Multi-IF cap: \(store.bench.multiMaxTokens) tokens", value: $store.bench.multiMaxTokens, in: 128...4096, step: 128)
                Toggle("Wait for the device to cool between items", isOn: $store.bench.coolBetween)
            }
            Section("Loaded engine") {
                LabeledContent("State", value: engine.loadedName ?? "not loaded")
                if let s = engine.loadSeconds { LabeledContent("Load time", value: String(format: "%.1f s", s)) }
                LabeledContent("Memory used", value: String(format: "%.2f GB", engine.memoryGB))
                LabeledContent("Device", value: "\(DeviceInfo.name) · \(String(format: "%.0f", DeviceInfo.memoryGB)) GB")
                if let e = engine.error { Text(e).font(.caption).foregroundStyle(.red) }
                HStack {
                    Button("Load now") { Task { try? await engine.ensureLoaded(store.engine) } }
                        .disabled(engine.busy || store.engine.kind == .server)
                    Button("Unload") { engine.unload() }.disabled(engine.busy || engine.loadedName == nil)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private var modelExists: Bool { FileManager.default.fileExists(atPath: store.engine.resolvedModelPath) }
    private var modelStatus: String {
        guard let a = try? FileManager.default.attributesOfItem(atPath: store.engine.resolvedModelPath),
              let size = a[.size] as? NSNumber else { return "Not found" }
        return String(format: "%.2f GB · found", size.doubleValue / 1e9)
    }
    private var engineHelp: String {
        switch store.engine.kind {
        case .smol: "Metal engine: dense weights stay on the GPU, experts stream from storage into a cache. Fastest exact engine on both devices."
        case .llama: "llama.cpp fallback. On the phone it runs on the CPU with the model memory-mapped (about 2 tok/s)."
        case .server: "An OpenAI-style server such as smol-server on the Mac. The phone can use the Mac's address on the same network."
        }
    }
}
