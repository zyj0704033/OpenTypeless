import OpenTypelessCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var state: AppState
    @State var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(Array(["通用", "语音识别", "AI 润色", "词典", "历史"].enumerated()), id: \.offset) {
                    Text($0.element).tag($0.offset)
                }
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.top, 14)
            Group {
                switch tab {
                case 1: ModelTab(state: state)
                case 2: PolishTab(state: state)
                case 3: DictionaryTab(state: state)
                case 4: HistoryTab(state: state)
                default: GeneralTab(state: state, openPolish: { tab = 2 })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 640, height: 560)
        .alert("出现问题", isPresented: .init(get: { state.problem != nil }, set: { if !$0 { state.problem = nil } })) {
            Button("好") {}
        } message: { Text(state.problem ?? "") }
    }
}

private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct SetupRow<Action: View>: View {
    let done: Bool
    let title: String
    let detail: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !done { Note(detail) }
            }
            Spacer()
            if !done { action }
        }
    }
}

struct UpdateSection: View {
    @Bindable var state: AppState
    @State private var checking = false
    @State private var result: String?

    var body: some View {
        Section("更新") {
            LabeledContent(state.update.map { "有新版本 \($0.version)" } ?? "当前版本 \(AppState.version)") {
                HStack {
                    if let result { Text(result).foregroundStyle(.secondary) }
                    if let update = state.update {
                        Link("去下载", destination: update.page)
                    } else {
                        Button("检查更新") { check() }.disabled(checking)
                    }
                }
            }
            Toggle("每天自动检查更新", isOn: $state.settings.checkUpdates)
        }
    }

    private func check() {
        checking = true
        result = nil
        Task {
            do {
                try await state.checkForUpdate()
                result = state.update == nil ? "已是最新版本" : nil
            } catch { result = "连不上 GitHub，请稍后再试" }
            checking = false
        }
    }
}

struct GeneralTab: View {
    @Bindable var state: AppState
    let openPolish: () -> Void
    @State private var hasKey = APIKeyStore.read() != nil
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("准备工作") {
                SetupRow(done: state.micGranted, title: "麦克风权限", detail: "用来听你说话，录音只在本机识别，不会保存。") {
                    Button("授权") { state.requestMicrophone() }
                }
                SetupRow(done: state.accessibilityGranted, title: "辅助功能权限",
                         detail: "用来响应快捷键，并把文字输入到其他应用。在系统设置里打开 OpenTypeless 的开关。") {
                    Button("授权") { state.requestAccessibility() }
                }
                SetupRow(done: state.models.isInstalled(state.settings.model), title: "语音模型",
                         detail: "首次使用需要下载，之后离线识别。") {
                    ModelAction(state: state, id: state.settings.model)
                }
                if state.settings.polishEnabled {
                    SetupRow(done: hasKey, title: "DeepSeek API Key（可选）",
                             detail: "填写后会自动改错字、处理改口、整理语句。不填则直接输入识别原文。") {
                        Button("去填写", action: openPolish)
                    }
                }
                if state.fnKeyConflict {
                    SetupRow(done: false, title: "Fn 键被系统占用",
                             detail: "在“键盘”设置里把“按下 🌐 键时”改为“不执行任何操作”，否则按 Fn 会同时触发系统功能。") {
                        Button("打开键盘设置") { AppState.openSettings("com.apple.Keyboard-Settings.extension") }
                    }
                }
            }
            Section("听写") {
                Picker("快捷键", selection: $state.settings.trigger) {
                    ForEach(TriggerKey.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Note("按住说话，松开输入。轻点一下进入免按住模式，再点一下结束。按 Esc 取消。")
                Picker("麦克风", selection: $state.settings.microphoneUID) {
                    Text("跟随系统").tag(String?.none)
                    ForEach(AudioRecorder.microphones(), id: \.id) { Text($0.name).tag(String?.some($0.id)) }
                }
                Toggle("自动去掉“嗯、呃、um”等语气词", isOn: $state.settings.removeFillers)
                Toggle("中文统一输出为简体", isOn: $state.settings.simplifiedChinese)
                Toggle("提示音", isOn: $state.settings.playSounds)
            }
            UpdateSection(state: state)
            Section {
                Toggle("登录时自动启动", isOn: $launchAtLogin).onChange(of: launchAtLogin) { _, on in
                    guard on != (SMAppService.mainApp.status == .enabled) else { return }
                    do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch {
                        state.problem = "无法修改登录项：\(error.localizedDescription)"
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct ModelAction: View {
    let state: AppState
    let id: ModelID

    var body: some View {
        switch state.models.status[id] ?? .idle {
        case .downloading(let p):
            HStack {
                ProgressView(value: p).frame(width: 110)
                Text("\(Int(p * 100))%").monospacedDigit().foregroundStyle(.secondary)
                Button("取消") { state.models.cancel(id) }
            }
        case .installing:
            HStack { ProgressView().controlSize(.small); Text("正在安装…") }
        case .failed(let why):
            VStack(alignment: .trailing) {
                Button("重试") { state.models.download(id) }
                Text(why).font(.callout).foregroundStyle(.red).multilineTextAlignment(.trailing)
            }
        case .idle:
            if state.models.isInstalled(id) {
                if state.settings.model == id {
                    Text("已安装").foregroundStyle(.secondary)
                } else {
                    Button("删除") { state.models.remove(id) }.help("删除已下载的模型，释放磁盘空间")
                }
            } else {
                Button("下载（\(ModelCatalog.info(id).bytes / 1_000_000) MB）") { state.models.download(id) }
            }
        }
    }
}

struct ModelTab: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section("识别模型") {
                ForEach(ModelID.allCases, id: \.self) { id in
                    let info = ModelCatalog.info(id)
                    HStack {
                        Button { state.settings.model = id } label: {
                            HStack {
                                Image(systemName: state.settings.model == id ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(state.settings.model == id ? Color.accentColor : Color.secondary)
                                VStack(alignment: .leading) { Text(info.name); Note(info.detail) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        ModelAction(state: state, id: id)
                    }
                }
            }
            Section { LabeledContent("状态", value: state.statusText) }
            Section { Note("识别完全在本机进行。模型从 GitHub 或 Hugging Face（连不上时用镜像站 hf-mirror.com）下载并校验，保存在“资源库/Application Support/OpenTypeless”。") }
        }
        .formStyle(.grouped)
    }
}

struct PolishTab: View {
    @Bindable var state: AppState
    @State private var key = ""
    @State private var saved = false
    @State private var testing = false
    @State private var result: String?
    @State private var sample = "嗯那个我们周三，不对，周四下午开会，然后你记得把文当带上"

    var body: some View {
        Form {
            Section {
                Toggle("用 AI 整理识别结果", isOn: $state.settings.polishEnabled)
                Note("开启后，识别出的文字会发送到下面的接口，用来改正错字、处理改口、整理语句。录音不会上传。请求失败时直接输入原文。")
            }
            Section("效果") {
                Picker("整理程度", selection: $state.settings.polishStyle) {
                    Text("轻度：尽量保留原话").tag(PolishStyle.light)
                    Text("标准：通顺简洁").tag(PolishStyle.tidy)
                    Text("正式：书面语").tag(PolishStyle.formal)
                }
                Picker("翻译", selection: $state.settings.translateTo) {
                    Text("不翻译").tag("")
                    ForEach(["英文", "简体中文", "日文"], id: \.self) { Text("翻译成\($0)").tag($0) }
                }
                Toggle("把当前应用的名称告诉 AI，以便调整语气", isOn: $state.settings.sendAppName)
            }
            Section("接口") {
                HStack {
                    SecureField("API Key", text: $key, prompt: Text(saved ? "已保存，输入新的可替换" : "sk-…"))
                    Button("保存") { save(key.trimmingCharacters(in: .whitespacesAndNewlines)) }.disabled(key.isEmpty)
                    if saved { Button("删除") { save("") } }
                }
                TextField("地址", text: $state.settings.baseURL)
                TextField("模型", text: $state.settings.llmModel)
                UsageRow(usage: state.usage)
            }
            Section("试一试") {
                TextField("原话", text: $sample, axis: .vertical)
                HStack {
                    Button("测试") { test() }.disabled(testing || !saved || sample.isEmpty)
                    if testing { ProgressView().controlSize(.small) }
                    if let result { Text(result).font(.callout).textSelection(.enabled) }
                }
            }
            PromptSection(state: state)
        }
        .formStyle(.grouped)
        .onAppear { saved = APIKeyStore.read() != nil }
    }

    private func save(_ value: String) {
        guard APIKeyStore.write(value) else {
            state.problem = "API Key 没有保存到钥匙串"
            return
        }
        key = ""
        result = nil
        saved = !value.isEmpty
    }

    private func test() {
        testing = true
        result = nil
        Task {
            let start = Date()
            do {
                let text = try await state.polisher().polish(PolishRequest(
                    transcript: sample, style: state.settings.polishStyle, vocabulary: state.settings.promptVocabulary,
                    translateTo: state.settings.translateTo.isEmpty ? nil : state.settings.translateTo,
                    rules: state.settings.polishRules))
                result = "\(text)（\(String(format: "%.1f", Date().timeIntervalSince(start))) 秒）"
            } catch { result = "失败：\(error.localizedDescription)" }
            testing = false
        }
    }
}

struct UsageRow: View {
    let usage: UsageLog

    private func yuan(_ v: Double) -> String { String(format: v < 1 ? "¥%.3f" : "¥%.2f", v) }

    var body: some View {
        let month = usage.month(), today = usage.day()
        LabeledContent("本月花费（估算）") {
            HStack {
                Text(yuan(month.cost))
                Link("官方账单", destination: URL(string: "https://platform.deepseek.com/usage")!)
            }
        }
        Note("今天 \(yuan(today.cost)) · 本月 \(month.requests) 次请求"
             + (month.cacheRate.map { String(format: " · 缓存命中 %.0f%%", $0 * 100) } ?? "")
             + "。只统计本应用使用 deepseek-flash 的花费，按 2026 年 12 月的价格计算，以官方账单为准。")
    }
}

/// Folded by default: most people never need it.
struct PromptSection: View {
    @Bindable var state: AppState
    @State var expanded = false
    @State private var pending: PromptChoice?
    @State private var naming = false
    @State private var name = ""
    /// The version being edited, offered as the name when saving.
    @State private var base: String?

    private var choice: PromptChoice { state.settings.promptChoice }

    private func label(_ c: PromptChoice) -> String {
        switch c {
        case .builtIn: "内置"
        case .saved(let name): name
        case .unsaved: "有未保存的修改"
        }
    }

    private func use(_ c: PromptChoice) {
        state.settings.usePrompt(c)
        if case .saved(let name) = c { base = name } else { base = nil }
    }

    private var selection: Binding<PromptChoice> {
        Binding(get: { choice }, set: { new in
            guard new != choice else { return }
            if choice == .unsaved { pending = new } else { use(new) }
        })
    }

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $expanded) {
                Picker("版本", selection: selection) {
                    Text("内置").tag(PromptChoice.builtIn)
                    ForEach(state.settings.savedPrompts, id: \.name) { Text($0.name).tag(PromptChoice.saved($0.name)) }
                    if choice == .unsaved { Text(label(.unsaved)).tag(PromptChoice.unsaved) }
                }
                TextEditor(text: $state.settings.promptText).font(.callout).frame(height: 260)
                HStack {
                    Button("保存版本…") {
                        let used = Set(state.settings.savedPrompts.map(\.name))
                        name = base ?? (1...).lazy.map { "我的版本 \($0)" }.first { !used.contains($0) }!
                        naming = true
                    }.disabled(choice != .unsaved)
                    if case .saved(let current) = choice {
                        Button("删除这个版本") { base = nil; state.settings.deletePrompt(current) }
                    }
                    Spacer()
                    Button("恢复内置") { selection.wrappedValue = .builtIn }.disabled(state.settings.polishRules == nil)
                }
                Note("改完下一次听写就生效，可以先在上面“试一试”。内置版本会随应用更新，你保存的版本不会被改动。整理程度、翻译和常用词会自动接在后面，不用写进来。")
            } label: {
                LabeledContent("提示词", value: label(choice))
            }
        }
        .onAppear { if case .saved(let name) = choice { base = name } }
        .alert("保存提示词版本", isPresented: $naming) {
            TextField("名称", text: $name)
            Button("保存") {
                state.settings.savePrompt(as: name)
                if case .saved(let name) = choice { base = name }
            }.disabled(name.allSatisfy(\.isWhitespace))
            Button("取消", role: .cancel) {}
        } message: { Text("和已有版本同名时，会替换那个版本。") }
        .confirmationDialog("当前的修改还没有保存", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            presenting: pending) { new in
            Button("放弃修改并切换", role: .destructive) { use(new) }
        } message: { _ in Text("切换后，这些修改无法找回。") }
    }
}

struct DictionaryTab: View {
    @Bindable var state: AppState
    @State private var text = ""
    @State private var searchResult: String?

    private func search() {
        searchResult = nil
        Task {
            do {
                let n = try await state.findTerms()
                searchResult = n == 0 ? "没有找到新词" : "新增 \(n) 个"
            } catch { searchResult = "失败：\(error.localizedDescription)" }
        }
    }

    private var learned: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("自动从历史记录里学习常用词", isOn: $state.settings.learnTerms)
                Spacer()
                if state.findingTerms { ProgressView().controlSize(.small) }
                if let searchResult { Note(searchResult) }
                Button("现在学习", action: search).disabled(state.findingTerms || state.history.entries.isEmpty)
            }
            if !state.settings.learned.isEmpty {
                List(state.settings.learned, id: \.self) { item in
                    HStack {
                        Text(item.term)
                        if let heard = item.heard { Note("曾被听成“\(heard)”") }
                        Spacer()
                        Button { state.settings.block(item) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).help("删除，以后不再自动加入")
                    }
                }
                .frame(height: 150)
            }
            HStack {
                Note("学到的词会直接生效，不合适的删掉即可，以后不会再加入。每听写 20 次，会把最近的历史文字发给 AI 接口学习一次。")
                if !state.settings.blockedTerms.isEmpty {
                    Spacer()
                    Button("清空黑名单（\(state.settings.blockedTerms.count)）") { state.settings.blockedTerms = [] }
                        .help("删除过的词以后可以再被学到")
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            learned
            Divider()
            Note("每行一个常用词，例如人名、产品名、术语。总是听错的词可以写成“听到的 -> 想要的”，例如：迪普西克 -> DeepSeek")
            TextEditor(text: $text)
                .font(.body.monospaced())
                .border(Color.secondary.opacity(0.3))
                .onChange(of: text) { _, new in
                    let parsed = PersonalDictionary(text: new)
                    if parsed != state.settings.dictionary { state.settings.dictionary = parsed }
                }
            Toggle("同时使用内置的编程常用词（PR、merge、deploy 等）", isOn: $state.settings.techTerms)
            Note("\(state.settings.dictionary.terms.count) 个常用词，\(state.settings.dictionary.rules.count) 条替换规则，自动保存")
        }
        .padding()
        .onAppear { text = state.settings.dictionary.text }
    }
}

struct HistoryTab: View {
    @Bindable var state: AppState
    @State private var query = ""
    @State private var confirmClear = false
    @State private var selected: Set<UUID> = []
    @State private var copied = false
    private static let recent = 20

    private var shown: [HistoryEntry] {
        query.isEmpty ? state.history.entries : state.history.entries.filter {
            $0.text.localizedCaseInsensitiveContains(query) || $0.raw.localizedCaseInsensitiveContains(query)
        }
    }

    private var chosen: [HistoryEntry] { shown.filter { selected.contains($0.id) } }

    private func copyReport() {
        TextInserter.copy(HistoryEntry.report(chosen.isEmpty ? Array(shown.prefix(Self.recent)) : chosen))
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                TextField("搜索", text: $query).textFieldStyle(.roundedBorder)
                Toggle("保存历史", isOn: $state.settings.keepHistory)
                Button("清空…") { confirmClear = true }.disabled(state.history.entries.isEmpty)
            }
            if !shown.isEmpty {
                HStack {
                    Button(chosen.isEmpty ? "复制最近 \(min(Self.recent, shown.count)) 条" : "复制所选 \(chosen.count) 条") { copyReport() }
                    if !chosen.isEmpty { Button("取消选择") { selected = [] } }
                    Note(copied ? "已复制" : "包含原文、结果和用时，方便反馈问题")
                }
            }
            if shown.isEmpty {
                ContentUnavailableView(query.isEmpty ? "还没有记录" : "没有匹配的记录", systemImage: "text.bubble")
            } else {
                List(shown) { entry in
                    HStack(alignment: .top) {
                        Toggle("选择", isOn: Binding(
                            get: { selected.contains(entry.id) },
                            set: { on in
                                copied = false
                                if on { selected.insert(entry.id) } else { selected.remove(entry.id) }
                            })).toggleStyle(.checkbox).labelsHidden()
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.text).textSelection(.enabled)
                            if entry.raw != entry.text { Note("原文：" + entry.raw) }
                            Text(entry.detail)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { TextInserter.copy(entry.text) } label: { Image(systemName: "doc.on.doc") }
                            .help("只复制结果")
                        Button { state.deleteHistory(entry.id) } label: { Image(systemName: "trash") }
                            .help("删除")
                    }
                    .buttonStyle(.borderless)
                }
            }
            Note("只保存文字，不保存录音，\(state.settings.historyDays) 天后自动删除。")
        }
        .padding()
        .confirmationDialog("清空全部历史记录？", isPresented: $confirmClear) {
            Button("清空", role: .destructive) { state.clearHistory() }
        } message: { Text("清空后无法恢复。") }
    }
}
