import Foundation
import AVFoundation
import Speech
import SwiftUI

enum HistoryLocation {
    // One app, one data folder. Imported packs live next to the history.
    static let folder = "Habla"
    static let relativePath = folder + "/History.v2.json"
}

struct Conversation: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var backend: Backend
    var locale: String
    // Language code of the recognised speech. Missing only in schema 1 files.
    var lang: String?
    var media: Bool? = nil
    private(set) var studyPhrase:Bool?
    var attribution:[Int:Int]?
    var reviews: [Int:SpeechReview]?
    private(set) var lines: [String]
    // Derived presentation only. Keep the unmodified transcript on disk.
    private(set) var captions: [String] = []
    private(set) var sentences: [CaptionSplitter.Sentence] = []
    // Captions that start a new bubble on the live screen. Not saved.
    var turns: Set<Int> = []
    // Captions said right after the previous one, and those whose speaker the
    // person chose by hand. Live screen only, not saved.
    var near: Set<Int> = []
    var named: Set<Int> = []
    enum CodingKeys: String, CodingKey { case id, date, backend, locale, lang, lines, media, reviews, studyPhrase, attribution }
    var language: String { lang ?? "es" }

    init(backend:Backend,locale:String,lines:[String] = [],lang:String = "es") {
        self.backend = backend
        self.locale = locale
        self.lines = lines
        self.lang = lang
        for line in lines { wrap(line) }
    }
    // A transferred exercise is a single verified example, even if its
    // length exceeds the line wrapping limit of the live transcript.
    init(studyPhrase text:String,lang:String = "es") {
        self.init(backend:.tiny,locale:lang,lines:[text],lang:lang)
        studyPhrase = true
        captions = lines
        sentences = []
    }
    init(from decoder:Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        self.init(backend:try c.decode(Backend.self,forKey:.backend),
                  locale:try c.decode(String.self,forKey:.locale),
                  lines:try c.decode([String].self,forKey:.lines))
        lang = try c.decodeIfPresent(String.self,forKey:.lang)
        media = try c.decodeIfPresent(Bool.self,forKey:.media)
        studyPhrase = try c.decodeIfPresent(Bool.self,forKey:.studyPhrase)
        if studyPhrase == true { captions = lines; sentences = [] }
        if media != true { attribution=try c.decodeIfPresent([Int:Int].self,forKey:.attribution)?.mapValues{$0 == -2 ? -1 : $0} }
        if media != true { reviews = try c.decodeIfPresent([Int:SpeechReview].self,forKey:.reviews) }
        id = try c.decode(UUID.self,forKey:.id)
        date = try c.decode(Date.self,forKey:.date)
    }
    func voiceHint(_ i:Int)->String {
        guard let n=attribution?[i],n>=0 else{return "Указать автора"}
        return n==0 ? "Возможно, я · проверить" : n==6 ? "Собеседник · проверить" : "Собеседник \(n) · проверить"
    }
    mutating func append(_ line:String, joins:Bool = false) {
        if !joins { turns.insert(captions.count) }
        lines.append(line)
        wrap(line)
    }
    private mutating func wrap(_ line:String) {
        let parts = CaptionSplitter.split(line)
        captions.append(contentsOf:parts)
        sentences.append(contentsOf:CaptionSplitter.sentences(parts))
    }
}

struct Entry: Identifiable, Codable, Equatable {
    // Unique within one language. The personal dictionary is keyed by language and id.
    var id: String { language + ":" + word.lowercased() }
    let word, lemma, meaning: String
    var customMeaning: String? = nil
    var definition: String { customMeaning ?? meaning }
    var study: Practice? = nil
    var example: String
    var source: UUID?
    var favorite = false
    var hits = 0
    // Missing only in schema 1 files.
    var lang: String? = nil
    var language: String { lang ?? "es" }
    func same(_ other: Entry) -> Bool { id == other.id && language == other.language }
}

struct Archive: Codable {
    var chats: [Conversation] = []
    var words: [Entry] = []
    // Schema found on disk. Larger than `schema` means a newer app wrote it.
    var loadedSchema = Archive.schema
    var lastLegacyImport: Date?

    static let schema = 2
    // Each step upgrades the previous schema in place. Append, never edit old steps.
    // A future step that renames fields should decode its own legacy type.
    static let migrations: [Int:(inout Archive) -> Void] = [
        1: { archive in
            for i in archive.chats.indices where archive.chats[i].lang == nil { archive.chats[i].lang = "es" }
            for i in archive.words.indices where archive.words[i].lang == nil { archive.words[i].lang = "es" }
        }
    ]
    enum CodingKeys: String, CodingKey { case schema, chats, words, lastLegacyImport }
    init(chats:[Conversation] = [],words:[Entry] = []) {
        self.chats = chats
        self.words = words
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let found = c.contains(.schema) ? try c.decode(Int.self, forKey: .schema) : 1
        guard found >= 1 else {
            throw DecodingError.dataCorruptedError(forKey:.schema,in:c,debugDescription:"Некорректная версия истории.")
        }
        chats = try c.decode([Conversation].self, forKey: .chats)
        words = try c.decode([Entry].self, forKey: .words)
        lastLegacyImport = try c.decodeIfPresent(Date.self,forKey:.lastLegacyImport)
        loadedSchema = found
        var step = found
        while step < Self.schema {
            Self.migrations[step]?(&self)
            step += 1
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(lastLegacyImport,forKey:.lastLegacyImport)
        try c.encode(Self.schema, forKey: .schema)
        try c.encode(chats, forKey: .chats)
        try c.encode(words, forKey: .words)
    }
    func words(in language: String) -> [Entry] { words.filter { $0.language == language } }
    mutating func remove(_ id: UUID, examples: Bool) {
        chats.removeAll { $0.id == id }
        for i in words.indices where words[i].source == id {
            words[i].source = nil
            if examples { words[i].example = "" }
        }
    }
    // Retention removes transcripts and their reviews. Words stay, optionally without quotes.
    // Confirmed study phrases are exercises, not conversation history.
    func expired(before cutoff: Date, keep: UUID?) -> [UUID] {
        chats.filter { $0.date < cutoff && $0.id != keep && $0.studyPhrase != true }.map(\.id)
    }
    @discardableResult
    mutating func purge(before cutoff: Date, examples: Bool, keep: UUID?) -> Int {
        let old = expired(before: cutoff, keep: keep)
        // Keep only explicitly reviewed speech and its schedule, never the raw caption.
        let expiredIDs = Set(old)
        var exercises = [Conversation]()
        for chat in chats where expiredIDs.contains(chat.id) {
            for index in chat.reviews?.keys.sorted() ?? [] {
                guard let item = chat.review(index), item.speaker == .me,
                      let text = item.spoken, let lesson = item.lesson else { continue }
                var phrase = Conversation(studyPhrase:text,lang:chat.language)
                phrase.mark(0,speaker:.me,spoken:text,lesson:lesson)
                phrase.reviews?[0]?.completed = item.completed
                phrase.reviews?[0]?.due = item.due
                phrase.reviews?[0]?.attempts = item.attempts
                exercises.append(phrase)
            }
        }
        for id in old { remove(id, examples: examples) }
        chats += exercises
        return old.count
    }
    mutating func recordLookup(_ entries: [Entry]) {
        // The final item is the word. Suggested phrases are saved only with a star.
        guard let tapped = entries.last, !tapped.meaning.isEmpty else { return }
        record(tapped,star:false)
    }
    mutating func record(_ selection: Entry, star: Bool) {
        var entry = selection
        if entry.lang == nil { entry.lang = entry.language }
        if let idx = words.firstIndex(where: { $0.same(entry) }) {
            let old = words.remove(at: idx)
            entry.study = old.study
            // A meaning typed by the person or brought from the phone has no source:
            // a tap must not replace it with the built-in one.
            let own = old.source == nil && old.example.isEmpty && !old.meaning.isEmpty && old.meaning != entry.meaning
            entry.customMeaning = old.customMeaning ?? (own ? old.meaning : nil)
            entry.favorite = old.favorite
            entry.hits = old.hits
        }
        if star { entry.favorite.toggle() } else { entry.hits += 1 }
        words.insert(entry, at: 0)
    }
}

// Reading and migrating History.json. A backup of the original bytes is kept
// before the first migration. Data from a newer app is opened read only.
enum HistoryStore {
    struct Loaded {
        var archive = Archive()
        var readOnly = false
        var migrated = false
        var backup: URL?
    }
    enum Failure: LocalizedError {
        case newer
        var errorDescription: String? { "Данные созданы более новой версией Habla. Обнови приложение. История открыта только для чтения." }
    }
    private struct Peek: Decodable { let schema: Int? }
    static func backupURL(_ file: URL, schema: Int) -> URL {
        file.deletingLastPathComponent().appendingPathComponent("History.v\(schema).backup.json")
    }
    static func load(_ file: URL) throws -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else { return Loaded() }
        let data = try Data(contentsOf: file)
        let schema = (try JSONDecoder().decode(Peek.self, from: data)).schema ?? 1
        if schema > Archive.schema {
            var result = Loaded(readOnly: true)
            if let archive = try? JSONDecoder().decode(Archive.self, from: data) { result.archive = archive }
            return result
        }
        var result = Loaded(archive: try JSONDecoder().decode(Archive.self, from: data))
        if schema < Archive.schema {
            let backup = backupURL(file, schema: schema)
            if (try? Data(contentsOf:backup)) != data {
                try data.write(to: backup, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
            result.migrated = true
            result.backup = backup
        }
        return result
    }
    static func write(_ archive: Archive, to file: URL) throws {
        let data = try JSONEncoder().encode(archive)
        #if os(iOS)
        try data.write(to:file,options:[.atomic,.completeFileProtection])
        #else
        try data.write(to:file,options:.atomic)
        #endif
    }
}

enum Retention: String, CaseIterable {
    case session = "До закрытия", week = "7 дней", month = "30 дней", forever = "Бессрочно"
    func cutoff(_ now: Date) -> Date? {
        switch self {
        case .session: return .distantFuture
        case .week: return now.addingTimeInterval(-7*86400)
        case .month: return now.addingTimeInterval(-30*86400)
        case .forever: return nil
        }
    }
}

struct Transcript {
    var drafts: [(CMTimeRange?,String)] = []
    private var tinyDraft:[TimedWord] = []
    private var tinyEnd:Double = -.infinity
    private var latestEnd:CMTime?
    private var appleRuns:[TimedWord] = []
    private(set) var withdrawn = false
    var preview: String { drafts.map { $0.1 }.joined(separator: " ") }
    private static func runText(_ runs:[TimedWord]) -> String {
        runs.map { $0.text.trimmingCharacters(in:.whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator:" ")
    }
    mutating func accept(_ update: Update) -> String? {
        var text = update.text.trimmingCharacters(in:.whitespacesAndNewlines)
        if let words = update.tinyWords {
            // Use the same boundary for an existing draft and its next revision.
            // A spoken repetition at a later time is a different word.
            let fresh = words.drop { ($0.start + $0.end) / 2 <= tinyEnd }
            if !words.isEmpty && fresh.isEmpty { return nil }
            let wasShowingDraft = !tinyDraft.isEmpty
            // A commit can cover only the prefix of the last open + tail event.
            if update.final {
                if fresh.count != words.count { text = fresh.map(\.text).joined(separator:" ") }
                if let end = fresh.last?.end {
                    tinyEnd = max(tinyEnd,end)
                    tinyDraft.removeAll { ($0.start + $0.end) / 2 <= tinyEnd }
                }
            } else {
                tinyDraft = Array(fresh)
            }
            let suffix = tinyDraft.map(\.text).joined(separator:" ")
            drafts = suffix.isEmpty ? [] : [(nil,suffix)]
            withdrawn = !update.final && suffix.isEmpty && (withdrawn || wasShowingDraft)
            return update.final && !text.isEmpty ? text : nil
        }
        let hadPreview = !drafts.isEmpty
        var effectiveRange = update.range
        if var range = update.range {
            var runs = update.appleRuns
            if let latestEnd {
                guard range.end > latestEnd else { return nil }
                if range.start < latestEnd {
                    // A cumulative hypothesis can include an already committed prefix.
                    // Without timing evidence keep the current draft until a better update.
                    runs.removeAll { $0.start < latestEnd.seconds }
                    if runs.isEmpty && !update.final { return nil }
                    if !runs.isEmpty { text = Self.runText(runs) }
                    range = CMTimeRange(start:latestEnd,end:range.end)
                    effectiveRange = range
                }
            }
            if update.final {
                latestEnd = max(latestEnd ?? range.end,range.end)
                // An Apple final may cover only part of a longer volatile range.
                // Preserve words whose audio starts after the confirmed boundary.
                if let i = drafts.firstIndex(where:{ pair in
                    guard let r = pair.0 else { return false }
                    return r.start < range.end && r.end > range.end
                }), let previous = drafts[i].0 {
                    let tail = appleRuns.filter { $0.start >= range.end.seconds && $0.start < previous.end.seconds }
                    let suffix = Self.runText(tail)
                    if !suffix.isEmpty {
                        drafts[i] = (CMTimeRange(start:range.end,end:previous.end),suffix)
                    }
                }
                appleRuns.removeAll { $0.start < range.end.seconds }
            } else {
                appleRuns.removeAll { $0.start < range.end.seconds && $0.end > range.start.seconds }
                appleRuns.append(contentsOf:runs)
                appleRuns.sort { $0.start < $1.start }
            }
            drafts.removeAll { previous in
                guard let r = previous.0 else { return true }
                return r.start == range.start || (r.start < range.end && range.start < r.end) || (update.final && r.end <= range.end)
            }
        } else { drafts.removeAll() }
        withdrawn = !update.final && text.isEmpty && drafts.isEmpty && (hadPreview || withdrawn)
        if update.final { return text.isEmpty ? nil : text }
        if !text.isEmpty {
            drafts.append((effectiveRange,text))
            drafts.sort { ($0.0?.start.seconds ?? 0) < ($1.0?.start.seconds ?? 0) }
        }
        return nil
    }
}

enum Phase { case idle, preparing, live, finishing, paused }

final class Capture: SoundInput {
    let engine = AVAudioEngine()
    let channel = Audio.makeStream(bufferingPolicy: .bufferingOldest(64))
    var tapped = false
    func start() throws {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode:.measurement, options: [])
        try session.setActive(true)
        #endif
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 && format.channelCount > 0 else { throw Problem("Подключите микрофон") }
        let continuation = channel.continuation
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            guard buffer.frameLength > 0, let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return }
            copy.frameLength = buffer.frameLength
            let dest = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            for (i, src) in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList).enumerated() {
                if let a = dest[i].mData, let b = src.mData { memcpy(a,b,Int(src.mDataByteSize)) }
            }
            if case .dropped = continuation.yield(AnalyzerInput(buffer: copy)) {
                continuation.finish(throwing: Problem("Звук поступает слишком быстро. Начните заново."))
            }
        }
        tapped = true
        engine.prepare()
        try engine.start()
    }
    func stop() {
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        engine.stop()
        channel.continuation.finish()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        #endif
    }
}

@MainActor final class Session: ObservableObject {
    @Published private var storedArchive = Archive() {
        didSet { if storedArchive.words != oldValue.words { rebuildGlossary() } }
    }
    var archive: Archive {
        get { storedArchive }
        set {
            guard !readOnly else { return }
            storedArchive = newValue
        }
    }
    private(set) var glossary = Glossary(nil,[])
    @Published var phase = Phase.idle
    @Published var message: String?
    @Published var current: UUID?
    @Published var transcript = Transcript() { didSet { if transcript.preview.isEmpty { steady.reset() } } }
    // What the live screen shows: settled words and where a bubble begins.
    @Published private(set) var steady = SteadyText()
    @Published private(set) var turn = TurnClock()
    private var settle: Task<Void,Never>?
    @Published var finalOnly = UserDefaults.standard.bool(forKey:"finalOnly") {
        didSet { UserDefaults.standard.set(finalOnly,forKey:"finalOnly") }
    }
    @Published var backend = Backend(rawValue: UserDefaults.standard.string(forKey:"engine") ?? "") ?? .tiny {
        didSet { UserDefaults.standard.set(backend.rawValue,forKey:"engine") }
    }
    // Learned language. Changing it never opens the microphone.
    @Published private(set) var language = UserDefaults.standard.string(forKey:"language") ?? "es"
    @Published var locale = UserDefaults.standard.string(forKey:"locale") ?? "es_ES" {
        didSet { UserDefaults.standard.set(locale,forKey:Self.localeKey(language)) }
    }
    @Published var locales: [String] = []
    @Published var installed: Set<String> = []
    @Published var loading = false
    @Published var checked = false
    @Published private(set) var catalog: PackCatalog
    @Published private(set) var dictionary: Lexicon?
    @Published var retention = Retention(rawValue: UserDefaults.standard.string(forKey:"retention") ?? "") ?? .forever {
        didSet { UserDefaults.standard.set(retention.rawValue,forKey:"retention") }
    }
    // Remove dictionary quotes together with expired conversations.
    @Published var retentionExamples = UserDefaults.standard.object(forKey:"retentionExamples") as? Bool ?? true {
        didSet { UserDefaults.standard.set(retentionExamples,forKey:"retentionExamples") }
    }
    @Published private(set) var readOnly = false
    var chat: Conversation? { archive.chats.first { $0.id == current } }
    var ready: Bool { backend == .tiny ? pack.model != nil : installed.contains(locale) }
    var pack: LanguagePack {
        catalog.pack(language) ?? catalog.languages.first ?? LanguagePack(code:language,name:LanguagePack.displayName(language),native:"",features:[],appleLocales:[],model:nil,customModel:false,dictionary:nil,customDictionary:false)
    }
    var words: [Entry] { archive.words(in:language) }
    func supports(_ feature: LanguageFeature, _ code: String? = nil) -> Bool {
        catalog.pack(code ?? language)?.has(feature) == true
    }
    private var capture: (any SoundInput)?
    @Published private(set) var playerPID: Int32?
    var fromPlayer: Bool { playerPID != nil }
    private var pauseAfter = false
    private(set) var resuming = false
    private var clearDraft: Task<Void,Never>?
    private var pendingSave: Task<Void,Never>?
    private var token = UUID()
    let directory: URL
    private let file: URL
    private let persist: Bool
    private var writable = true
    var dataFolder: URL { file.deletingLastPathComponent() }
    #if VOICE_ENGINE
    var historyURL:URL {file}
    @Published var owner:[Float]?
    @Published var voiceMatching=UserDefaults.standard.bool(forKey:"voiceMatching") {
        didSet { if persist { UserDefaults.standard.set(voiceMatching,forKey:"voiceMatching") } }
    }
    var voiceQueue:VoiceQueue?
    var voiceEpoch=0
    #endif

    static func localeKey(_ language:String) -> String { language == "es" ? "locale" : "locale." + language }
    nonisolated static var defaultHistory: URL? {
        #if TEST_VOICE
        return FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"/History.v2.json")
        #else
        return FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(HistoryLocation.relativePath)
        #endif
    }
    // history nil keeps everything in memory, for previews and tests.
    init(history: URL? = Session.defaultHistory, resources: URL = Bundle.main.resourceURL!) {
        let destination = history.map { url in
            url.lastPathComponent == "History.json" ? url.deletingLastPathComponent().appendingPathComponent("History.v2.json") : url
        }
        file = destination ?? FileManager.default.temporaryDirectory.appendingPathComponent("habla-" + UUID().uuidString + "/History.v2.json")
        persist = history != nil
        directory = resources
        catalog = PackCatalog(resources:resources)
        if persist {
            do {
                var folder = file.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try folder.setResourceValues(values)
                let legacy = folder.appendingPathComponent("History.json")
                let migrating = !FileManager.default.fileExists(atPath:file.path) && FileManager.default.fileExists(atPath:legacy.path)
                let started = Date()
                let loaded = try HistoryStore.load(migrating ? legacy : file)
                archive = loaded.archive
                if loaded.readOnly {
                    writable = false
                    readOnly = true
                    message = HistoryStore.Failure.newer.errorDescription
                } else if migrating || loaded.migrated {
                    archive.lastLegacyImport = migrating ? started : nil
                    try HistoryStore.write(archive,to:file)
                    _ = try HistoryStore.load(file)
                }
                // The original remains available for rollback. Retire the temporary
                // backup only after successfully reading the new working file.
                let backup = HistoryStore.backupURL(file,schema:1)
                if writable && FileManager.default.fileExists(atPath:file.path) && FileManager.default.fileExists(atPath:backup.path) {
                    do { try FileManager.default.removeItem(at:backup) }
                    catch { message = "Не удалось удалить резервную копию v1. " + error.localizedDescription }
                }
            } catch {
                writable = false
                readOnly = true
                message = "Не удалось открыть историю. Доступ только для чтения. " + error.localizedDescription
            }
            catalog = PackCatalog(resources:resources,userRoot:dataFolder,user:UserPacks.load(dataFolder))
        } else {
            writable = false
        }
        if catalog.pack(language) == nil { language = catalog.languages.first?.code ?? "es" }
        locale = UserDefaults.standard.string(forKey:Self.localeKey(language)) ?? locale
        loadDictionary()
        if writable && applyRetention(on:Date()) > 0 { save() }
        if writable, message == nil, legacySources.contains(where:legacyChanged) {
            message = "Старая история Habla изменилась. В настройках можно повторить импорт."
        }
        #if VOICE_ENGINE
        loadOwner()
        #endif
    }
    var legacySources: [URL] {
        guard persist else { return [] }
        let parent = dataFolder.deletingLastPathComponent()
        let folders = ["Habla Voices","Habla Preview"].map { parent.appendingPathComponent($0) }
        let candidates = folders.flatMap { folder in
            ["History.json","History.v2.json"].map { folder.appendingPathComponent($0) }
        }
        return ([dataFolder.appendingPathComponent("History.json")] + candidates).filter {
            $0.path != file.path && FileManager.default.fileExists(atPath:$0.path)
        }
    }
    func legacyChanged(_ url:URL) -> Bool {
        guard url.deletingLastPathComponent().path == dataFolder.path,
              let modified = try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate else { return false }
        return modified > (archive.lastLegacyImport ?? .distantPast)
    }
    func importHistory(_ url:URL) {
        guard writable, phase == .idle, legacySources.contains(where:{ $0.path == url.path }) else { return }
        do {
            let started = Date()
            let incoming = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:url))
            guard incoming.loadedSchema <= Archive.schema else { throw HistoryStore.Failure.newer }
            var next = archive
            var remap = [UUID:UUID]()
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            for var chat in incoming.chats {
                if let old = next.chats.first(where:{ $0.id == chat.id }) {
                    let bytes = try encoder.encode(chat)
                    if try encoder.encode(old) == bytes { continue }
                    let original = chat.id
                    // A repeat import must recognise an earlier remapped copy.
                    let duplicate = try next.chats.first { candidate in
                        guard candidate.date == chat.date, candidate.lines == chat.lines else { return false }
                        var comparable = candidate
                        comparable.id = original
                        return try encoder.encode(comparable) == bytes
                    }
                    chat.id = duplicate?.id ?? UUID()
                    remap[original] = chat.id
                    if duplicate != nil { continue }
                }
                next.chats.append(chat)
            }
            next.chats.sort { $0.date > $1.date }
            var conflicts = 0
            for var word in incoming.words {
                if let source = word.source, let replacement = remap[source] { word.source = replacement }
                if let i = next.words.firstIndex(where:{ $0.same(word) }) {
                    if next.words[i] != word { conflicts += 1 }
                    next.words[i].favorite = next.words[i].favorite || word.favorite
                    next.words[i].hits = max(next.words[i].hits,word.hits)
                    if next.words[i].example.isEmpty {
                        next.words[i].example = word.example
                        next.words[i].source = word.source
                    }
                    if next.words[i].study == nil { next.words[i].study = word.study }
                    if next.words[i].customMeaning == nil { next.words[i].customMeaning = word.customMeaning }
                } else { next.words.append(word) }
            }
            if url.deletingLastPathComponent().path == dataFolder.path { next.lastLegacyImport = started }
            if retention != .session, let limit = retention.cutoff(Date()) {
                next.purge(before:limit,examples:retentionExamples,keep:nil)
            }
            try HistoryStore.write(next,to:file)
            archive = next
            message = "История импортирована. Исходный файл сохранён. Слов с различиями: \(conflicts). При конфликте оставлены текущие значения и прогресс."
        } catch { message = "Не удалось импортировать историю. " + error.localizedDescription }
    }
    private var otherGlossary: (String,Glossary)?
    func glossary(for code:String) -> Glossary {
        if code == language { return glossary }
        if let cached = otherGlossary, cached.0 == code { return cached.1 }
        let result = Glossary(catalog.lexicon(code,dialect:dialect(for:code)),archive.words(in:code))
        otherGlossary = (code,result)
        return result
    }
    func lookup(_ line:String,at index:Int,source:UUID?,code:String? = nil) -> [Entry] {
        let lang = code ?? archive.chats.first(where:{ $0.id == source })?.language ?? language
        let words = glossary(for:lang).dictionary ?? Lexicon(items:[:],from:lang)
        return words.lookup(line,at:index,source:source)
    }
    func chooseModel(_ file:String) {
        guard phase == .idle else { return }
        var user = catalog.user
        if user.preferredModels == nil { user.preferredModels = [:] }
        user.preferredModels?[language] = file.isEmpty ? nil : file
        do { try user.save(dataFolder); reloadPacks() }
        catch { message = error.localizedDescription }
    }
    private func rebuildGlossary() {
        glossary = Glossary(dictionary,archive.words(in:language))
        if let (code,previous) = otherGlossary {
            otherGlossary = (code,Glossary(previous.dictionary,archive.words(in:code)))
        }
    }
    func dialect(for code:String) -> String {
        let id = UserDefaults.standard.string(forKey:"dialect." + code) ?? ""
        return catalog.dialects(for:code).contains { $0.id == id } ? id : ""
    }
    func chooseDialect(_ id:String) {
        guard id.isEmpty || catalog.dialects(for:language).contains(where:{ $0.id == id }) else { return }
        UserDefaults.standard.set(id,forKey:"dialect." + language)
        loadDictionary()
    }
    private func loadDictionary() {
        otherGlossary = nil
        dictionary = catalog.lexicon(language,dialect:dialect(for:language))
        rebuildGlossary()
    }
    func select(language code:String) {
        guard phase == .idle, code != language, catalog.pack(code) != nil else { return }
        current = nil
        language = code
        UserDefaults.standard.set(code,forKey:"language")
        locale = UserDefaults.standard.string(forKey:Self.localeKey(code)) ?? ""
        locales = []
        checked = false
        installed = []
        loadDictionary()
        Task { await refresh() }
    }
    func reloadPacks() {
        catalog = PackCatalog(resources:directory,userRoot:dataFolder,user:UserPacks.load(dataFolder))
        if catalog.pack(language) == nil { language = catalog.languages.first?.code ?? "es" }
        loadDictionary()
    }
    func importModel(_ url:URL) async throws {
        guard persist, let vad = catalog.vad else { throw PackImport.Failure("Импорт недоступен.") }
        let root = dataFolder, packs = catalog.user
        _ = try await Task.detached(priority:.userInitiated) { try PackImport.model(url,vad:vad,root:root,packs:packs) }.value
        reloadPacks()
    }
    func importDictionary(_ url:URL) async throws {
        guard persist else { throw PackImport.Failure("Импорт недоступен.") }
        let root = dataFolder, packs = catalog.user
        _ = try await Task.detached(priority:.userInitiated) { try PackImport.dictionary(url,root:root,packs:packs) }.value
        reloadPacks()
    }
    func removeModel(_ file:String) throws {
        guard phase == .idle else { throw PackImport.Failure("Сначала останови распознавание.") }
        _ = try PackImport.remove(model:file,root:dataFolder,packs:catalog.user)
        reloadPacks()
    }
    func removeDictionary(_ file:String) throws {
        _ = try PackImport.remove(dictionary:file,root:dataFolder,packs:catalog.user)
        reloadPacks()
    }
    // Number of conversations a retention choice would remove now.
    func expiring(_ choice:Retention, now:Date = Date()) -> Int {
        guard let cutoff = choice.cutoff(now) else { return 0 }
        return archive.expired(before:cutoff,keep:phase == .idle ? nil : current).count
    }
    @discardableResult
    func applyRetention(on now:Date, examples:Bool? = nil) -> Int {
        guard !readOnly, let cutoff = retention.cutoff(now) else { return 0 }
        let keep = phase == .idle ? nil : current
        var next = archive
        let removed = next.purge(before:cutoff,examples:examples ?? retentionExamples,keep:keep)
        if removed > 0 {
            archive = next
            if let id = current, !archive.chats.contains(where:{ $0.id == id }) { current = nil }
        }
        return removed
    }
    // Called when the app quits. Lines are already in the archive.
    func close() {
        guard !readOnly else { return }
        end()
        if retention == .session {
            token = UUID()
            phase = .idle
            clearDraft?.cancel()
            transcript = Transcript()
            cleanEmpty()
            current = nil
            applyRetention(on:Date())
        }
        save()
    }
    // Written first, shown after: a full disk must not look like success.
    func commitBookWord(_ next:Archive) throws {
        guard !readOnly else { throw CocoaError(.fileWriteNoPermission) }
        if writable { try HistoryStore.write(next,to:file) }
        archive=next
    }
    func save() {
        pendingSave?.cancel()
        pendingSave = nil
        guard writable else { return }
        do { try HistoryStore.write(archive,to:file) }
        catch { message = "Не удалось сохранить изменения. " + error.localizedDescription }
    }
    // Live lines are written in small batches instead of rewriting the file for every phrase.
    // Pause, stop, quit and every edit flush immediately.
    func saveSoon() {
        guard writable, pendingSave == nil else { return }
        pendingSave = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(1)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pendingSave = nil
            self.save()
        }
    }
    private var refreshID = UUID()
    func refresh() async {
        let id = UUID()
        refreshID = id
        let code = language
        guard SpeechTranscriber.isAvailable else { checked = true; return }
        let wanted = pack.appleLocales.map { $0.replacingOccurrences(of:"-",with:"_") }
        let supported = await SpeechTranscriber.supportedLocales.map(\.identifier)
        guard id == refreshID, code == language else { return }
        var found = supported.filter { wanted.contains($0.replacingOccurrences(of:"-",with:"_")) }
        if found.isEmpty { found = supported.filter { $0 == code || $0.hasPrefix(code + "_") || $0.hasPrefix(code + "-") } }
        locales = found.sorted()
        let normalized = locale.replacingOccurrences(of:"-",with:"_")
        locale = locales.first { $0.replacingOccurrences(of:"-",with:"_") == normalized } ?? locales.first ?? ""
        let selected = locale
        let available = await SpeechTranscriber.installedLocales.map { $0.identifier.replacingOccurrences(of:"-",with:"_") }
        guard id == refreshID, code == language, locale == selected else { return }
        installed = Set(locales.filter { available.contains($0.replacingOccurrences(of:"-",with:"_")) })
        if !locale.isEmpty {
            let t = SpeechTranscriber(locale: Locale(identifier:locale),preset:.timeIndexedProgressiveTranscription)
            let status = await AssetInventory.status(forModules:[t])
            guard id == refreshID, code == language, locale == selected else { return }
            if status == .installed { installed.insert(locale) }
        }
        checked = true
    }
    func install() async {
        loading = true
        defer { loading = false }
        do {
            let t = SpeechTranscriber(locale: Locale(identifier:locale),preset:.timeIndexedProgressiveTranscription)
            if let request = try await AssetInventory.assetInstallationRequest(supporting:[t]) { try await request.downloadAndInstall() }
            await refresh()
            if !installed.contains(locale) { throw Problem("Пакет пока недоступен. Проверьте соединение.") }
        } catch { message = error.localizedDescription }
    }
    private func openInput(pid:Int32?,id:UUID) async throws -> any SoundInput {
        #if os(macOS)
        if let pid {
            let player = MovieAudio()
            capture = player
            try await player.start(pid:pid)
            return player
        }
        let allowed = await AVCaptureDevice.requestAccess(for:.audio)
        #else
        guard pid == nil else { throw Problem("Недоступный источник") }
        let allowed = await AVAudioApplication.requestRecordPermission()
        #endif
        guard id == token else { throw CancellationError() }
        guard allowed else { throw Problem("Разрешите доступ к микрофону в системных настройках конфиденциальности.") }
        let mic = Capture()
        capture = mic
        try mic.start()
        return mic
    }
    func begin(videoPID:Int32? = nil) async {
        guard !readOnly, phase == .idle || phase == .paused else { return }
        let resume = phase == .paused
        resuming = resume
        if !resume { playerPID = videoPID }
        let id = UUID()
        token = id
        phase = .preparing
        pauseAfter = false
        do {
            let input = try await openInput(pid:playerPID,id:id)
            guard token == id else { input.stop(); return }
            if !resume {
                var c = Conversation(backend:backend,locale:locale.isEmpty ? language : locale,lang:language)
                c.media = fromPlayer
                current = c.id
                archive.chats.insert(c,at:0)
            }
            transcript = Transcript()
            resuming = false
            phase = .live
            #if VOICE_ENGINE
            if !resume {startVoices()}
            let voices=voiceQueue != nil
            #else
            let voices=false
            #endif
            try await recognize(backend,locale:locale,directory:directory,language:language,model:pack.model,audio:input.channel.stream,voices:voices) { [weak self] event in
                await self?.receive(event, token:id)
            }
        } catch {
            guard id == token else { return }
            message = error.localizedDescription
            pauseAfter = false
        }
        guard token == id else { return }
        capture?.stop()
        capture = nil
        clearDraft?.cancel()
        transcript = Transcript()
        turn = TurnClock()
        resuming = false
        phase = pauseAfter ? .paused : .idle
        if !pauseAfter { cleanEmpty() }
        save()
    }
    func receive(_ event: Update, token: UUID) {
        guard self.token == token else { return }
        clearDraft?.cancel()
        var next = transcript
        let confirmed = next.accept(event)
        // A recognizer may send an empty hypothesis immediately before a commit.
        // Keep the row alive so SwiftUI can promote it in place.
        if !event.final && next.preview.isEmpty && !transcript.preview.isEmpty {
            clearDraft = Task { [weak self] in
                do { try await Task.sleep(for:.milliseconds(220)) } catch { return }
                guard let self, self.token == token, !Task.isCancelled else { return }
                self.transcript = next
            }
            return
        }
        if let confirmed, let i = archive.chats.firstIndex(where: { $0.id == current }) {
            let first=archive.chats[i].captions.count
            let start = event.tinyWords?.first?.start ?? event.range?.start.seconds
            let end = event.tinyWords?.last?.end ?? event.range?.end.seconds
            archive.chats[i].append(confirmed,joins:turn.commit(confirmed,start:start,end:end))
            #if VOICE_ENGINE
            tagRows(i,from:first,event:event)
            #endif
            transcript = next
            steady.reset(next.preview)
            saveSoon()
        } else {
            transcript = next
            steady.take(next.preview)
        }
        turn.draft(event.tinyWords?.first?.start ?? event.range?.start.seconds,empty:steady.shown.isEmpty)
        settle?.cancel()
        if steady.shown != steady.last {
            settle = Task { [weak self] in
                do { try await Task.sleep(for:.milliseconds(600)) } catch { return }
                guard let self, self.token == token, !Task.isCancelled else { return }
                self.steady.settle()
                self.turn.draft(event.tinyWords?.first?.start ?? event.range?.start.seconds,empty:false)
            }
        }
    }
    func cleanEmpty() {
        #if VOICE_ENGINE
        endVoices()
        #endif
        if let id = current, chat?.lines.isEmpty == true {
            archive.remove(id,examples:true)
            current = nil
        }
    }
    func end(pause: Bool = false) {
        if phase == .preparing { resuming = false; token = UUID(); capture?.stop(); capture = nil; phase = .idle; cleanEmpty(); return }
        if phase == .paused && !pause { phase = .idle; cleanEmpty(); save(); return }
        if phase == .finishing && !pause { pauseAfter = false }
        guard phase == .live else { return }
        pauseAfter = pause
        phase = .finishing
        capture?.stop()
        capture = nil
    }
}
