import Foundation

enum ChatFormat: String, Codable {
    case inkling, chatml, lfm, gguf
}

struct ModelProfile: Identifiable, Equatable, Codable {
    let id: String
    let name: String
    let fileName: String
    let sha256: String?
    let macPath: String?   // where the Mac keeps the file; nil means the default location
    let engines: [EngineKind]
    let format: ChatFormat
    let defaultEffort: Effort

    static let fallback = ModelProfile(id: "inkling-2-mini", name: "Inkling 2 Mini", fileName: DeviceInfo.modelFile, sha256: "7f6716b2c1afcd00cedf3ca49e2ac61c19074c7eea01f81ab2e4498968d40529", macPath: nil, engines: [.smol, .llama, .server], format: .inkling, defaultEffort: .none)
    static let all: [ModelProfile] = load()

    private static func load() -> [ModelProfile] {
        guard let url = Bundle.main.url(forResource: "models", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [fallback] }
        let decoded = (try? JSONDecoder().decode([ModelProfile].self, from: data)) ?? []
        return decoded.isEmpty ? [fallback] : decoded
    }

    /// The file to open by default: the app's documents on iOS, `macPath` (or Inkling's default) on the Mac.
    var defaultPath: String {
#if os(iOS)
        return Store.documents.appendingPathComponent(fileName).path
#else
        if let p = macPath { return (p as NSString).expandingTildeInPath }
        return DeviceInfo.defaultModelPath
#endif
    }

    static func byID(_ id: String) -> ModelProfile {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}
