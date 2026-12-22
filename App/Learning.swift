import Foundation

enum Knowledge: String, Codable, CaseIterable {
    case fresh = "Новое", learning = "Не знаю", familiar = "Узнаю"
    case known = "Знаю", using = "Использую", mastered = "Освоено"
    var needsHint: Bool { self == .fresh || self == .learning || self == .familiar }
}

enum Grade: String, CaseIterable {
    case again = "Ещё раз", difficult = "Трудно", good = "Помню", easy = "Легко"
}

struct Practice: Codable, Equatable {
    var knowledge: Knowledge = .fresh
    var scheduled = false
    var due: Date?
    var interval = 0
    var attempts = 0
    var last: Date?

    func delay(_ grade: Grade) -> Int {
        switch grade {
        case .again: return 0
        case .difficult: return 1
        case .good: return min(180,max(2,interval*2))
        case .easy: return min(180,max(5,interval*3))
        }
    }
    mutating func review(_ grade: Grade, now: Date) {
        scheduled = true
        attempts += 1
        last = now
        interval = delay(grade)
        due = interval == 0 ? now.addingTimeInterval(600) : Calendar.current.date(byAdding:.day,value:interval,to:now)
        switch grade {
        case .again: knowledge = .learning
        case .difficult: knowledge = .familiar
        case .good, .easy: if knowledge.needsHint { knowledge = .known }
        }
    }
}

extension Entry {
    var progress: Practice { study ?? Practice() }
    var readyForReview: Bool { progress.scheduled && !definition.isEmpty }
}
extension Archive {
    mutating func edit(_ entry: Entry, _ change: (inout Entry) -> Void) {
        if let i = words.firstIndex(where: { $0.same(entry) }) { change(&words[i]) }
        else {
            var new = entry
            if new.lang == nil { new.lang = new.language }
            change(&new)
            words.insert(new,at:0)
        }
    }
    mutating func practice(_ entry: Entry, _ change: (inout Practice) -> Void) {
        edit(entry) { value in
            var p = value.progress
            change(&p)
            value.study = p
        }
    }
    func due(at date: Date, language: String = "es") -> [Entry] {
        words.filter { $0.language == language && $0.readyForReview && ($0.progress.due ?? .distantPast) <= date }
            .sorted { ($0.progress.due ?? .distantPast) < ($1.progress.due ?? .distantPast) }
    }
}

struct Gloss: Identifiable {
    let id: Int
    let words: [String]
    let hint: String?
}

private extension String {
    var nonEmptyHint:String? { isEmpty ? nil : self }
}

struct Glossary {
    let index:WordIndex
    let byID: [String:Entry]
    var saved: [String:Entry]
    let dictionary: Lexicon?
    init(_ dictionary: Lexicon?, _ entries: [Entry]) {
        index = WordIndex(entries)
        self.dictionary = dictionary
        byID = Dictionary(entries.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        saved = Dictionary(entries.map { ($0.word.lowercased(),$0) }, uniquingKeysWith:{ a,_ in a })
    }
    func phrase(_ line:String) -> String? {
        let key = line.lowercased().trimmingCharacters(in:.punctuationCharacters.union(.whitespacesAndNewlines))
        if let value = saved[key]?.definition, !value.isEmpty { return value }
        if line.contains(where:{ "¿?".contains($0) }), dictionary?.overrides.contains(key) != true { return nil }
        return dictionary?.wordPair(key)?.last
    }
    // Preserve the source indices even when several words share one gloss.
    func blocks(_ line: String, adaptive: Bool, savedOnly:Bool = false, single:Bool = false) -> [Gloss] {
        let tokens = line.split(whereSeparator:\.isWhitespace).map(String.init)
        let keys = tokens.map { $0.trimmingCharacters(in:.punctuationCharacters).lowercased() }
        var result = [Gloss]()
        var i = 0
        while i < tokens.count {
            var length = 1
            var hint: String?
            for size in stride(from:min(single ? 1 : 6,tokens.count-i),through:1,by:-1) {
                let range = i..<i+size
                if size > 1 && tokens[i..<i+size-1].contains(where:{ $0.last?.isPunctuation == true }) { continue }
                let key = keys[range].joined(separator:" ")
                let entry = saved[key]
                if savedOnly && entry == nil { continue }
                let marked = entry?.progress.knowledge
                // A marked word inside an unmarked expression takes priority.
                if adaptive && size > 1 && entry == nil && keys[range].contains(where:{saved[$0]?.study != nil}) { continue }
                let local = dictionary?.items[key]?.last
                let meaning = entry?.customMeaning ?? entry?.meaning.nonEmptyHint ?? local
                guard let meaning, !meaning.isEmpty else { continue }
                length = size
                if !adaptive || marked?.needsHint != false {
                    let short = plainGloss(meaning).components(separatedBy:" · ").first?.components(separatedBy:"; ").first ?? meaning
                    if short.count <= 38 { hint = short }
                }
                break
            }
            result.append(Gloss(id:i,words:Array(tokens[i..<i+length]),hint:hint))
            i += length
        }
        return result
    }
}

enum CaptionSplitter {
    // Local boundaries must work on unfinished hypotheses, without waiting for ASR finality.
    static let limit = 10
    static let characters = 58
    private static let openEnds: Set<String> = ["el","la","los","las","un","una","unos","unas","de","del","al","en","a","que","para","con","sin","por","o","y","e","su","sus","mi","no","se","me","te","lo","le","es","muy","más"]
    private static let starts: Set<String> = ["pero","porque","aunque","mientras","cuando","entonces","también","después","donde","y","sino"]
    private static let abbreviations: Set<String> = ["sr.","sra.","dr.","dra.","ud.","uds.","srta.","núm.","ej.","etc.","av."]
    // Apple can send a standalone opening mark before the next word.
    // Keep the previous phrase visible without changing the stored transcript.
    static func live(_ text:String) -> [String] {
        var parts = split(text)
        while let last = parts.last, last.allSatisfy({ "¿¡".contains($0) }) { parts.removeLast() }
        return parts
    }

    struct Sentence {
        let text:String
        let last:Bool
        var first = true
        var count = 1
    }
    // Scope each group to one recognition result. A width break or a comma
    // can wrap the original without splitting the translation request.
    static func sentences(_ parts:[String]) -> [Sentence] {
        var result = [Sentence]()
        var start = 0
        for i in parts.indices {
            let next = i+1
            guard next == parts.count || endsSentence(String(parts[i].split(separator:" ").last ?? ""))
                    || parts[next].hasPrefix("¿") || parts[next].hasPrefix("¡") else { continue }
            let text = parts[start...i].joined(separator:" ")
            for j in start...i { result.append(Sentence(text:text,last:j == i,first:j == start,count:next-start)) }
            start = next
        }
        return result
    }
    private static func endsSentence(_ word:String) -> Bool {
        var end = word.lowercased()
        while let c = end.last, "»”’\"')]".contains(c) { end.removeLast() }
        guard let c = end.last else { return false }
        return "?!…;".contains(c) || (c == "." && !abbreviations.contains(end) && !(end.count == 2 && end.first?.isLetter == true))
    }
    static func split(_ text:String) -> [String] {
        var parts = [String]()
        var words = [String]()
        var length = 0
        func flush(_ n:Int) {
            guard n > 0 else { return }
            parts.append(words.prefix(n).joined(separator:" "))
            words.removeFirst(n)
            length = words.joined(separator:" ").count
        }
        for token in text.split(whereSeparator: \.isWhitespace) {
            let word = String(token)
            if word.hasPrefix("¿") || word.hasPrefix("¡") { flush(words.count) }
            if !words.isEmpty && (words.count >= limit || length + 1 + word.count > characters) {
                var cut = words.count
                if cut > 5 {
                    for i in stride(from:cut-1,through:5,by:-1) {
                        if starts.contains(words[i].lowercased()) && !openEnds.contains(words[i-1].lowercased()) {
                            cut = i
                            break
                        }
                    }
                    while cut > 4 && openEnds.contains(words[cut-1].lowercased()) { cut -= 1 }
                }
                flush(cut)
                if !words.isEmpty && length + 1 + word.count > characters { flush(words.count) }
            }
            length += word.count + (words.isEmpty ? 0 : 1)
            words.append(word)
            var end = word.lowercased()
            while let c = end.last, "»”’\"')]".contains(c) { end.removeLast() }
            guard let c = end.last else { continue }
            if endsSentence(end) || (",:—".contains(c) && words.count >= 3) { flush(words.count) }
        }
        flush(words.count)
        return parts
    }
}

// A partial result rewrites its last words several times a second. Show a word
// once two results in a row agree on it. Same rule as Steady in Web/model.js.
struct SteadyText {
    private(set) var shown = ""
    private(set) var last = ""
    private var held = 0
    mutating func reset(_ text:String = "") { shown = text; last = text; held = 0 }
    mutating func settle() { reset(last) }
    mutating func take(_ value:String) {
        var text = value
        for end in ["…","..."] where text.hasSuffix(end) { text = String(text.dropLast(end.count)) }
        text = text.trimmingCharacters(in:.whitespaces)
        guard !text.isEmpty else { reset(); return }
        // The beginning of a sentence appears at once.
        if shown.isEmpty { reset(text); return }
        let key = { (w:Substring) in w.lowercased().trimmingCharacters(in:.punctuationCharacters) }
        let a = last.split(separator:" "), b = text.split(separator:" ")
        let same = zip(a,b).prefix { key($0) == key($1) }.count
        let count = shown.split(separator:" ").count
        last = text
        held += 1
        guard same >= count || held > 3 else { return }
        held = 0
        shown = b.prefix(max(same,min(count,b.count))).joined(separator:" ")
    }
}

// One bubble holds one turn. A breath stays inside it, a real pause or a long
// monologue starts the next one. Same numbers as in Web/model.js.
struct TurnClock {
    private var end:Double?
    private var size = 0
    private var open:Bool?
    var draftJoins:Bool { open ?? false }
    private func same(_ start:Double?) -> Bool {
        guard let end, let start else { return false }
        return start - end < 2.5 && size < 420
    }
    // Decided once, when the first words appear. The bubble never splits later.
    mutating func draft(_ start:Double?,empty:Bool) {
        if empty { open = nil } else if open == nil { open = same(start) }
    }
    mutating func commit(_ text:String,start:Double?,end finish:Double?) -> Bool {
        let joins = open ?? same(start)
        size = (joins ? size : 0) + text.count
        end = finish
        open = nil
        return joins
    }
}

struct ReadingLine: Identifiable {
    let id: Int
    let text: String
    let draft: Bool
    let sentence:CaptionSplitter.Sentence?
    // Keep the confirmed array shared. A new partial should only split the
    // draft, not allocate ReadingLine values for the whole conversation.
    struct Rows: RandomAccessCollection {
        let confirmed: [String]
        let drafts: [String]
        let sentences:[CaptionSplitter.Sentence]
        let draftSentences:[CaptionSplitter.Sentence]
        var startIndex: Int { 0 }
        var endIndex: Int { confirmed.count + drafts.count }
        subscript(index: Int) -> ReadingLine {
            let isDraft = index >= confirmed.count
            return ReadingLine(id:index,
                               text:isDraft ? drafts[index-confirmed.count] : confirmed[index],
                               draft:isDraft,
                               sentence:isDraft ? draftSentences[index-confirmed.count] : sentences.indices.contains(index) ? sentences[index] : nil)
        }
    }
    static func rows(_ confirmed: [String], _ preview: String, sentences:[CaptionSplitter.Sentence] = []) -> Rows {
        let drafts = CaptionSplitter.live(preview)
        return Rows(confirmed:confirmed,drafts:drafts,sentences:sentences,draftSentences:CaptionSplitter.sentences(drafts))
    }
}

struct SubtitleRequest: Equatable {
    var text: String
    var partial: Bool
    var enabled: Bool
}

struct TranslationBuffer {
    private(set) var source = ""
    private(set) var value = ""
    var failed: SubtitleRequest?
    func pending(_ request: SubtitleRequest) -> Bool {
        request.enabled && request.text != source && request != failed
    }
    func matches(_ text:String) -> Bool {
        if text == source { return true }
        // A comma inside a phrase can change its meaning ("No, quiero" /
        // "No quiero"). Only preserve an intact prefix at a word boundary.
        let old = source.lowercased(), new = text.lowercased()
        guard !old.isEmpty, new.hasPrefix(old) else { return false }
        let rest = new.dropFirst(old.count)
        guard let first = rest.first else { return true }
        guard first.isWhitespace || first.isPunctuation else { return false }
        let negative:Set<Substring> = ["no","nunca","jamás","tampoco","nadie","nada","sin",
                                       "ni","ningún","ninguna","ninguno","ningunos","ningunas"]
        return !rest.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where:negative.contains)
    }
    func display(_ request: SubtitleRequest) -> String {
        if failed == request { return "Перевод недоступен" }
        return value.isEmpty || !matches(request.text) ? "…" : value
    }
    mutating func accept(_ text: String, for request: SubtitleRequest) {
        guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { failed = request; return }
        source = request.text
        value = text
        failed = nil
    }
}

// Keep only unambiguous, ordered matches from the actual translated sentence.
// Unmatched words stay together. A reversal or large gap falls back to a full line.
extension Glossary {
    func aligned(_ blocks: [Gloss], to translation: String) -> [Gloss]? {
        let target = translation.split(whereSeparator:\.isWhitespace).map(String.init)
        guard !target.isEmpty, blocks.count > 1, blocks.count < 90, target.count < 120 else { return nil }
        func clean(_ text:String) -> String {
            text.lowercased().trimmingCharacters(in:.punctuationCharacters).replacingOccurrences(of:"ё",with:"е")
        }
        let normalized = target.map(clean)
        var result: [Gloss] = []
        var left = 0, right = 0
        func emit(_ end:Int,_ stop:Int) -> Bool {
            if left == end && right == stop { return true }
            guard end > left, stop > right, stop-right <= 6 else { return false }
            let source = blocks[left..<end].flatMap(\.words)
            guard source.count <= 5 else { return false }
            result.append(Gloss(id:blocks[left].id,words:source,hint:target[right..<stop].joined(separator:" ")))
            left = end
            right = stop
            return true
        }
        for (idx,block) in blocks.enumerated() {
            let key = block.words.map(clean).joined(separator:" ")
            let definition = saved[key]?.customMeaning ?? dictionary?.items[key]?.last ?? block.hint ?? ""
            let meanings = definition.components(separatedBy:" · ").flatMap { $0.components(separatedBy:"; ") }
            var matches = Set<Range<Int>>()
            for variant in meanings.prefix(6) {
                let terms = variant.split(whereSeparator:\.isWhitespace).map { clean(String($0)) }
                guard !terms.isEmpty, terms.count <= target.count, variant.count >= 3 else { continue }
                for j in 0...(target.count-terms.count) {
                    let span = j..<(j+terms.count)
                    if normalized[span].elementsEqual(terms) { matches.insert(span) }
                }
            }
            guard matches.count == 1,let span = matches.first else { continue }
            guard span.lowerBound >= right else { return nil }
            if span.lowerBound > right && idx > left {
                guard emit(idx,span.lowerBound) else { return nil }
            }
            guard emit(idx+1,span.upperBound) else { return nil }
        }
        guard emit(blocks.count,target.count),result.count > 1 else { return nil }
        // When a Russian phrase is much longer than its source span, merge it
        // with a neighbour instead of squeezing a paragraph under a short word.
        var compact = [Gloss]()
        for block in result {
            if let last = compact.last, tooWide(last) {
                compact.removeLast()
                compact.append(join(last,block))
            } else { compact.append(block) }
        }
        if compact.count >= 2, let last = compact.last, tooWide(last) {
            compact.removeLast()
            let before = compact.removeLast()
            compact.append(join(before,last))
        }
        return compact.count > 1 ? compact : nil
    }
    private func tooWide(_ block: Gloss) -> Bool {
        (block.hint?.count ?? 0) > 2 * block.words.joined(separator:" ").count + 2
    }
    private func join(_ a: Gloss, _ b: Gloss) -> Gloss {
        Gloss(id:a.id,words:a.words+b.words,hint:[a.hint,b.hint].compactMap{$0}.joined(separator:" "))
    }
}

struct CaptionHints {
    var hints: [Gloss] = []
    var full: String? = nil
}
extension Glossary {
    func presentation(_ request: SubtitleRequest, output: TranslationBuffer, inline: Bool, adaptive: Bool, savedOnly:Bool = false) -> CaptionHints {
        guard inline else { return CaptionHints(full:request.enabled ? output.display(request) : nil) }
        let current = blocks(request.text,adaptive:adaptive,savedOnly:savedOnly)
        let local = CaptionHints(hints:current.filter { block in
            guard let hint = block.hint else { return false }
            // While waiting for context, avoid flashing grammatical labels
            // and the first of several unrelated senses under a single word.
            guard !adaptive, request.enabled, output.failed != request, block.words.count == 1 else { return true }
            let key = block.words[0].trimmingCharacters(in:.punctuationCharacters).lowercased()
            if saved[key]?.customMeaning != nil { return true }
            if hint.contains("артикль") { return false }
            return dictionary?.items[key]?.last?.contains(" · ") != true
        })
        guard !adaptive,request.enabled,!output.value.isEmpty,output.failed != request,
              output.matches(request.text) else { return local }
        if output.source == request.text {
            if let mapped = aligned(current,to:output.value) { return CaptionHints(hints:mapped) }
            return CaptionHints(full:output.value)
        }
        // Keep translations only for a verbatim prefix. A new idiom can
        // straddle the old boundary, e.g. "tener" becoming "tener razón".
        let old = blocks(output.source,adaptive:false)
        let end = old.reduce(0) { $0 + $1.words.count }
        guard !current.contains(where:{ $0.id < end && $0.id+$0.words.count > end }) else { return local }
        if let mapped = aligned(old,to:output.value) {
            return CaptionHints(hints:mapped + local.hints.filter { $0.id >= end })
        }
        // A single translated line has no individual anchors. Keep it on
        // its own track, clearly marked as incomplete when words arrive.
        let grew = current.last.map { $0.id + $0.words.count > end } ?? false
        if !grew { return CaptionHints(full:output.value) }
        let prefix = output.value.trimmingCharacters(in:CharacterSet(charactersIn:".… "))
        return prefix.isEmpty ? local : CaptionHints(full:prefix + "…")
    }
}

enum DemoScript {
    // One tap target per built-in language on the empty Dialog screen.
    static let sample = ["es":"Me di cuenta de que tenías razón.","en":"I realized that you were right.",
                         "it":"Mi sono reso conto che avevi ragione.","pt":"Percebi que você tinha razão."]
    static let phrases = [
        ["Hola,", "Hola, ¿cómo", "Hola, ¿cómo estás?"],
        ["¿Podés", "¿Podés hablar", "¿Podés hablar un poco", "¿Podés hablar un poco más despacio?"],
        ["Me di cuenta", "Me di cuenta de que", "Me di cuenta de que tenía razón.", "Me di cuenta de que tenías razón."],
        ["Mañana", "Mañana voy a", "Mañana vamos a tomar", "Mañana vamos a tomar un café."]
    ]
}

// Freeze only the visible context. Recognition can advance independently.
struct RecentPhrases: Identifiable {
    let id = UUID()
    let source: UUID?
    let lines: [String]
    let draft: Bool

    init?(chat: Conversation?, visible: String, index: Int, partial: Bool) {
        guard !visible.isEmpty else { return nil }
        source = chat?.id
        let captions = chat?.captions ?? []
        let before = min(max(0,index),captions.count)
        lines = Array(captions.prefix(before).suffix(5)) + [visible]
        draft = partial
    }
}

// One active translation and one replaceable draft per caption. Updating a draft
// must not reset its timer, even if hypotheses arrive every few milliseconds.
@MainActor
final class TranslationPump {
    private var latest: SubtitleRequest?
    private var worker: Task<Void,Never>?
    private var running: SubtitleRequest?
    private var scope: String?
    private var revision = 0
    private var nextDraft: ContinuousClock.Instant?

    func stop() {
        revision += 1
        worker?.cancel()
        worker = nil
        running = nil
        latest = nil
        scope = nil
        nextDraft = nil
    }

    func submit(_ request:SubtitleRequest, scope id:String = "",
                gap:Int = 195,
                translate:@escaping @MainActor (String) async throws -> String,
                publish:@escaping @MainActor (SubtitleRequest,String?) -> Void) {
        guard request.enabled, !request.text.isEmpty else { stop(); return }
        if scope != id { stop(); scope = id }
        if !request.partial && worker != nil && running?.text != request.text {
            stop()
            scope = id
        }
        latest = request
        guard worker == nil else { return }
        let token = revision
        worker = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if token == self.revision { self.worker = nil; self.running = nil }
            }
            while token == self.revision, !Task.isCancelled, let next = self.latest {
                if next.partial {
                    // Only the first draft needs an initial coalescing window.
                    // After that, idle time counts towards the next start.
                    let clock = ContinuousClock()
                    let deadline = nextDraft ?? clock.now.advanced(by:.milliseconds(80))
                    if deadline > clock.now {
                        do { try await clock.sleep(until:deadline) } catch { return }
                    }
                }
                guard token == self.revision,let item = self.latest else { return }
                let started = ContinuousClock.now
                self.running = item
                self.latest = nil
                let result = try? await translate(item.text)
                guard token == self.revision, !Task.isCancelled else { return }
                // Leave a short gap for corrections when translation is slow.
                // Confirmation bypasses both draft deadlines.
                self.nextDraft = max(started.advanced(by:.milliseconds(gap)),
                                     ContinuousClock.now.advanced(by:.milliseconds(60)))
                if let changed = self.latest {
                    if changed.text == item.text {
                        self.latest = nil
                        publish(changed,result)
                    } else if result != nil && changed.partial && changed.text.hasPrefix(item.text + " ") {
                        publish(item,result)
                    }
                } else { publish(item,result) }
                self.running = nil
            }
        }
    }
}

enum WordScope:String, CaseIterable {
    case mine = "Мой словарик", viewed = "Просмотренные", all = "Все слова"
}
enum WordSubset:String, CaseIterable {
    case all = "Все записи", phrases = "Выражения", studying = "Ещё учу", known = "Уже знаю", missing = "Без перевода"
}
enum WordOrder:String, CaseIterable {
    case recent = "Сначала недавние", frequent = "Чаще спрашиваю", alphabet = "По алфавиту"
}

struct WordIndex {
    private struct Item {
        let entry:Entry
        let terms:[String]
    }
    private let items:[Item]
    init(_ words:[Entry]) {
        items = words.map { entry in
            Item(entry:entry,terms:[entry.word,entry.lemma,entry.definition].map(Self.normalized))
        }
    }
    // Preserve ñ and й, which denote separate letters.
    static func normalized(_ value:String) -> String {
        let replacements:[Character:Character] = ["á":"a","é":"e","í":"i","ó":"o","ú":"u","ü":"u","ё":"е"]
        let lower = value.lowercased().precomposedStringWithCanonicalMapping
        return String(lower.map { replacements[$0] ?? $0 }).split(whereSeparator: \.isWhitespace).joined(separator:" ")
    }
    func results(query:String,scope:WordScope = .all,subset:WordSubset = .all,order:WordOrder = .recent) -> [Entry] {
        let terms = Self.normalized(query).split(separator:" ").map(String.init)
        let found = items.compactMap { item -> Entry? in
            let entry = item.entry
            let mine = entry.favorite || entry.progress.scheduled
            if scope == .mine && !mine || scope == .viewed && mine { return nil }
            switch subset {
            case .all: break
            case .phrases: guard entry.word.contains(where: \.isWhitespace) else { return nil }
            case .studying: guard entry.progress.knowledge.needsHint else { return nil }
            case .known: guard !entry.progress.knowledge.needsHint else { return nil }
            case .missing: guard entry.definition.isEmpty else { return nil }
            }
            return terms.allSatisfy { term in item.terms.contains { $0.contains(term) } } ? entry : nil
        }
        switch order {
        case .recent: return found
        case .frequent: return found.sorted { $0.hits > $1.hits }
        case .alphabet:
            return found.sorted { $0.word.compare($1.word,options:.caseInsensitive,locale:Locale(identifier:$0.language)) == .orderedAscending }
        }
    }
}

enum RecallResult: Equatable {
    case exact, accents, different, skipped

    static func evaluate(_ reply:String, for entry:Entry, reverse:Bool) -> Self {
        func clean(_ value:String) -> String {
            value.lowercased().precomposedStringWithCanonicalMapping
                .replacingOccurrences(of:"ё",with:"е")
                .trimmingCharacters(in:.punctuationCharacters.union(.whitespacesAndNewlines))
                .split(whereSeparator: \.isWhitespace).joined(separator:" ")
        }
        let typed = clean(reply)
        guard !typed.isEmpty else { return .skipped }
        let expected = reverse ? entry.word : entry.definition
        let accepted = [clean(expected)] + (reverse ? [] : expected.components(separatedBy:CharacterSet(charactersIn:"·;")).map(clean))
        if accepted.contains(typed) { return .exact }
        if reverse && accepted.contains(where:{ WordIndex.normalized($0) == WordIndex.normalized(typed) }) { return .accents }
        return .different
    }
}

struct ReviewRound {
    var counts:[Grade:Int] = [:]
    var difficult:[String] = []
    var scheduled:Bool
    mutating func record(_ grade:Grade,entry:Entry,archive:inout Archive,now:Date) {
        counts[grade,default:0] += 1
        if grade == .again || grade == .difficult { difficult.append(entry.id) }
        if scheduled { archive.practice(entry) { $0.review(grade,now:now) } }
    }
}

enum VocabularyFormat:String,CaseIterable {
    case markdown = "Markdown", json = "JSON"
    var suffix:String { self == .json ? "json" : "md" }
}

struct VocabularyExport {
    private let selectedWords:[Entry]
    let sourceLanguage:String
    let translationLanguage = "ru"
    struct Word:Encodable {
        let word,lemma,translation:String
        let example:String?
        let favorite:Bool
        let lookups:Int
        let practice:Practice
    }
    let entries:[Word]

    init(_ words:[Entry],selected:Set<String>,includeExamples:Bool = false) {
        sourceLanguage = words.first?.language ?? "es"
        selectedWords = words.filter { selected.contains($0.id) }
        entries = selectedWords.map {
            Word(word:$0.word,lemma:$0.lemma,translation:$0.definition,
                 example:includeExamples && !$0.example.isEmpty ? $0.example : nil,
                 favorite:$0.favorite,lookups:$0.hits,practice:$0.progress)
        }
    }
    func data(_ format:VocabularyFormat) throws -> Data {
        if format == .json {
            let transfer = StudyTransfer.export(Archive(words:selectedWords),words:true,grammar:false)
            guard transfer.entries.count == selectedWords.count else { throw StudyTransfer.Invalid.data }
            return try transfer.data()
        }
        func escaped(_ text:String) -> String {
            let plain = text.split(whereSeparator: \.isNewline).joined(separator:" ")
            return plain.map { "\\`*_[]<>#|~&!".contains($0) ? "\\"+String($0) : String($0) }.joined()
        }
        var lines = ["# Habla · \(sourceLanguage.uppercased()) → RU",""]
        for entry in entries {
            lines.append("## " + escaped(entry.word))
            if entry.lemma.lowercased() != entry.word.lowercased() { lines.append("Начальная форма · " + escaped(entry.lemma)) }
            lines += ["",escaped(entry.translation),"","Уровень · " + entry.practice.knowledge.rawValue]
            if let example = entry.example { lines += ["","> " + escaped(example)] }
            lines.append("")
        }
        return Data(lines.joined(separator:"\n").utf8)
    }
}

enum HistoryScope:String,CaseIterable {
    case all = "Все", conversation = "Диалог", movie = "Кино"
    func includes(_ chat:Conversation) -> Bool {
        !chat.captions.isEmpty && (self == .all || (self == .movie) == (chat.media == true))
    }
}

struct HistoryMatches:Hashable {
    let id:UUID
    let positions:[Int]
    static func find(_ query:String, in chats:[Conversation]) async throws -> [UUID:[Int]] {
        let term = WordIndex.normalized(query)
        guard !term.isEmpty else { return [:] }
        var matches = [UUID:[Int]]()
        for chat in chats {
            try Task.checkCancellation()
            for (i,text) in chat.captions.enumerated() {
                if i.isMultiple(of:64) { try Task.checkCancellation() }
                if WordIndex.normalized(text).contains(term) { matches[chat.id,default:[]].append(i) }
            }
        }
        return matches
    }
}
