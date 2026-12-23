import Foundation
import Testing
@testable import OpenTypelessCore

@Suite struct HotkeyTests {
    func run(_ events: [HotkeyStateMachine.Event]) -> [HotkeyStateMachine.Command] {
        var m = HotkeyStateMachine()
        return events.compactMap { m.handle($0) }
    }

    @Test func holdToTalk() { #expect(run([.triggerDown(0), .triggerUp(2)]) == [.start, .finish]) }
    @Test func tapForHandsFree() {
        #expect(run([.triggerDown(0), .triggerUp(0.1), .otherKeyDown, .triggerDown(5), .triggerUp(5.1)]) == [.start, .finish])
    }
    @Test func comboCancels() {
        #expect(run([.triggerDown(0), .otherKeyDown, .otherKeyDown, .triggerUp(1), .triggerDown(2), .triggerUp(4)])
            == [.start, .cancel, .start, .finish])
    }
    @Test func escape() {
        #expect(run([.triggerDown(0), .triggerUp(0.1), .escape, .escape]) == [.start, .cancel])
        #expect(run([.triggerDown(0), .escape, .triggerUp(1)]) == [.start, .cancel])
    }
    @Test func appReset() {
        #expect(run([.triggerDown(0), .reset, .triggerUp(9), .triggerDown(10)]) == [.start, .start])
        #expect(run([.startedExternally, .triggerDown(3), .triggerUp(3.1)]) == [.finish])
    }
}

@Suite struct TextTests {
    @Test(arguments: [
        ("嗯，我觉得可以。", "我觉得可以。"),
        ("我觉得，呃，可以", "我觉得，可以"),
        ("Um, I think uh it works", "I think it works"),
        ("The umbrella is here, err on the side of caution", "The umbrella is here, err on the side of caution"),
        ("今天 天气 不错", "今天天气不错"),
        ("用 Python 写", "用 Python 写"),
        ("<|zh|><|NEUTRAL|>你好", "你好"),
        ("额外的费用", "额外的费用"),
        ("他说：额度不够", "他说：额度不够"),
        ("额，这个可以", "这个可以"),
        ("嗯嗯我知道了", "我知道了"),
        ("阿姨来了，啊，好的", "阿姨来了，好的"),
        ("嗯。", ""),
        ("第一行\n第二行", "第一行\n第二行"),
    ]) func clean(input: String, expected: String) { #expect(TextCleaner.clean(input) == expected) }

    @Test func keepsFillersWhenAsked() { #expect(TextCleaner.clean("嗯，好", removeFillers: false) == "嗯，好") }
    @Test func simplified() {
        #expect(TextCleaner.simplified("開放時間：早上九點，OK。") == "开放时间：早上九点，OK。")
        #expect(TextCleaner.simplified("東京へ行く") == "東京へ行く")
    }
    @Test func join() {
        #expect(TextCleaner.join(["你好。", "", "世界"]) == "你好。世界")
        #expect(TextCleaner.join(["Hello there.", "How are you"]) == "Hello there. How are you")
    }
    @Test func dictionary() {
        let d = PersonalDictionary(text: "DeepSeek\n\n迪普西克 -> DeepSeek\n吉特哈布→GitHub\nDeepSeek\nC++\n bad -> ")
        #expect(d.terms == ["DeepSeek", "C++"])
        #expect(d.vocabulary == ["DeepSeek", "C++", "GitHub"])
        #expect(d.apply(to: "用deepseek和迪普西克，传到吉特哈布") == "用DeepSeek和DeepSeek，传到GitHub")
        #expect(PersonalDictionary(terms: ["Go"]).apply(to: "go to google") == "Go to google")
        #expect(PersonalDictionary(rules: [.init(heard: "价格", written: "$1")]).apply(to: "价格") == "$1")
        #expect(PersonalDictionary(text: d.text) == d)
    }
}

@Suite struct AudioTests {
    func tone(_ s: Double, _ a: Float = 0.2) -> [Float] { (0..<Int(s * 16000)).map { a * sin(Float($0) * 0.08) } }
    func quiet(_ s: Double) -> [Float] { tone(s, 0.0005) }

    func split(_ x: [Float]) -> [[Float]] {
        var s = AudioSegmenter(); var out: [[Float]] = []
        for i in stride(from: 0, to: x.count, by: 1600) { out += s.append(Array(x[i..<min(i + 1600, x.count)])) }
        return out + [s.finish()]
    }

    @Test func shortStaysWhole() { #expect(split(tone(5)).count == 1) }
    @Test func cutsAtPause() {
        let parts = split(tone(10) + quiet(0.8) + tone(5))
        #expect(parts.count == 2)
        #expect(abs(Double(parts[0].count) / 16000 - 10.3) < 0.4)
    }
    @Test func shortPauseOnlyCutsLater() {
        #expect(split(tone(8) + quiet(0.45) + tone(3)).count == 1)
        #expect(split(tone(14) + quiet(0.45) + tone(3)).count == 2)
    }
    @Test func faintTailIsDropped() {
        let faint = split(tone(8) + quiet(1) + tone(0.2, 0.02) + quiet(0.2))
        #expect(faint.count == 2 && faint[1].isEmpty)
        let clicks = (0..<12).flatMap { _ in tone(0.04) + quiet(0.16) }
        #expect(split(tone(8) + quiet(1) + clicks)[1].isEmpty)
        #expect(!split(tone(8) + quiet(1) + tone(0.3))[1].isEmpty)
    }
    @Test func forcedCutLosesNothing() {
        let x = tone(70), parts = split(x)
        #expect(parts.count >= 3)
        #expect(parts.allSatisfy { $0.count <= 24 * 16000 + 1600 })
        #expect(parts.flatMap { $0 } == x)
    }
    @Test func speechGate() {
        #expect(!AudioLevel.hasSpeech(quiet(3)))
        #expect(!AudioLevel.hasSpeech([]))
        #expect(AudioLevel.hasSpeech(quiet(1) + tone(0.4)))
    }
}

@Suite struct PolisherTests {
    let p = Polisher(baseURL: "https://api.deepseek.com/", model: "deepseek-flash", apiKey: "k")
    func reply(_ text: String, finish: String = "stop") throws -> Data {
        try JSONSerialization.data(withJSONObject:
            ["choices": [["message": ["content": text], "finish_reason": finish]]])
    }

    @Test func request() throws {
        let r = try p.urlRequest(for: .init(transcript: "你好", style: .tidy, vocabulary: ["Kubernetes"]))
        #expect(r.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer k")
        let body = try #require(try JSONSerialization.jsonObject(with: r.httpBody!) as? [String: Any])
        #expect(body["model"] as? String == "deepseek-flash")
        #expect((body["thinking"] as? [String: String])?["type"] == "disabled")
        #expect(String(data: r.httpBody!, encoding: .utf8)!.contains("Kubernetes"))
    }
    @Test func ownRules() {
        let standard = Polisher.systemPrompt(for: .init(transcript: "a", style: .light, vocabulary: ["Kubernetes"]))
        #expect(standard.hasPrefix(Polisher.defaultRules) && standard.contains("不要翻译"))
        #expect(Polisher.systemPrompt(for: .init(transcript: "a", style: .light, vocabulary: ["Kubernetes"], rules: " \n")) == standard)
        let own = Polisher.systemPrompt(for: .init(transcript: "a", style: .light, vocabulary: ["Kubernetes"], translateTo: "英文", rules: "我的规则"))
        #expect(own.hasPrefix("我的规则\n整理后翻译成英文") && own.contains("Kubernetes") && !own.contains("改口"))
    }
    @Test func refusesPlainHTTP() {
        let bad = Polisher(baseURL: "http://example.com", model: "m", apiKey: "k")
        #expect(throws: PolishError.badURL) { try bad.urlRequest(for: .init(transcript: "a", style: .light)) }
        let noKey = Polisher(baseURL: "https://a.com", model: "m", apiKey: "")
        #expect(throws: PolishError.missingKey) { try noKey.urlRequest(for: .init(transcript: "a", style: .light)) }
    }
    @Test func parsing() throws {
        let r = PolishRequest(transcript: "怎么做蛋糕", style: .tidy)
        #expect(try Polisher.parse(status: 200, data: reply("<transcript>怎么做蛋糕？</transcript>"), request: r) == "怎么做蛋糕？")
        let long = try reply(String(repeating: "首先准备面粉。", count: 30))
        #expect(throws: PolishError.self) { try Polisher.parse(status: 200, data: long, request: r) }
        let cut = try reply("怎么", finish: "length")
        #expect(throws: PolishError.self) { try Polisher.parse(status: 200, data: cut, request: r) }
        #expect(throws: PolishError.unauthorized) { try Polisher.parse(status: 401, data: Data(), request: r) }
        #expect(throws: PolishError.noBalance) { try Polisher.parse(status: 402, data: Data(), request: r) }
        #expect(throws: PolishError.server(500, "boom")) {
            try Polisher.parse(status: 500, data: Data(#"{"error":{"message":"boom"}}"#.utf8), request: r)
        }
    }
}

@Suite struct UsageTests {
    func date(_ s: String) -> Date { try! Date(s, strategy: .iso8601) }

    @Test func tokens() {
        let deepseek = #"{"usage":{"prompt_tokens":600,"completion_tokens":40,"prompt_cache_hit_tokens":512,"prompt_cache_miss_tokens":88}}"#
        #expect(TokenUsage(reply: Data(deepseek.utf8)) == TokenUsage(cached: 512, uncached: 88, output: 40))
        let other = #"{"usage":{"prompt_tokens":600,"completion_tokens":40}}"#
        #expect(TokenUsage(reply: Data(other.utf8)) == TokenUsage(uncached: 600, output: 40))
        #expect(TokenUsage(reply: Data(#"{"error":{}}"#.utf8)) == nil)
    }
    @Test func price() throws {
        let u = TokenUsage(cached: 1_000_000, uncached: 1_000_000, output: 1_000_000), url = "https://api.deepseek.com"
        func cost(_ s: String) -> Double? { DeepSeekPrice.cost(u, baseURL: url, model: "deepseek-flash", at: date(s)) }
        #expect(abs(cost("2026-12-23T12:30:00+08:00")! - 5.02) < 1e-9)
        #expect(abs(cost("2026-12-23T09:00:00+08:00")! - 10.04) < 1e-9)
        #expect(abs(cost("2026-12-23T18:00:00+08:00")! - 5.02) < 1e-9)
        #expect(abs(cost("2026-12-26T10:00:00+08:00")! - 5.02) < 1e-9)  // Saturday
        #expect(DeepSeekPrice.cost(u, baseURL: "https://example.com", model: "deepseek-flash", at: Date()) == nil)
        #expect(DeepSeekPrice.cost(u, baseURL: url, model: "other", at: Date()) == nil)
    }
    @Test func log() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var log = UsageLog(url: url)
        let a = date("2026-12-23T04:00:00Z"), b = date("2026-12-20T04:00:00Z"), old = date("2026-11-20T04:00:00Z")
        for d in [a, a, b, old] { try log.add(TokenUsage(cached: 75, uncached: 25, output: 1), cost: 0.5, at: d) }
        log = UsageLog(url: url)
        #expect(log.day(a).requests == 2 && log.month(a).requests == 3 && log.month(a).cost == 1.5)
        #expect(log.month(a).cacheRate == 0.75 && log.day(date("2025-01-01T04:00:00Z")).cacheRate == nil)
    }
    @Test func newWordsKeepTheCachedBeginning() {
        var s = Settings()
        s.dictionary.terms = ["张三"]
        s.learn([LearnedTerm(term: "甲")])
        func prompt() -> String { Polisher.systemPrompt(for: .init(transcript: "x", style: .tidy, vocabulary: s.promptVocabulary)) }
        let before = prompt()
        s.learn([LearnedTerm(term: "乙")])
        #expect(prompt() == before + "、乙")
        #expect(Set(s.promptVocabulary) == Set(s.vocabulary))
    }
}

@Suite struct UpdateTests {
    func release(_ tag: String) -> Release? { Release(reply: Data(#"{"tag_name":"\#(tag)","html_url":"https://example.com"}"#.utf8)) }

    @Test func comparesVersions() throws {
        let new = try #require(release("v0.10.0"))
        #expect(new.page.absoluteString == "https://github.com/zyj0704033/OpenTypeless/releases/tag/v0.10.0")
        #expect(new.isNewer(than: "0.9.9") && !new.isNewer(than: "0.10.0") && !new.isNewer(than: "1.0.0"))
        #expect(!new.isNewer(than: "garbage"))
        for bad in ["nightly", "v1", "v1.2.3-beta", "v1..2", "v-1.0.0", "v1.0.0/../x"] { #expect(release(bad) == nil) }
    }
}

@Suite struct TermFinderTests {
    let entries = [("把 PR 帽子一下", "把 PR merge 一下"), ("张小凡说可以", "张小凡说可以。"), ("问问张小凡", "问问张小凡。"), ("用了一次 Foo", "用了一次 Foo。")]
        .map { HistoryEntry(raw: $0.0, text: $0.1, app: nil, seconds: 1) }

    @Test func keepsOnlySupportedTerms() {
        let reply = """
        ```json
        {"terms":[{"term":"merge","heard":"帽子"},{"term":"张小凡"},{"term":"Foo"},{"term":"凭空编的"},{"term":"pr"},{"term":"张小凡"},{"term":"问问","heard":"没出现过"}]}
        ```
        """
        #expect(TermFinder.parse(reply, entries: entries, exclude: ["PR"])
            == [LearnedTerm(term: "merge", heard: "帽子"), LearnedTerm(term: "张小凡")])
        #expect(TermFinder.parse("抱歉", entries: entries, exclude: []).isEmpty)
    }
    @Test func promptStaysSmall() {
        let many = (0..<500).map { _ in HistoryEntry(raw: String(repeating: "长", count: 900), text: "x", app: nil, seconds: 1) }
        #expect(TermFinder.prompt(for: many).count < 13_000)
    }
}

@Suite struct StorageTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func settings() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("settings.json")
        var s = Settings(); s.trigger = .rightOption; s.dictionary.terms = ["A"]; s.polishRules = "我的规则"
        s.lastTermSearch = Date(timeIntervalSince1970: 1_000_000); s.learned = [LearnedTerm(term: "B", heard: "C")]
        try s.save(to: url)
        #expect(Settings.load(from: url) == s)
        try Data(#"{"trigger":"unknown","llmModel":"x"}"#.utf8).write(to: url)
        let partial = Settings.load(from: url)
        #expect(partial.trigger == .fn && partial.llmModel == "x")
        try Data("garbage".utf8).write(to: url)
        #expect(Settings.load(from: url) == Settings())
        #expect(try String(contentsOf: url.appendingPathExtension("broken"), encoding: .utf8) == "garbage")
    }
    @Test func promptVersions() throws {
        var s = Settings()
        #expect(s.promptChoice == .builtIn && s.promptText == Polisher.defaultRules)
        s.savePrompt(as: "x")
        #expect(s.savedPrompts.isEmpty)
        s.promptText = "一"
        #expect(s.promptChoice == .unsaved)
        s.savePrompt(as: " 甲 ")
        #expect(s.promptChoice == .saved("甲"))
        s.promptText = "二"; s.savePrompt(as: "乙")
        s.usePrompt(.builtIn)
        #expect(s.polishRules == nil)
        s.usePrompt(.saved("甲"))
        #expect(s.promptText == "一")
        s.promptText = "三"; s.savePrompt(as: "甲")
        #expect(s.savedPrompts == [SavedPrompt(name: "甲", text: "三"), SavedPrompt(name: "乙", text: "二")])
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)) == s)
        s.deletePrompt("甲")
        #expect(s.promptChoice == .unsaved && s.promptText == "三")
        s.promptText = " "
        #expect(s.promptChoice == .builtIn)
    }
    @Test func vocabulary() {
        var s = Settings()
        s.dictionary.terms = ["Merge", "张三"]
        #expect(s.vocabulary.prefix(2) == ["Merge", "张三"])
        #expect(!s.vocabulary.contains("merge") && s.vocabulary.contains("PR"))
        #expect(s.vocabulary.count <= 60)
        s.techTerms = false
        #expect(s.vocabulary == ["Merge", "张三"])

        let wrong = LearnedTerm(term: "李四", heard: "里斯")
        s.learn([wrong, LearnedTerm(term: "Foo")])
        #expect(s.vocabulary == ["Merge", "张三", "李四", "Foo"])
        s.block(wrong)
        #expect(s.vocabulary == ["Merge", "张三", "Foo"] && s.blockedTerms == ["李四"])
        s.learn((0..<80).map { LearnedTerm(term: "t\($0)") })
        #expect(s.learned.count == Settings.learnedLimit && s.learned[0].term == "t0")
    }
    @Test func report() {
        let text = HistoryEntry.report([
            .init(raw: "嗯你好", text: "你好。", app: "微信", seconds: 3, model: .qwen3, recognizeSeconds: 1, polishSeconds: 0.5),
            .init(raw: "好", text: "好", app: nil, seconds: 1),
        ])
        #expect(text.hasPrefix("1. 原文：嗯你好\n   结果：你好。\n"))
        #expect(text.contains("微信 · 说了 3 秒 · Qwen3-ASR 0.6B 识别 1.0 秒 · 润色 0.5 秒\n\n2. 原文：好\n   结果：（同原文）"))
    }
    @Test func history() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("h.json")
        var h = History(url: url)
        try h.add(.init(date: Date(timeIntervalSinceNow: -86400 * 40), raw: "old", text: "old", app: nil, seconds: 1), keepDays: 90)
        try h.add(.init(raw: "new", text: "new", app: nil, seconds: 1), keepDays: 30)
        #expect(History(url: url).entries.map(\.text) == ["new"])
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)
        // Entries written by 0.1.x have no timing fields.
        try Data(#"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","date":0,"raw":"a","text":"b","seconds":1}]"#.utf8).write(to: url)
        #expect(History(url: url).entries.map(\.text) == ["b"])
        try h.clear()
        #expect(History(url: url).entries.isEmpty)
    }
}
