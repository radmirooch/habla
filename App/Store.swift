import Foundation
import AVFoundation
import Speech
import SwiftUI

enum HistoryLocation {
    // One app, one data folder. Imported packs live next to the history.
    static let folder = "Habla"
    static let relativePath = folder + "/History.json"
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
    private(set) var captions: [String]
    enum CodingKeys: String, CodingKey { case id, date, backend, locale, lang, lines, media, reviews, studyPhrase, attribution }
    var language: String { lang ?? "es" }

    init(backend:Backend,locale:String,lines:[String] = [],lang:String = "es") {
        self.backend = backend
        self.locale = locale
        self.lines = lines
        self.lang = lang
        captions = lines.flatMap(CaptionSplitter.split)
    }
    // A transferred exercise is a single verified example, even if its
    // length exceeds the line wrapping limit of the live transcript.
    init(studyPhrase text:String,lang:String = "es") {
        self.init(backend:.tiny,locale:lang,lines:[text],lang:lang)
        studyPhrase = true
        captions = lines
    }
    init(from decoder:Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        self.init(backend:try c.decode(Backend.self,forKey:.backend),
                  locale:try c.decode(String.self,forKey:.locale),
                  lines:try c.decode([String].self,forKey:.lines))
        lang = try c.decodeIfPresent(String.self,forKey:.lang)
        media = try c.decodeIfPresent(Bool.self,forKey:.media)
        studyPhrase = try c.decodeIfPresent(Bool.self,forKey:.studyPhrase)
        if studyPhrase == true { captions = lines }
        if media != true { attribution=try c.decodeIfPresent([Int:Int].self,forKey:.attribution)?.mapValues{$0 == -2 ? -1 : $0} }
        if media != true { reviews = try c.decodeIfPresent([Int:SpeechReview].self,forKey:.reviews) }
        id = try c.decode(UUID.self,forKey:.id)
        date = try c.decode(Date.self,forKey:.date)
    }
    func voiceHint(_ i:Int)->String {
        guard let n=attribution?[i],n>=0 else{return "Указать автора"}
        return n==0 ? "Возможно, я · проверить" : "Собеседник \(n) · проверить"
    }
    mutating func append(_ line:String) {
        lines.append(line)
        captions.append(contentsOf:CaptionSplitter.split(line))
    }
}

struct Entry: Identifiable, Codable, Equatable {
    // Unique within one language. The personal dictionary is keyed by language and id.
    var id: String { word.lowercased() }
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

    static let schema = 2
    // Each step upgrades the previous schema in place. Append, never edit old steps.
    // A future step that renames fields should decode its own legacy type.
    static let migrations: [Int:(inout Archive) -> Void] = [
        1: { archive in
            for i in archive.chats.indices where archive.chats[i].lang == nil { archive.chats[i].lang = "es" }
            for i in archive.words.indices where archive.words[i].lang == nil { archive.words[i].lang = "es" }
        }
    ]
    enum CodingKeys: String, CodingKey { case schema, chats, words }
    init(chats:[Conversation] = [],words:[Entry] = []) {
        self.chats = chats
        self.words = words
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let found = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        chats = try c.decodeIfPresent([Conversation].self, forKey: .chats) ?? []
        words = try c.decodeIfPresent([Entry].self, forKey: .words) ?? []
        loadedSchema = found
        var step = found
        while step < Self.schema {
            Self.migrations[step]?(&self)
            step += 1
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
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
        for id in old { remove(id, examples: examples) }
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
            entry.customMeaning = old.customMeaning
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
            if !FileManager.default.fileExists(atPath: backup.path) {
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
    @Published var archive = Archive() {
        didSet { if archive.words != oldValue.words { rebuildGlossary() } }
    }
    private(set) var glossary = Glossary(nil,[])
    @Published var phase = Phase.idle
    @Published var message: String?
    @Published var current: UUID?
    @Published var transcript = Transcript()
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
    // Experiments start disabled after every launch.
    @Published var voiceExperiment = false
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
    @Published var voiceMatching=false
    @Published var voiceStudy=false
    var voiceQueue:VoiceQueue?
    #endif

    static func localeKey(_ language:String) -> String { language == "es" ? "locale" : "locale." + language }
    nonisolated static var defaultHistory: URL? {
        #if TEST_VOICE
        return FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"/History.json")
        #else
        return FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(HistoryLocation.relativePath)
        #endif
    }
    // history nil keeps everything in memory, for previews and tests.
    init(history: URL? = Session.defaultHistory, resources: URL = Bundle.main.resourceURL!) {
        file = history ?? FileManager.default.temporaryDirectory.appendingPathComponent("habla-" + UUID().uuidString + "/History.json")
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
                let loaded = try HistoryStore.load(file)
                archive = loaded.archive
                if loaded.readOnly {
                    writable = false
                    readOnly = true
                    message = HistoryStore.Failure.newer.errorDescription
                } else if loaded.migrated {
                    save()
                }
            } catch {
                writable = false
                message = "Не удалось открыть историю. Запись на диск отключена. " + error.localizedDescription
            }
            catalog = PackCatalog(resources:resources,userRoot:dataFolder,user:UserPacks.load(dataFolder))
        } else {
            writable = false
        }
        if catalog.pack(language) == nil { language = catalog.languages.first?.code ?? "es" }
        locale = UserDefaults.standard.string(forKey:Self.localeKey(language)) ?? locale
        loadDictionary()
        if writable && applyRetention(on:Date()) > 0 { save() }
        #if VOICE_ENGINE
        loadOwner()
        #endif
    }
    private func rebuildGlossary() { glossary = Glossary(dictionary,archive.words(in:language)) }
    private func loadDictionary() {
        dictionary = pack.dictionary.flatMap { try? Lexicon(url:$0,from:language,to:catalog.manifest.target) }
        rebuildGlossary()
    }
    func select(language code:String) {
        guard phase == .idle, code != language, catalog.pack(code) != nil else { return }
        language = code
        UserDefaults.standard.set(code,forKey:"language")
        locale = UserDefaults.standard.string(forKey:Self.localeKey(code)) ?? ""
        locales = []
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
        guard let cutoff = retention.cutoff(now) else { return 0 }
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
        end()
        if retention == .session { applyRetention(on:Date()) }
        save()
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
            do { try await Task.sleep(for:.seconds(2)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pendingSave = nil
            self.save()
        }
    }
    func refresh() async {
        guard SpeechTranscriber.isAvailable else { checked = true; return }
        let wanted = pack.appleLocales.map { $0.replacingOccurrences(of:"-",with:"_") }
        let supported = await SpeechTranscriber.supportedLocales.map(\.identifier)
        let code = language
        var found = supported.filter { wanted.contains($0.replacingOccurrences(of:"-",with:"_")) }
        if found.isEmpty { found = supported.filter { $0 == code || $0.hasPrefix(code + "_") || $0.hasPrefix(code + "-") } }
        guard code == language else { return }
        locales = found.sorted()
        if !locales.contains(locale), let first = locales.first { locale = first }
        installed = Set(await SpeechTranscriber.installedLocales.map(\.identifier))
        if !locale.isEmpty {
            let t = SpeechTranscriber(locale: Locale(identifier:locale),preset:.timeIndexedProgressiveTranscription)
            if await AssetInventory.status(forModules:[t]) == .installed { installed.insert(locale) }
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
        guard phase == .idle || phase == .paused else { return }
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
        capture?.stop()
        capture = nil
        clearDraft?.cancel()
        transcript = Transcript()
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
            archive.chats[i].append(confirmed)
            #if VOICE_ENGINE
            tagRows(i,from:first,event:event)
            #endif
            transcript = next
            saveSoon()
        } else {
            transcript = next
        }
    }
    func cleanEmpty() {
        #if VOICE_ENGINE
        voiceQueue?.finish();voiceQueue=nil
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
