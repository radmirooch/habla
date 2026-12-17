import Foundation
import AVFoundation
import Speech
import SwiftUI

enum HistoryLocation {
    static func relativePath(for identifier:String?) -> String {
        identifier == "local.habla.voices" ? "Habla Voices/History.json" : identifier == "local.habla.preview" ? "Habla Preview/History.json" : "Habla/History.json"
    }
}

struct Conversation: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var backend: Backend
    var locale: String
    var media: Bool? = nil
    private(set) var studyPhrase:Bool?
    var attribution:[Int:Int]?
    var reviews: [Int:SpeechReview]?
    private(set) var lines: [String]
    // Derived presentation only. Keep the unmodified transcript on disk.
    private(set) var captions: [String]
    enum CodingKeys: String, CodingKey { case id, date, backend, locale, lines, media, reviews, studyPhrase, attribution }

    init(backend:Backend,locale:String,lines:[String] = []) {
        self.backend = backend
        self.locale = locale
        self.lines = lines
        captions = lines.flatMap(CaptionSplitter.split)
    }
    // A transferred exercise is a single verified example, even if its
    // length exceeds the line wrapping limit of the live transcript.
    init(studyPhrase text:String) {
        self.init(backend:.tiny,locale:"es",lines:[text])
        studyPhrase = true
        captions = lines
    }
    init(from decoder:Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        self.init(backend:try c.decode(Backend.self,forKey:.backend),
                  locale:try c.decode(String.self,forKey:.locale),
                  lines:try c.decode([String].self,forKey:.lines))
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
    var id: String { word.lowercased() }
    let word, lemma, meaning: String
    var customMeaning: String? = nil
    var definition: String { customMeaning ?? meaning }
    var study: Practice? = nil
    var example: String
    var source: UUID?
    var favorite = false
    var hits = 0
}

struct Archive: Codable {
    var chats: [Conversation] = []
    var words: [Entry] = []
    mutating func remove(_ id: UUID, examples: Bool) {
        chats.removeAll { $0.id == id }
        for i in words.indices where words[i].source == id {
            words[i].source = nil
            if examples { words[i].example = "" }
        }
    }
    mutating func recordLookup(_ entries: [Entry]) {
        // The final item is the word. Suggested phrases are saved only with a star.
        guard let tapped = entries.last, !tapped.meaning.isEmpty else { return }
        record(tapped,star:false)
    }
    mutating func record(_ selection: Entry, star: Bool) {
        var entry = selection
        if let idx = words.firstIndex(where: { $0.id == entry.id }) {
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

struct DictionaryES {
    let items: [String:[String]]
    init(directory: URL) throws {
        items = try JSONDecoder().decode([String:[String]].self, from: Data(contentsOf: directory.appendingPathComponent("words.json")))
    }
    func lookup(_ line: String, at index: Int, source: UUID?) -> [Entry] {
        let original = line.split(whereSeparator: \.isWhitespace)
        let tokens = original.map { $0.trimmingCharacters(in: .punctuationCharacters) }
        guard tokens.indices.contains(index) else { return [] }
        var result: [Entry] = []
        for size in stride(from: min(6,tokens.count), through: 1, by: -1) {
            for start in max(0,index+1-size)...min(index,tokens.count-size) {
                if size > 1 && original[start..<start+size-1].contains(where:{ $0.last?.isPunctuation == true }) { continue }
                let raw = tokens[start..<start+size].joined(separator: " ")
                let key = raw.lowercased()
                guard !key.isEmpty, size == 1 || result.isEmpty else { continue }
                let pair = items[key]
                if let pair, pair.count >= 2 {
                    result.append(Entry(word: raw, lemma: pair[0], meaning: pair[1], example: line, source: source))
                } else if size == 1 {
                    result.append(Entry(word: raw, lemma: raw, meaning: "", example: line, source: source))
                }
            }

        }
        return result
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
        didSet { if archive.words != oldValue.words { glossary = Glossary(dictionary,archive.words) } }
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
    @Published var locale = UserDefaults.standard.string(forKey:"locale") ?? "es_ES" {
        didSet { UserDefaults.standard.set(locale,forKey:"locale") }
    }
    @Published var locales: [String] = []
    @Published var installed: Set<String> = []
    @Published var loading = false
    @Published var checked = false
    var chat: Conversation? { archive.chats.first { $0.id == current } }
    var ready: Bool { backend == .tiny || installed.contains(locale) }
    private var capture: (any SoundInput)?
    @Published private(set) var playerPID: Int32?
    var fromPlayer: Bool { playerPID != nil }
    private var pauseAfter = false
    private(set) var resuming = false
    private var clearDraft: Task<Void,Never>?
    private var token = UUID()
    let directory = Bundle.main.resourceURL!
    let dictionary: DictionaryES?
    private let file: URL
    private var writable = true
    #if VOICE_ENGINE
    var historyURL:URL {file}
    @Published var owner:[Float]?
    @Published var voiceMatching=false
    @Published var voiceStudy=false
    var voiceQueue:VoiceQueue?
    #endif

    init() {
        #if TEST_VOICE
        file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"/History.json")
        #else
        file = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(HistoryLocation.relativePath(for:Bundle.main.bundleIdentifier))
        #endif
        dictionary = try? DictionaryES(directory: Bundle.main.resourceURL!)
        do {
            var folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {
                archive = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:file))
            }
        } catch {
            writable = false
            message = "Не удалось открыть историю. Запись на диск отключена. " + error.localizedDescription
        }
        glossary = Glossary(dictionary,archive.words)
        #if VOICE_ENGINE
        loadOwner()
        #endif
        if dictionary == nil { message = "Словарь отсутствует" }
    }
    func save() {
        guard writable else { return }
        do {
            let data = try JSONEncoder().encode(archive)
            #if os(iOS)
            try data.write(to:file,options:[.atomic,.completeFileProtection])
            #else
            try data.write(to:file,options:.atomic)
            #endif
        } catch { message = "Не удалось сохранить изменения. " + error.localizedDescription }
    }
    func refresh() async {
        guard SpeechTranscriber.isAvailable else { checked = true; return }
        locales = await SpeechTranscriber.supportedLocales.map(\.identifier).filter { $0.hasPrefix("es") }.sorted()
        if !locales.contains(locale), let first = locales.first { locale = first }
        installed = Set(await SpeechTranscriber.installedLocales.map(\.identifier))
        let t = SpeechTranscriber(locale: Locale(identifier:locale),preset:.timeIndexedProgressiveTranscription)
        if await AssetInventory.status(forModules:[t]) == .installed { installed.insert(locale) }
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
                var c = Conversation(backend:backend,locale:locale)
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
            try await recognize(backend,locale:locale,directory:directory,audio:input.channel.stream,voices:voices) { [weak self] event in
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
            save()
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
