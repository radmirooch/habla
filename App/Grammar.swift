import Foundation

enum Speaker: String, Codable, CaseIterable {
    case unknown = "Неизвестно", me = "Я", other = "Собеседник"
}

struct GrammarLesson: Codable, Equatable {
    let topic: String
    let correction: String
    let explanation: String
    let prompt: String
    let answer: String
    let transfer: String?
    let transferAnswer: String?

    static func normalized(_ text: String) -> String {
        text.lowercased().precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace).joined(separator:" ")
            .trimmingCharacters(in:.punctuationCharacters)
    }

    func accepts(_ reply:String, second:Bool) -> Bool {
        guard let expected = second ? transferAnswer : answer else { return false }
        let actual = Self.normalized(reply)
        return !actual.isEmpty && actual == Self.normalized(expected)
    }

    static func custom(spoken:String, correction:String, note:String) -> Self? {
        let fixed = correction.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !normalized(fixed).isEmpty, normalized(spoken) != normalized(fixed) else { return nil }
        return Self(topic:"Свои исправления",correction:fixed,explanation:note,
                    prompt:spoken,answer:fixed,transfer:nil,transferAnswer:nil)
    }

    // Narrow suggestions, never automatic diagnoses. Only the owner can
    // confirm the transcript, the speaker and the intended reading.
    static func suggest(_ spoken:String, regional:Bool = true) -> Self? {
        let words = spoken.split(whereSeparator:\.isWhitespace).map(String.init)
        let keys = words.map { $0.lowercased().trimmingCharacters(in:.punctuationCharacters) }
        guard keys.count >= 2, !spoken.contains(where:{ ",;:«»\"".contains($0) }) else { return nil }
        let plural = ["nosotros","nosotras"].contains(keys[0])
        let subject = plural || keys[0] == "yo"
        let verb = (subject ? 1 : 0) + (keys.dropFirst(subject ? 1 : 0).first == "no" ? 1 : 0)
        guard keys.indices.contains(verb), !keys.contains("y"),
              words.prefix(verb).allSatisfy({ $0.last?.isLetter == true }) else { return nil }
        let form = keys[verb]
        let rest = Array(keys.dropFirst(verb+1))
        func lesson(_ topic:String,_ target:String,_ reason:String,_ transfer:String,_ other:String) -> Self {
            let token = words[verb]
            let corrected = token.replacingOccurrences(of:form,with:token.first?.isUppercase == true ? target.capitalized : target,options:.caseInsensitive)
            var sentence = words
            sentence[verb] = corrected
            let fixed = sentence.joined(separator:" ")
            sentence[verb] = token.replacingOccurrences(of:form,with:"___",options:.caseInsensitive)
            return Self(topic:topic,correction:fixed,explanation:reason,prompt:sentence.joined(separator:" "),
                        answer:target,transfer:transfer,transferAnswer:other)
        }
        if ["soy","estoy"].contains(form), !plural {
            if rest.count == 2, rest.last == "años", let age = Int(rest[0]), (1...120).contains(age) {
                return lesson("Возраст с tener","tengo","Возраст по-испански выражают через tener. Для yo нужна форма tengo.",
                              "Mi hermana ___ veinte años. (tener)","tiene")
            }
            if rest.count == 1, ["hambre","sed","sueño","miedo"].contains(rest[0]) {
                return lesson("Состояния с tener","tengo","С hambre, sed, sueño и miedo используют tener. Например, tengo sed — я хочу пить.",
                              "Nosotros ___ hambre. (tener)","tenemos")
            }
        }
        guard subject else { return nil }
        let pronoun = keys[0]
        switch form {
        case "sabe","sabes","sabés","saben","saber","sé","sabemos":
            let right = plural ? "sabemos" : "sé"
            guard right != form else { return nil }
            return lesson("Saber · настоящее время",right,"Для \(pronoun) нужна форма \(right). Знак ударения в sé отличает глагол от местоимения se.",
                          plural ? "Yo no ___ dónde está. (saber)" : "Nosotros ___ la respuesta. (saber)",plural ? "sé" : "sabemos")
        case "tiene","tienes","tenés","tienen","tener","tengo","tenemos":
            let right = plural ? "tenemos" : "tengo"
            guard right != form else { return nil }
            return lesson("Tener · настоящее время",right,"С \(pronoun) глагол tener принимает форму \(right). " + (regional ? "Сравни yo tengo, vos tenés, nosotros tenemos." : "Сравни yo tengo и nosotros tenemos."),
                          "Ella ___ poco tiempo. (tener)","tiene")
        case "es","soy","eres","sos","son","ser","somos":
            let right = plural ? "somos" : "soy"
            guard right != form else { return nil }
            return lesson("Ser · настоящее время",right,"Для представления используй yo soy или nosotros somos." + (regional ? " Форма vos sos тоже правильная." : ""),
                          "Ellas ___ de Chile. (ser)","son")
        case "está","estoy","estás","están","estar","estamos":
            let right = plural ? "estamos" : "estoy"
            guard right != form else { return nil }
            return lesson("Estar · настоящее время",right,"Согласуй estar с подлежащим. Сравни yo estoy и nosotros estamos.",
                          "Ana ___ en casa. (estar)","está")
        default:
            // Only a clearly stated first-person subject. Accept voseo
            // elsewhere and avoid arbitrary sentence-wide substitutions.
            let extra: [(String,String,String,String,String,String)] = [
                ("ir","voy","vamos","vas va van","Nosotras ___ al centro.","vamos"),
                ("hacer","hago","hacemos","haces hacés hace hacen","Yo ___ la cena.","hago"),
                ("querer","quiero","queremos","quieres querés quiere quieren","Mis amigos ___ ir al cine.","quieren"),
                ("poder","puedo","podemos","puedes podés puede pueden","Ella ___ venir el martes.","puede"),
                ("decir","digo","decimos","dices decís dice dicen","Yo siempre ___ la verdad.","digo"),
                ("venir","vengo","venimos","vienes venís viene vienen","Ella ___ de Córdoba.","viene"),
                ("hablar","hablo","hablamos","hablas hablás habla hablan","Ellos ___ español.","hablan"),
                ("vivir","vivo","vivimos","vives vivís vive viven","Ella ___ en Rosario.","vive")
            ]
            for (verb,yo,nos,others,example,answer) in extra {
                let right = plural ? nos : yo
                guard form != right, [verb,yo,nos].contains(form) ||
                        others.split(separator:" ").contains(Substring(form)) else { continue }
                return lesson(verb.capitalized+" · настоящее время",right,
                    "Согласуй глагол с подлежащим. Сравни yo "+yo+" и nosotros "+nos+".",
                    example+" ("+verb+")",answer)
            }
            return nil
        }
    }
}

struct SpeechReview: Codable, Equatable {
    let original:String
    let speaker:Speaker
    let spoken:String?
    let lesson:GrammarLesson?
    var completed = 0
    var due:Date?
}

struct PersonalTask: Identifiable, Hashable {
    let chat:UUID
    let line:Int
    var id:Self { self }
}

extension Conversation {
    func review(_ index:Int) -> SpeechReview? {
        guard media != true, captions.indices.contains(index), let item = reviews?[index],
              item.original == captions[index] else { return nil }
        return item
    }

    mutating func mark(_ index:Int, speaker:Speaker, spoken:String, lesson:GrammarLesson?) {
        guard media != true, captions.indices.contains(index) else { return }
        if speaker == .unknown {
            reviews?[index] = nil
            // An explicit reset also supersedes a pending or completed voice guess.
            if attribution?[index] != nil { attribution?[index] = -1 }
            return
        }
        let verified = spoken.trimmingCharacters(in:.whitespacesAndNewlines)
        guard speaker != .me || !verified.isEmpty else { return }
        let item = SpeechReview(original:captions[index],speaker:speaker,
                                spoken:speaker == .me ? verified : nil,lesson:speaker == .me ? lesson : nil)
        if let old = review(index), old.speaker == speaker, old.spoken == item.spoken, old.lesson == item.lesson { return }
        if reviews == nil { reviews = [:] }
        reviews?[index] = item
    }
}

extension Archive {
    func personalReview(_ key:PersonalTask) -> SpeechReview? {
        guard let review = chats.first(where:{ $0.id == key.chat })?.review(key.line),
              review.speaker == .me, review.lesson != nil else { return nil }
        return review
    }
    var personalTasks:[PersonalTask] {
        chats.flatMap { chat -> [PersonalTask] in
            guard chat.media != true, let reviews = chat.reviews else { return [] }
            return reviews.keys.sorted().compactMap { index in
                guard let item = chat.review(index), item.speaker == .me, item.lesson != nil else { return nil }
                return PersonalTask(chat:chat.id,line:index)
            }
        }
    }
    mutating func finish(_ key:PersonalTask, lesson:GrammarLesson, success:Bool, now:Date = Date()) {
        guard let i = chats.firstIndex(where:{ $0.id == key.chat }),
              var item = personalReview(key), item.lesson == lesson else { return }
        // Opening a lesson early is free practice, not another scheduled review.
        if let due = item.due, due > now { return }
        item.completed = success ? min(4,item.completed+1) : 0
        let days = [0,1,3,7,14][item.completed]
        item.due = now.addingTimeInterval(success ? Double(days)*86400 : 600)
        chats[i].reviews?[key.line] = item
    }
}

// JSON shared with the offline web client. Export personal text only on explicit
// selection. Dialogue identifiers, original transcripts and AI settings stay local.
// Version 2 stores the language of every record. Version 1 files are read as
// Spanish. Both clients write version 2.
struct StudyTransfer: Codable {
    struct Word: Codable {
        var language: String? = nil
        let word, lemma, translation: String
        let favorite: Bool
        let lookups: Int
        let practice: Practice
    }
    struct Lesson: Codable {
        var language: String? = nil
        let role, source, topic, correction, note: String
        let questions: [[String]]
        let due: Date?
        let streak: Int
    }
    static let current = 2
    var version = StudyTransfer.current
    // Only in version 1 files. Version 2 keeps the language per record.
    var sourceLanguage: String? = nil
    var translationLanguage = "ru"
    var entries: [Word] = []
    var lessons: [Lesson]? = nil
    enum Invalid: Error { case data }
    private var fallback: String { sourceLanguage ?? "es" }
    func language(_ word: Word) -> String { word.language ?? fallback }
    func language(_ lesson: Lesson) -> String { lesson.language ?? fallback }

    static func export(_ archive: Archive, words: Bool, grammar: Bool) -> StudyTransfer {
        var out = StudyTransfer()
        if words {
            out.entries = archive.words.compactMap { entry in
                guard !entry.definition.isEmpty else { return nil }
                return Word(language:entry.language,word:entry.word,lemma:entry.lemma,translation:entry.definition,
                            favorite:entry.favorite,lookups:entry.hits,practice:entry.progress)
            }
        }
        if grammar {
            out.lessons = archive.chats.flatMap { chat -> [Lesson] in
                guard chat.media != true, let reviews = chat.reviews else { return [] }
                return reviews.keys.sorted().compactMap { i in
                    guard let item = chat.review(i), item.speaker == .me,
                          let spoken = item.spoken, let lesson = item.lesson else { return nil }
                    var q = [[lesson.prompt,lesson.answer]]
                    if let other = lesson.transfer, let answer = lesson.transferAnswer { q.append([other,answer]) }
                    return Lesson(language:chat.language,role:"me",source:spoken,topic:lesson.topic,correction:lesson.correction,
                                  note:lesson.explanation,questions:q,due:item.due,streak:item.completed)
                }
            }
        }
        return out
    }
    func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(self)
        _ = try Self.decode(bytes)
        return bytes
    }
    static func decode(_ data: Data) throws -> StudyTransfer {
        guard data.count <= 5_000_000 else { throw Invalid.data }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let pack = try decoder.decode(StudyTransfer.self,from:data)
        guard (1...current).contains(pack.version), pack.translationLanguage == "ru",
              pack.version > 1 || (pack.sourceLanguage ?? "es") == "es",
              pack.sourceLanguage.map(Lexicon.validCode) ?? true,
              pack.entries.count <= 20000, (pack.lessons?.count ?? 0) <= 2000 else { throw Invalid.data }
        guard pack.entries.allSatisfy({ Lexicon.validCode(pack.language($0)) }),
              (pack.lessons ?? []).allSatisfy({ Lexicon.validCode(pack.language($0)) }) else { throw Invalid.data }
        func valid(_ text:String,_ max:Int) -> Bool {
            !GrammarLesson.normalized(text).isEmpty && text.utf16.count <= max
        }
        for w in pack.entries {
            guard valid(w.word,120), w.lemma.utf16.count <= 200, valid(w.translation,600),
                  (0...1_000_000).contains(w.lookups),(0...1_000_000).contains(w.practice.attempts),
                  (0...180).contains(w.practice.interval) else { throw Invalid.data }
        }
        for l in pack.lessons ?? [] {
            guard l.role == "me", valid(l.source,500),valid(l.topic,800),valid(l.correction,800),
                  GrammarLesson.normalized(l.correction) != GrammarLesson.normalized(l.source),
                  l.note.utf16.count <= 800,(0...4).contains(l.streak),
                  (1...2).contains(l.questions.count),
                  l.questions.allSatisfy({$0.count == 2 && valid($0[0],800) && valid($0[1],800)})
            else { throw Invalid.data }
        }
        return pack
    }

    struct Additions {
        var words:[Entry] = []
        var lessons:[Conversation] = []
        var empty:Bool { words.isEmpty && lessons.isEmpty }
    }
    func additions(to archive:Archive) -> Additions {
        var added = Additions()
        var keys = Set(archive.words.map { $0.language + "\u{1}" + GrammarLesson.normalized($0.word) })
        for w in entries {
            let code = language(w)
            let key = GrammarLesson.normalized(w.word)
            guard keys.insert(code + "\u{1}" + key).inserted else { continue }
            added.words.append(Entry(word:key,lemma:w.lemma,meaning:w.translation,study:w.practice,
                                     example:"",source:nil,favorite:w.favorite,hits:w.lookups,lang:code))
        }
        var existing = Set<[String]>()
        for chat in archive.chats {
            for i in chat.reviews?.keys.sorted() ?? [] {
                guard let r = chat.review(i), r.speaker == .me,
                      let spoken = r.spoken, let lesson = r.lesson else { continue }
                existing.insert([chat.language] + [spoken,lesson.correction].map(GrammarLesson.normalized))
            }
        }
        for l in lessons ?? [] {
            let code = language(l)
            guard l.role == "me", existing.insert([code] + [l.source,l.correction].map(GrammarLesson.normalized)).inserted else { continue }
            let first = l.questions[0], other = l.questions.dropFirst().first
            let lesson = GrammarLesson(topic:l.topic,correction:l.correction,explanation:l.note,
                                       prompt:first[0],answer:first[1],transfer:other?[0],transferAnswer:other?[1])
            var c = Conversation(studyPhrase:l.source,lang:code)
            c.mark(0,speaker:.me,spoken:l.source,lesson:lesson)
            c.reviews?[0]?.completed = l.streak
            c.reviews?[0]?.due = l.due
            added.lessons.append(c)
        }
        return added
    }
}
