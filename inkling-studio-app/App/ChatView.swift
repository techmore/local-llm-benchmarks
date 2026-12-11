import SwiftUI

struct ChatView: View {
    @Environment(Store.self) private var store
    @Environment(EngineHost.self) private var engine
    @AppStorage("showThinking") private var showThinking = true
    @State private var currentID: UUID?
    @State private var draft = ""
    @State private var task: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var index: Int? { store.conversations.firstIndex { $0.id == currentID } }
    private var convo: Conversation? { index.map { store.conversations[$0] } }

    var body: some View {
        VStack(spacing: 0) {
            EngineStatusBar()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if let c = convo, !c.messages.isEmpty {
                            ForEach(c.messages) { m in
                                MessageRow(message: m, showThinking: showThinking,
                                           live: engine.busy && m.id == c.messages.last?.id && m.role == .assistant)
                                    .id(m.id)
                            }
                        } else {
                            EmptyChat { draft = $0; send() }
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding()
                    .frame(maxWidth: 820)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: convo?.messages.last?.text) { proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: convo?.messages.last?.thinking) { if showThinking { proxy.scrollTo("bottom", anchor: .bottom) } }
            }
            composer
        }
        .navigationTitle(convo?.title ?? "Chat")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem { chatsMenu }
            ToolbarItem {
                Toggle(isOn: $showThinking) { Label("Show thinking", systemImage: showThinking ? "brain.head.profile.fill" : "brain.head.profile") }
                    .help("Show or hide the model's thinking")
            }
            ToolbarItem {
                Button { newChat() } label: { Label("New chat", systemImage: "square.and.pencil") }
                    .disabled(engine.busy)
            }
        }
        .onAppear {
            if currentID == nil { currentID = store.conversations.sorted { $0.updated > $1.updated }.first?.id }
            // STUDIO_CHAT="message" starts a new chat with that message (unattended runs over devicectl).
            if let msg = ProcessInfo.processInfo.environment["STUDIO_CHAT"], !msg.isEmpty, !Self.autoSent {
                Self.autoSent = true
                if let e = ProcessInfo.processInfo.environment["STUDIO_EFFORT"].flatMap(Effort.init(rawValue:)) { lastEffort = e }
                newChat(); draft = msg; send()
            }
        }
    }

    private var chatsMenu: some View {
        Menu {
            ForEach(store.conversations.sorted { $0.updated > $1.updated }.prefix(20)) { c in
                Button { currentID = c.id } label: { Text(c.title) }
            }
            if let c = convo {
                Divider()
                Button("Delete this chat", role: .destructive) {
                    store.conversations.removeAll { $0.id == c.id }; currentID = nil
                }.disabled(engine.busy)
            }
        } label: { Label("Chats", systemImage: "clock.arrow.circlepath") }
    }

    private var effortBinding: Binding<Effort> {
        Binding(get: { convo?.effort ?? lastEffort },
                set: { e in lastEffort = e; if let i = index { store.conversations[i].effort = e } })
    }
    @AppStorage("lastEffort") private var lastEffort: Effort = .none

    private var composer: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message \(store.engine.profile.name)", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 18).fill(.quaternary.opacity(0.6)))
                    .focused($focused)
                    .onSubmit(send)
                if engine.busy {
                    Button { engine.cancel() } label: { Image(systemName: "stop.circle.fill").font(.title) }
                        .buttonStyle(.plain).help("Stop")
                } else {
                    Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title) }
                        .buttonStyle(.plain)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            HStack {
                Picker("Thinking", selection: effortBinding) {
                    ForEach(Effort.allCases) { e in
                        Text(DeviceInfo.isPhone ? "Thinking: \(e.label)" : e.label).tag(e)
                    }
                }
#if os(iOS)
                .pickerStyle(.menu)
                .fixedSize()
#else
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)
#endif
                .disabled(engine.busy)
                Spacer()
                Text(engineCaption).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var engineCaption: String {
        let e = effortBinding.wrappedValue
        let budget = e == .none ? "answers straight away" : "thinks for up to \(e.defaultBudget) tokens"
        return "\(store.engine.kind.label) · \(budget)"
    }

    /// A chat title cut at a word boundary, with an ellipsis when shortened.
    static func title(from text: String) -> String {
        let line = text.split(separator: "\n").first.map(String.init) ?? text
        guard line.count > 40 else { return line }
        var cut = String(line.prefix(40))
        if let space = cut.lastIndex(of: " ") { cut = String(cut[..<space]) }
        return cut.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
    }

    static var autoSent = false

    private func newChat() {
        let c = Conversation(effort: lastEffort)
        store.conversations.append(c); currentID = c.id
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !engine.busy else { return }
        draft = ""
        if index == nil { newChat() }
        guard let i = index else { return }
        if store.conversations[i].messages.isEmpty { store.conversations[i].title = Self.title(from: text) }
        store.conversations[i].messages.append(ChatMessage(role: .user, text: text))
        let history = store.conversations[i].messages.map { (role: $0.role, text: $0.text) }
        let effort = store.conversations[i].effort
        let reply = ChatMessage(role: .assistant, text: "")
        store.conversations[i].messages.append(reply)
        let cid = store.conversations[i].id, rid = reply.id
        let settings = store.engine
        task = Task {
            func edit(_ f: (inout ChatMessage) -> Void) {
                guard let ci = store.conversations.firstIndex(where: { $0.id == cid }),
                      let mi = store.conversations[ci].messages.firstIndex(where: { $0.id == rid }) else { return }
                f(&store.conversations[ci].messages[mi])
                store.conversations[ci].updated = Date()
            }
            do {
                let q = GenRequest(messages: history, effort: effort, maxTokens: settings.maxTokens,
                                   temperature: settings.temperature, continueSession: true,
                                   seed: UInt64.random(in: 1...UInt64.max))
                let res = try await engine.generate(q, settings: settings, owner: cid.uuidString) { piece, thinking in
                    edit { m in if thinking { m.thinking += piece } else { m.text += piece } }
                }
                edit { m in
                    m.text = res.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                    m.thinking = res.thinking.trimmingCharacters(in: .whitespacesAndNewlines)
                    m.stats = res.stats
                    if m.text.isEmpty { m.text = res.stats.finish == "cancelled" ? "(stopped)" : "(no answer: \(res.stats.finish))" }
                }
            } catch {
                edit { m in m.text = "⚠️ \(error.localizedDescription)" }
            }
        }
    }
}

struct MessageRow: View {
    let message: ChatMessage
    let showThinking: Bool
    let live: Bool
    @State private var expanded = false

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 60)
                Text(message.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.accentColor.opacity(0.18)))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if !message.thinking.isEmpty {
                    DisclosureGroup(isExpanded: Binding(get: { expanded || (showThinking && live) }, set: { expanded = $0 })) {
                        Text(message.thinking)
                            .font(.callout).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } label: {
                        Label(live && message.text.isEmpty ? "Thinking…" : "Thought for \(message.stats?.thinkingTokens ?? 0) tokens",
                              systemImage: "brain.head.profile")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .opacity(showThinking || expanded ? 1 : 0.8)
                }
                if message.text.isEmpty && live {
                    ProgressView().controlSize(.small)
                } else {
                    Text(LocalizedStringKey(message.text))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let s = message.stats {
                    Text(statsLine(s)).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                }
            }
            .onAppear { expanded = showThinking && message.text.isEmpty }
        }
    }

    func statsLine(_ s: TurnStats) -> String {
        var parts = [s.engine,
                     String(format: "read %d tokens at %.1f tok/s", s.promptTokens, s.prefillTps),
                     String(format: "wrote %d tokens at %.1f tok/s", s.generatedTokens, s.decodeTps)]
        if s.reusedTokens > 0 { parts.append("\(s.reusedTokens) tokens reused") }
        if let f = s.firstAnswerSeconds { parts.append(String(format: "first words after %.1f s", f)) }
        if s.thinkingCut { parts.append("thinking budget reached") }
        if s.finish != "stop" { parts.append(s.finish) }
        return parts.joined(separator: " · ")
    }
}

struct EmptyChat: View {
    let pick: (String) -> Void
    static let suggestions: [(title: String, prompt: String)] = [
        ("Plan my week", "Plan my week: three priorities and one thing to drop."),
        ("Explain MoE on a phone", "Explain why a mixture-of-experts model can run on a phone."),
        ("Draft a team update", "Draft a short, friendly status update for my team."),
        ("17 × 23, with steps", "What is 17 × 23? Show the steps."),
    ]
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(.tint)
            Text("Inkling 2 Mini, on this device").font(.title2.bold())
            Text("Everything runs locally. Nothing leaves the device.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            VStack(spacing: 8) {
                ForEach(Self.suggestions, id: \.title) { s in
                    Button { pick(s.prompt) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).font(.callout.bold())
                            Text(s.prompt).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
                    }.buttonStyle(.plain)
                }
            }.frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}
