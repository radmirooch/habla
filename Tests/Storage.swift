import Foundation

// Synthetic files only, in HABLA_OUT (default .build/mac-r). Never the owner's data folder.
enum StorageChecks {
    @MainActor static func run() throws {
        let fm = FileManager.default
        let out = URL(fileURLWithPath:ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r")
        let root = out.appendingPathComponent("storage-" + UUID().uuidString)
        defer { try? fm.removeItem(at:root) }
        let data = URL(fileURLWithPath:"Data")

        // v1 → v2 with backup of the original bytes.
        let v1dir = root.appendingPathComponent("v1")
        try fm.createDirectory(at:v1dir,withIntermediateDirectories:true)
        let v1 = v1dir.appendingPathComponent("History.json")
        let legacy = Data(#"{"chats":[{"id":"6E1C2D4B-0000-4000-8000-000000000001","date":700000000,"backend":"TinyASR","locale":"es_ES","lines":["Hola, ¿cómo estás?"]}],"words":[{"word":"hola","lemma":"hola","meaning":"привет","example":"Hola, ¿cómo estás?","favorite":false,"hits":1}]}"#.utf8)
        try legacy.write(to:v1)
        let loaded = try HistoryStore.load(v1)
        precondition(loaded.migrated && !loaded.readOnly)
        precondition(loaded.archive.chats[0].lang == "es" && loaded.archive.words[0].lang == "es")
        let backup = HistoryStore.backupURL(v1,schema:1)
        do { let ok = try Data(contentsOf:backup) == legacy; precondition(ok) }
        try Data("stale".utf8).write(to:backup)
        _ = try HistoryStore.load(v1)
        let refreshed = try Data(contentsOf:backup)
        precondition(refreshed == legacy)
        let session = Session(history:v1,resources:data)
        let working = v1dir.appendingPathComponent("History.v2.json")
        precondition(!session.readOnly && session.archive.chats.count == 1)
        let rewritten = try JSONSerialization.jsonObject(with:Data(contentsOf:working)) as! [String:Any]
        precondition(rewritten["schema"] as? Int == 2)
        precondition(((rewritten["words"] as! [[String:Any]])[0])["lang"] as? String == "es")
        let unchanged = try Data(contentsOf:v1)
        precondition(unchanged == legacy && !fm.fileExists(atPath:backup.path))
        try Data(#"{"words":[],"chats":[]}"#.utf8).write(to:v1)
        let again = Session(history:v1,resources:data)
        precondition(again.archive.chats.count == 1)
        let preview = root.appendingPathComponent("Habla Preview")
        try fm.createDirectory(at:preview,withIntermediateDirectories:true)
        let source = preview.appendingPathComponent("History.json")
        let separate = Archive(chats:[Conversation(backend:.tiny,locale:"en",lines:["Hello"],lang:"en")])
        try HistoryStore.write(separate,to:source)
        again.importHistory(source)
        again.importHistory(source)
        precondition(again.archive.chats.count == 2 && fm.fileExists(atPath:source.path))
        var revision = separate
        revision.chats[0].append("More")
        try HistoryStore.write(revision,to:source)
        again.importHistory(source)
        again.importHistory(source)
        precondition(again.archive.chats.count == 3)
        print("PASS · separate v2 file, refreshed backup, rollback and preview import")

        // A newer schema opens read only and is never overwritten.
        let v9dir = root.appendingPathComponent("v99")
        try fm.createDirectory(at:v9dir,withIntermediateDirectories:true)
        let v9 = v9dir.appendingPathComponent("History.json")
        let future = Data(#"{"schema":99,"chats":[],"words":[],"future":{"x":1}}"#.utf8)
        try future.write(to:v9)
        let reader = Session(history:v9,resources:data)
        precondition(reader.readOnly && reader.message != nil)
        reader.archive.words.append(Entry(word:"x",lemma:"x",meaning:"x",example:"",source:nil,lang:"es"))
        precondition(reader.archive.words.isEmpty)
        reader.save()
        do { let ok = try Data(contentsOf:v9) == future; precondition(ok) }
        print("PASS · newer schema is read only")

        // A damaged working file must survive loading, edits, save and quit.
        let damagedDir = root.appendingPathComponent("damaged")
        try fm.createDirectory(at:damagedDir,withIntermediateDirectories:true)
        let damaged = damagedDir.appendingPathComponent("History.v2.json")
        for json in [
            "{", "{}", #"{"schema":2,"words":[]}"#, #"{"schema":2,"chats":[]}"#,
            #"{"schema":2,"chats":null,"words":[]}"#, #"{"schema":2,"chats":[],"words":null}"#,
            #"{"schema":2,"chats":{},"words":[]}"#, #"{"schema":2,"chats":[],"words":[{}]}"#,
            #"{"schema":0,"chats":[],"words":[]}"#, #"{"schema":null,"chats":[],"words":[]}"#
        ] {
            let original = Data(json.utf8)
            try original.write(to:damaged)
            let locked = Session(history:damaged,resources:data)
            precondition(locked.readOnly && locked.message?.contains("только для чтения") == true)
            locked.archive = separate
            precondition(locked.archive.chats.isEmpty)
            locked.save()
            locked.close()
            let after = try Data(contentsOf:damaged)
            precondition(after == original)
        }
        print("PASS · damaged v2 history stays read only and byte-identical")

        // Retention removes old transcripts, keeps words and study phrases.
        let now = Date()
        var old = Conversation(backend:.tiny,locale:"es",lines:["Antiguo."]); old.date = now.addingTimeInterval(-10*86400)
        var fresh = Conversation(backend:.tiny,locale:"es",lines:["Nuevo."]); fresh.date = now.addingTimeInterval(-86400)
        var study = Conversation(studyPhrase:"Yo no sé."); study.date = now.addingTimeInterval(-90*86400)
        var archive = Archive(chats:[old,fresh,study],words:[Entry(word:"antiguo",lemma:"antiguo",meaning:"старый",example:"Antiguo.",source:old.id,lang:"es")])
        precondition(archive.purge(before:Retention.week.cutoff(now)!,examples:true,keep:nil) == 1)
        precondition(archive.chats.map(\.id) == [fresh.id,study.id] && archive.words[0].example.isEmpty && archive.words[0].source == nil)
        var keepQuote = Archive(chats:[old],words:[Entry(word:"antiguo",lemma:"antiguo",meaning:"старый",example:"Antiguo.",source:old.id,lang:"es")])
        precondition(keepQuote.purge(before:Retention.session.cutoff(now)!,examples:false,keep:nil) == 1 && keepQuote.words[0].example == "Antiguo.")
        precondition(Retention.forever.cutoff(now) == nil && Archive(chats:[old]).expired(before:now,keep:old.id).isEmpty)
        print("PASS · retention: 7 days, until close, forever, words stay")

        // Languages from the manifest and per-language dictionaries.
        let catalog = PackCatalog(resources:data)
        precondition(["es","en"].allSatisfy { catalog.pack($0) != nil } && catalog.vad != nil)
        precondition(catalog.pack("es")!.has(.grammar) && !catalog.pack("en")!.has(.grammar))
        let english = try Lexicon(directory:data,language:"en")
        precondition(english.from == "en" && english.items.count > 1000)
        let tapped = english.lookup("The house is big.",at:1,source:nil)
        precondition(tapped.last?.lang == "en" && tapped.last?.word == "house" && !(tapped.last?.meaning ?? "").isEmpty)
        let model = catalog.pack("en")!.model!
        do { let ok = try PackImport.languages(model:model,vad:catalog.vad!).contains("en"); precondition(ok) }
        var mixed = Archive()
        mixed.record(Entry(word:"no",lemma:"no",meaning:"нет",example:"",source:nil,lang:"es"),star:false)
        mixed.record(Entry(word:"no",lemma:"no",meaning:"нет (англ.)",example:"",source:nil,lang:"en"),star:false)
        mixed.record(Entry(word:"No",lemma:"no",meaning:"нет",example:"",source:nil,lang:"es"),star:false)
        precondition(mixed.words.count == 2 && mixed.words(in:"es")[0].hits == 2 && mixed.words(in:"en").count == 1)
        precondition(Set(mixed.words.map(\.id)).count == 2)
        let memory = Session(history:nil,resources:data)
        let previousRetention = memory.retention
        memory.retention = .session
        memory.archive.chats = [fresh]
        memory.current = fresh.id
        memory.phase = .live
        memory.close()
        precondition(memory.archive.chats.isEmpty && memory.current == nil)
        memory.retention = previousRetention
        memory.archive = mixed
        memory.select(language:"en")
        precondition(memory.language == "en" && memory.dictionary?.from == "en" && memory.glossary.saved["no"]?.meaning == "нет (англ.)")
        let spanish = memory.lookup("no",at:0,source:nil,code:"es")
        precondition(spanish.last?.language == "es")
        let unknown = memory.lookup("bonjour",at:0,source:nil,code:"zz")
        precondition(unknown.last?.language == "zz" && unknown.last?.meaning == "")
        memory.select(language:"es")
        precondition(memory.dictionary?.from == "es" && memory.glossary.saved["no"]?.meaning == "нет")
        print("PASS · manifest languages, en dictionary, model languages, words keyed by language")

        // User dictionary: checked before copying, removable.
        let userRoot = root.appendingPathComponent("user")
        try fm.createDirectory(at:userRoot,withIntermediateDirectories:true)
        let good = root.appendingPathComponent("fr.json")
        try Data(#"{"habla_dictionary":1,"from":"fr","to":"ru","name":"Тест","license":"CC0","entries":{"Maison":["maison","дом"]}}"#.utf8).write(to:good)
        let bad = root.appendingPathComponent("bad.json")
        try Data(#"{"habla_dictionary":1,"from":"fr","to":"en","entries":{"a":["a","b"]}}"#.utf8).write(to:bad)
        precondition((try? PackImport.dictionary(bad,root:userRoot,packs:UserPacks())) == nil)
        precondition((try? Lexicon.parse(Data(#"{"a":["a","б"]}"#.utf8))) == nil)
        precondition(!fm.fileExists(atPath:userRoot.appendingPathComponent("Packs.json").path))
        let extended = try Lexicon.parse(Data(#"{"habla_dictionary":1,"from":"fr","to":"ru","entries":{"Bon  JOUR":["jour","день",1]}}"#.utf8))
        precondition(extended.items["bon jour"] == ["jour","день"])
        precondition(PackImport.modelLimit == 300_000_000)
        let packs = try PackImport.dictionary(good,root:userRoot,packs:UserPacks())
        let withFrench = PackCatalog(resources:data,userRoot:userRoot,user:UserPacks.load(userRoot))
        let french = withFrench.pack("fr")!
        precondition(french.customDictionary && french.model == nil && french.features.isEmpty)
        do { let ok = try Lexicon(url:french.dictionary!,from:"fr").lookup("La maison",at:1,source:nil).last?.meaning == "дом"; precondition(ok) }
        let installedFile = french.dictionary!
        let aside = root.appendingPathComponent("aside.json")
        try fm.moveItem(at:installedFile,to:aside)
        precondition((try? PackImport.remove(dictionary:packs.dictionaries[0].file,root:userRoot,packs:packs)) == nil)
        try fm.moveItem(at:aside,to:installedFile)
        precondition(UserPacks.load(userRoot) == packs)
        let removed = try PackImport.remove(dictionary:packs.dictionaries[0].file,root:userRoot,packs:packs)
        precondition(removed.dictionaries.isEmpty && PackCatalog(resources:data,userRoot:userRoot,user:UserPacks.load(userRoot)).pack("fr") == nil)
        let override = root.appendingPathComponent("en.json")
        try Data(#"{"habla_dictionary":1,"from":"en","to":"ru","entries":{"house":["house","мой перевод"]}}"#.utf8).write(to:override)
        var custom = try PackImport.dictionary(override,root:userRoot,packs:removed)
        custom.models = [.init(file:"custom.tzf",name:"Custom",languages:["en"],bytes:1)]
        let combined = PackCatalog(resources:data,userRoot:userRoot,user:custom)
        let merged = combined.lexicon("en")!
        precondition(merged.items.count >= english.items.count && merged.items["house"]?.last == "мой перевод")
        precondition(combined.pack("en")?.customModel == false)
        custom.preferredModels = ["en":"custom.tzf"]
        precondition(PackCatalog(resources:data,userRoot:userRoot,user:custom).pack("en")?.customModel == true)
        print("PASS · user dictionary import, validation, merge, removal and model selection")

        // Study transfer: version 1 is Spanish, version 2 keeps the language per record.
        let v1file = Data(#"{"version":1,"sourceLanguage":"es","translationLanguage":"ru","entries":[{"word":"casa","lemma":"casa","translation":"дом","favorite":false,"lookups":1,"practice":{"knowledge":"Новое","scheduled":true,"interval":0,"attempts":0}}]}"#.utf8)
        let first = try StudyTransfer.decode(v1file)
        let added = first.additions(to:Archive())
        precondition(added.words.count == 1 && added.words[0].lang == "es")
        var both = Archive(words:[Entry(word:"house",lemma:"house",meaning:"дом",example:"",source:nil,lang:"en")])
        both.words += added.words
        let v2 = StudyTransfer.export(both,words:true,grammar:false)
        let bytes = try v2.data()
        let json = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
        precondition(json["version"] as? Int == 2 && json["sourceLanguage"] == nil)
        precondition((json["entries"] as! [[String:Any]]).compactMap { $0["language"] as? String }.sorted() == ["en","es"])
        let back = try StudyTransfer.decode(bytes).additions(to:Archive(words:[Entry(word:"casa",lemma:"casa",meaning:"дом",example:"",source:nil,lang:"en")]))
        // "casa" already exists in English only, so the Spanish one is still new.
        precondition(back.words.count == 2 && Set(back.words.map { $0.language + ":" + $0.word }) == ["en:house","es:casa"])
        precondition((try? StudyTransfer.decode(Data(#"{"version":3,"translationLanguage":"ru","entries":[]}"#.utf8))) == nil)
        precondition((try? StudyTransfer.decode(Data(#"{"version":1,"sourceLanguage":"en","translationLanguage":"ru","entries":[]}"#.utf8))) == nil)
        print("PASS · study transfer v1 as es, v2 with language per entry")
    }
}
