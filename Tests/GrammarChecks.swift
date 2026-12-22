import Foundation

enum GrammarChecks {
    static func run() throws {
        // Build API payloads locally. No DNS lookup, network or actual key.
        for invalid in ["http://teacher.test/","https://a:b@teacher.test/","https://teacher.test/?key=example","file:///tmp/f"] {
            precondition((try? TeacherAPI(address:invalid,model:"test",token:"")) == nil)
        }
        let teacher = try TeacherAPI(address:"https://teacher.test/v1/chat/completions",model:"test",token:"sample-token")
        let history = (0..<22).map { TeacherAPI.Message(role:$0%2 == 0 ? "user" : "assistant",content:"private-\($0)") }
        let localA = try TeacherAPI(address:"http://localhost:11434/v1",model:"a",token:"")
        let localB = try TeacherAPI(address:"http://localhost:1234/v1",model:"a",token:"")
        precondition(AssistantProvider.openAICompatible(localA).recipient != AssistantProvider.openAICompatible(localB).recipient)
        // The same examples as in Tools/web/model-test.mjs.
        let shared = try! JSONDecoder().decode([[String?]].self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/grammar.json")))
        for pair in shared { precondition(GrammarLesson.suggest(pair[0]!)?.correction == pair[1],pair[0]!) }
        print("PASS · common learner mistakes, no alarm on correct phrases · \(shared.count)")
        precondition(GrammarLesson.suggest("Yo sos.",regional:false)?.explanation.contains("vos") == false)
        let query = try teacher.request("Yo no sabe.",history:history,grammar:true)
        let body = String(decoding:query.httpBody!,as:UTF8.self)
        precondition(!body.contains("private-") && !body.contains("sample-token") && body.contains("Yo no sabe."))
        precondition(query.httpMethod == "POST" && query.value(forHTTPHeaderField:"Authorization") == "Bearer sample-token")
        let chatRequest = try teacher.request("Hola",history:history,grammar:false)
        let json = try JSONSerialization.jsonObject(with:chatRequest.httpBody!) as! [String:Any]
        let sent = json["messages"] as! [[String:String]]
        precondition(sent.count == 12 && sent[1]["content"] == "private-12" && sent.last?["content"] == "Hola")
        let proposed = try TeacherAPI.lesson(#"{"topic":"Saber","correction":"Yo no sé.","note":"Используй sé","prompt":"Ella ___ bailar.","answer":"sabe"}"#,source:"Yo no sabe.")
        precondition(proposed?.accepts("Yo no sé",second:false) == true && proposed?.accepts("sabe",second:true) == true)
        let none = try TeacherAPI.lesson(#"{"correct":true}"#,source:"Vos tenés.")
        precondition(none == nil)
        for bad in ["{}",#"{"topic":"x","correction":"Yo sé.","note":"x","prompt":"___ ___","answer":"sé"}"#] {
            do {
                _ = try TeacherAPI.lesson(bad,source:"Yo sabe.")
                preconditionFailure("Invalid exercise accepted")
            } catch TeacherAPI.Failure.malformed {}
        }
        print("PASS · tutor request scope, context limit, token isolation and structured grammar")
        let examples = [
            ("Yo no sabe dónde está.", "Yo no sé dónde está.", "sé","sabemos"),
            ("Nosotros tiene tiempo.", "Nosotros tenemos tiempo.", "tenemos","tiene"),
            ("Yo es estudiante.", "Yo soy estudiante.", "soy","son"),
            ("Yo está en casa.", "Yo estoy en casa.", "estoy","está"),
            ("Soy 28 años.", "Tengo 28 años.", "tengo","tiene"),
            ("Estoy hambre.", "Tengo hambre.", "tengo","tenemos")
        ]
        for (source,fixed,answer,other) in examples {
            let lesson = GrammarLesson.suggest(source)!
            precondition(lesson.correction == fixed && lesson.prompt.contains("___"))
            precondition(lesson.accepts(answer.uppercased(),second:false))
            precondition(lesson.accepts(other,second:true) && !lesson.accepts("?",second:true))
        }
        for line in ["Vos tenés razón.","Vos sos de acá.","¿Vos sabés?", "Yo no sé.", "Yo sé que tiene tiempo.", "Yo y él somos amigos.", "Yo, ¿sabe?", "Nosotras estamos aquí.", "Yo estoy bien.", "Soy estudiante.", "No tengo hambre."] {
            precondition(GrammarLesson.suggest(line) == nil,line)
        }
        print("PASS · six grammar topics, voseo, correct speech and second exercises")
        for (utterance,correct) in [("Yo no puede ir.","Yo no puedo ir."),("Nosotras quiere comer.","Nosotras queremos comer."),
            ("Yo vas a casa.","Yo voy a casa."),("Nosotros hace café.","Nosotros hacemos café."),
            ("Yo dice eso.","Yo digo eso."),("Yo venís mañana.","Yo vengo mañana."),
            ("Yo habla español.","Yo hablo español."),("Nosotros vivo acá.","Nosotros vivimos acá.")] {
            precondition(GrammarLesson.suggest(utterance)?.correction == correct)
            precondition(GrammarLesson.suggest(correct) == nil)
        }
        for ok in ["Vos podés venir.","Vos hacés café.","¿Vos venís mañana?","Yo. Habla con ella."] {
            precondition(GrammarLesson.suggest(ok) == nil)
        }
        print("PASS · eight everyday verb patterns and regional forms")
        let lesson = GrammarLesson.suggest("Yo no sabe.")!
        precondition(!lesson.accepts("se",second:false))
        precondition(GrammarLesson.custom(spoken:"Hola",correction:"hola.",note:"") == nil)
        let own = GrammarLesson.custom(spoken:"Me gusta los libros",correction:"Me gustan los libros.",note:"Множественное число")!
        precondition(own.accepts("ME GUSTAN LOS LIBROS",second:false) && own.transfer == nil)
        let chat = Conversation(backend:.tiny,locale:"es",lines:["Yo no sé. ¿Cómo estás?"])
        var film = chat
        film.id = UUID()
        film.media = true
        film.mark(0,speaker:.me,spoken:"Yo no sabe.",lesson:lesson)
        precondition(film.review(0) == nil)
        var archive = Archive(chats:[chat,film])
        precondition(archive.personalTasks.isEmpty)
        archive.chats[0].mark(0,speaker:.other,spoken:"Yo no sabe.",lesson:lesson)
        precondition(archive.personalTasks.isEmpty && archive.chats[0].review(0)?.spoken == nil)
        archive.chats[0].mark(0,speaker:.me,spoken:"Yo no sabe.",lesson:nil)
        precondition(archive.personalTasks.isEmpty)
        archive.chats[0].mark(0,speaker:.me,spoken:"Yo no sabe.",lesson:lesson)
        archive.words = [Entry(word:"prueba",lemma:"prueba",meaning:"проверка",example:"private example",source:chat.id)]
        let pack = StudyTransfer.export(archive,words:true,grammar:true)
        let bytes = try pack.data()
        let plain = String(decoding:bytes,as:UTF8.self)
        precondition(!plain.contains("private example") && !plain.contains(chat.id.uuidString))
        let incoming = try StudyTransfer.decode(bytes)
        let delta = incoming.additions(to:Archive())
        precondition(delta.words.count == 1 && delta.lessons.count == 1)
        let imported = Archive(chats:delta.lessons,words:delta.words)
        precondition(incoming.additions(to:imported).empty && imported.personalTasks.count == 1)
        precondition(imported.chats.first?.studyPhrase == true)
        let serialized = try JSONEncoder().encode(imported)
        let restored = try JSONDecoder().decode(Archive.self,from:serialized)
        precondition(restored.personalTasks.count == 1)
        precondition(StudyTransfer.export(archive,words:true,grammar:false).lessons == nil)
        let forged = Data(plain.replacingOccurrences(of:"\"me\"",with:"\"other\"").utf8)
        precondition((try? StudyTransfer.decode(forged)) == nil)
        let output = URL(fileURLWithPath:ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r")
        try bytes.write(to:output.appendingPathComponent("mac-transfer.json"))
        print("PASS · personal study transfer, no history, duplicate protection and author check")
        if let path = ProcessInfo.processInfo.environment["HABLA_WEB_TEST_PACK"] {
            let web = try StudyTransfer.decode(Data(contentsOf:URL(fileURLWithPath:path)))
            let pending = web.additions(to:Archive())
            precondition(pending.words.count == 1 && pending.lessons.count == 1)
            let w = pending.words[0].progress
            precondition(w.scheduled && w.knowledge == .known && w.interval == 5 && w.attempts == 1)
            precondition(w.last == Date(timeIntervalSince1970:1730053300))
            let importedLesson = pending.lessons[0].review(0)!
            precondition(importedLesson.completed == 3 && importedLesson.due == w.last)
            print("PASS · web → native due dates, word level and grammar streak")
        }
        // Own meaning from the phone survives a tap, a built-in one follows the dictionary.
        var tapped = Archive(words:[Entry(word:"razón",lemma:"razón",meaning:"довод в споре",example:"",source:nil)])
        tapped.recordLookup([Entry(word:"razón",lemma:"razón",meaning:"причина",example:"Tenías razón.",source:chat.id)])
        precondition(tapped.words.count == 1 && tapped.words[0].definition == "довод в споре")
        tapped = Archive(words:[Entry(word:"razón",lemma:"razón",meaning:"старое",example:"Tenías razón.",source:chat.id)])
        tapped.recordLookup([Entry(word:"razón",lemma:"razón",meaning:"причина",example:"Tenías razón.",source:chat.id)])
        precondition(tapped.words[0].definition == "причина")
        // One long record does not block the rest, two exercises stay two.
        var long = StudyTransfer.export(Archive(words:[Entry(word:"a",lemma:"a",meaning:String(repeating:"я",count:601),example:"",source:nil),Entry(word:"b",lemma:"b",meaning:"б",example:"",source:nil)]),words:true,grammar:false)
        precondition(long.dropInvalid() == 1 && long.entries.map(\.word) == ["b"] && (try? long.data()) != nil)
        var twin = pack
        let first = twin.lessons![0]
        twin.lessons!.append(StudyTransfer.Lesson(language:first.language,role:"me",source:first.source,topic:"Другое",correction:first.correction,note:"своё",questions:first.questions,due:nil,streak:0,attempts:3))
        let both = twin.additions(to:Archive())
        precondition(both.lessons.count == 2 && both.lessons[1].review(0)?.attempts == 3)
        precondition(twin.additions(to:Archive(chats:both.lessons)).lessons.isEmpty && Lexicon.validCode("zh-Hant-TW"))
        let affix = StudyTransfer.export(Archive(words:[Entry(word:"mente",lemma:"mente",meaning:"ум",example:"",source:nil),Entry(word:"-mente",lemma:"-mente",meaning:"суффикс",example:"",source:nil)]),words:true,grammar:false)
        precondition(affix.additions(to:Archive()).words.map(\.word) == ["mente","-mente"] && StudyTransfer.wordKey("¿Qué tal?") == "qué tal")
        var plainChat = chat
        plainChat.mark(0,speaker:.me,spoken:"Yo no sabe.",lesson:lesson)
        plainChat.reviews?[0]?.attempts = 3
        var aged = Archive(chats:[plainChat])
        aged.purge(before:Date.distantFuture,examples:false,keep:nil)
        precondition(aged.chats.last?.review(0)?.attempts == 3)
        let forms = try Lexicon.parse(Data(#"{"habla_dictionary":1,"from":"es","to":"ru","entries":{"Lima":["Lima","Лима"],"lima":["lima","лайм"]}}"#.utf8))
        precondition(forms.wordPair("lima")?.last == "Лима · лайм")
        print("PASS · own meanings, long records, twin exercises, attempts, language codes")
        archive.words = []
        let key = PersonalTask(chat:chat.id,line:0)
        precondition(archive.personalTasks == [key] && archive.chats[0].captions[0] == "Yo no sé.")
        let now = Date(timeIntervalSince1970:1000000)
        archive.finish(key,lesson:lesson,success:false,now:now)
        precondition(archive.personalReview(key)?.due == now.addingTimeInterval(600))
        archive.finish(key,lesson:lesson,success:true,now:now.addingTimeInterval(600))
        precondition(archive.personalReview(key)?.completed == 1)
        archive.finish(key,lesson:lesson,success:true,now:now.addingTimeInterval(700))
        precondition(archive.personalReview(key)?.completed == 1)
        var expired = archive
        expired.purge(before:.distantFuture,examples:true,keep:nil)
        precondition(expired.chats.count == 1 && expired.chats[0].studyPhrase == true)
        precondition(expired.chats[0].lines == ["Yo no sabe."] && expired.chats[0].review(0)?.completed == 1)
        let cleaned = try JSONEncoder().encode(expired)
        precondition(!String(decoding:cleaned,as:UTF8.self).contains("Cómo estás"))
        let encoded = try JSONEncoder().encode(archive)
        var copy = try JSONDecoder().decode(Archive.self,from:encoded)
        precondition(copy.personalReview(key) == archive.personalReview(key))
        copy.chats[0].mark(0,speaker:.unknown,spoken:"",lesson:nil)
        precondition(copy.personalTasks.isEmpty && copy.chats[0].review(0) == nil)
        copy.chats[0].mark(0,speaker:.me,spoken:"Me gusta los libros",lesson:own)
        copy.finish(key,lesson:lesson,success:true)
        precondition(copy.personalReview(key)?.completed == 0)
        copy.remove(chat.id,examples:false)
        let remaining = try JSONEncoder().encode(copy)
        precondition(copy.personalTasks.isEmpty && !String(decoding:remaining,as:UTF8.self).contains("libros"))
        print("PASS · speaker verification, film exclusion, scheduling, persistence, retraction and deletion")
    }
}
