import Foundation
import AVFoundation
@main struct Checks {
    @MainActor static func main() async throws {
        try GrammarChecks.run()
        let pump = TranslationPump()
        var visible = [String]()
        @MainActor func feed(_ text:String,final:Bool = false,scope:String = "a") {
            let r = SubtitleRequest(text:text,partial:!final,enabled:true)
            pump.submit(r,scope:scope,translate:{ word in
                try? await Task.sleep(for:.milliseconds(45))
                return word
            }) { _,reply in visible.append(reply ?? "ERROR") }
        }
        var text = "Hola"
        for _ in 0..<18 {
            feed(text)
            text += " más"
            try await Task.sleep(for:.milliseconds(25))
        }
        precondition(!visible.isEmpty && visible.count < 10)
        feed("Final.",final:true)
        try await Task.sleep(for:.milliseconds(120))
        precondition(visible.last == "Final.")
        feed("Antigua.",final:true)
        try await Task.sleep(for:.milliseconds(10))
        feed("Nueva.",final:true,scope:"b")
        try await Task.sleep(for:.milliseconds(120))
        precondition(visible.last == "Nueva." && !visible.contains("Antigua."))
        feed("Cancelar.",final:true)
        pump.stop()
        try await Task.sleep(for:.milliseconds(75))
        precondition(visible.last == "Nueva.")
        print("PASS · streaming drafts, final priority, late reply rejection, stop")
        precondition(HistoryLocation.relativePath == "Habla/History.v2.json")
        try StorageChecks.run()
        print("PASS · one data folder, schema 2 migration with backup, newer schema read only, retention, languages")
        let resources = URL(fileURLWithPath:"Data")
        let dict = try Lexicon(directory:resources)
        for id in ["es-AR","es-ES","es-MX"] {
            let regional=PackCatalog(resources:resources).lexicon("es",dialect:id)!
            precondition(dict.items.keys.allSatisfy { regional.items[$0] != nil })
            precondition(regional.items["caminábamos"]?.first=="caminar")
            precondition(regional.items["había"]?.last?.contains("было")==true)
            if id=="es-AR" { precondition(regional.items["plata"]?.last=="деньги · серебро") }
        }
        for (lang,key,form,sense) in [("es","escribirle","escribir","ему, ей"),
                                      ("en","whose","whose","чей"),
                                      ("it","dell’acqua","acqua","вода"),
                                      ("pt","comprá-lo","comprar","купить")] {
            let book=PackCatalog(resources:resources).lexicon(lang)!
            let pair=book.wordPair(key)!
            precondition(pair.first==form && pair.last!.contains(sense))
            precondition(Glossary(book,[]).phrase(key)==pair.last)
            precondition(book.lookup(key,at:0,source:nil).first?.lemma==form)
        }
        let phrase = "no te hagas problema"
        let built = PackCatalog(resources:resources)
        precondition(built.lexicon("es")?.items[phrase] == nil)
        precondition(built.lexicon("es",dialect:"es-AR")?.items[phrase]?.last == "не переживай")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root.appendingPathComponent("Dictionaries"),withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let own = Data(#"{"no te hagas problema":["no te hagas problema","не волнуйся"]}"#.utf8)
        try own.write(to:root.appendingPathComponent("Dictionaries/test.json"))
        let packs = UserPacks(dictionaries:[.init(file:"test.json",name:"Test",from:"es",to:"ru",entries:1)])
        let importedCatalog = PackCatalog(resources:resources,userRoot:root,user:packs)
        precondition(importedCatalog.lexicon("es",dialect:"es-AR")?.items[phrase]?.last == "не волнуйся")
        print("PASS · base dictionary, selected dialect, user override")
        let restaurant = "Entonces nos encontramos mañana a las ocho en la puerta del restaurante,"
        let dinner = Conversation(backend:.tiny,locale:"es",lines:[restaurant + " ¿te parece bien?"])
        precondition(dinner.sentences.filter(\.last).map(\.text) == [restaurant,"¿te parece bien?"])
        precondition(dinner.sentences.first?.last == false)
        precondition(Glossary(dict,[]).phrase("¿te parece bien?") == nil)
        let line = "Me di cuenta de que tenías razón."
        let c = Conversation(backend:.tiny,locale:"es",lines:[line])
        var film = Conversation(backend:.tiny,locale:"es",lines:(0...8).map { "Texto \($0)." })
        let frozen = RecentPhrases(chat:film,visible:film.captions[6],index:6,partial:false)!
        film.append("Nuevo texto.")
        precondition(frozen.source == film.id && frozen.lines.count == 6 && frozen.lines.first == "Texto 1." && frozen.lines.last == "Texto 6.")
        precondition(RecentPhrases(chat:nil,visible:line,index:2,partial:true)?.lines == [line])
        precondition(RecentPhrases(chat:film,visible:"",index:0,partial:false) == nil)
        print("PASS · frozen movie context, delayed playback, demo isolation")
        film.media = true
        let repeated = Conversation(backend:.apple,locale:"es",lines:["Ven aquí. ¿Quieres café?", "Otro café."])
        let matches = try await HistoryMatches.find(" CAFE ",in:[film,repeated])
        precondition(matches[film.id] == nil && matches[repeated.id] == [1,2])
        precondition(HistoryScope.movie.includes(film) && !HistoryScope.movie.includes(repeated))
        precondition(HistoryScope.conversation.includes(repeated) && !HistoryScope.conversation.includes(film))
        precondition(!HistoryScope.all.includes(Conversation(backend:.tiny,locale:"es")))
        let blank = try await HistoryMatches.find(" ",in:[repeated])
        precondition(blank.isEmpty)
        print("PASS · history source filters, accent folding, multiple hits and empty search")
        let translations = dict.lookup(line,at:5,source:c.id)
        precondition(translations.map(\.id) == ["es:tenías razón","es:tenías"])
        precondition(translations.last?.lemma == "tener")
        precondition(dict.lookup("¿Vos tenés tiempo?",at:1,source:nil).last?.lemma == "tener")
        precondition(dict.lookup("¿Podés repetirlo?",at:0,source:nil).last?.lemma == "poder")
        precondition(dict.lookup("¿Cómo estás?",at:1,source:nil).first?.meaning == "как дела?")
        var taps = Archive()
        taps.recordLookup(translations)
        taps.recordLookup(translations)
        precondition(taps.words.count == 1 && taps.words[0].id == "es:tenías" && taps.words[0].hits == 2)
        taps.recordLookup(dict.lookup("zzzxyz",at:0,source:nil))
        precondition(taps.words.count == 1)
        taps.record(translations[0],star:true)
        precondition(taps.words.count == 2 && taps.words[0].favorite && taps.words[0].id == "es:tenías razón")
        var catalog = taps
        catalog.practice(translations[0]) { $0.knowledge = .known; $0.scheduled = true }
        catalog.edit(translations[1]) { $0.customMeaning = "ещё имел" }
        let chosen:Set<String> = ["es:tenías"]
        let export = VocabularyExport(catalog.words,selected:chosen)
        let object = try JSONSerialization.jsonObject(with:export.data(.json)) as! [String:Any]
        precondition(object["version"] as? Int == 2)
        let exported = object["entries"] as! [[String:Any]]
        precondition(exported.count == 1 && exported[0]["language"] as? String == "es" && exported[0]["translation"] as? String == "ещё имел")
        precondition(exported[0]["example"] == nil && exported[0]["source"] == nil)
        let md = String(decoding:try export.data(.markdown),as:UTF8.self)
        precondition(!md.contains("razón") && !md.contains(c.id.uuidString))
        let explicit = VocabularyExport(catalog.words,selected:chosen,includeExamples:true)
        let mdQuote = String(decoding:try explicit.data(.markdown),as:UTF8.self)
        precondition(mdQuote.contains("> Me di cuenta") && !mdQuote.contains(c.id.uuidString))
        precondition(VocabularyExport(catalog.words,selected:[]).entries.isEmpty)
        print("PASS · selective JSON and Markdown, custom meaning, opt-in examples, no source IDs")
        let index = WordIndex(catalog.words)
        precondition(index.results(query:"",scope:.viewed).map(\.id) == ["es:tenías"])
        precondition(index.results(query:"",scope:.mine).map(\.id) == ["es:tenías razón"])
        precondition(WordIndex(taps.words).results(query:"",scope:.mine).count == 1)
        precondition(index.results(query:" TENIAS   еще ").map(\.id) == ["es:tenías"])
        precondition(index.results(query:"tener",subset:.studying).map(\.id) == ["es:tenías"])
        precondition(index.results(query:"razon",scope:.mine,subset:.phrases).count == 1)
        precondition(index.results(query:"",scope:.mine,subset:.known).count == 1)
        precondition(index.results(query:"",order:.frequent).first?.id == "es:tenías")
        precondition(index.results(query:"",order:.alphabet).first?.id == "es:tenías")
        precondition(WordIndex.normalized("año") != WordIndex.normalized("ano"))
        precondition(WordIndex.normalized("мой") != WordIndex.normalized("мои"))
        print("PASS · dictionary filters, ES/RU search, ordering, accent handling")
        var store = Archive(chats:[c])
        store.record(translations[0],star:false)
        store.record(translations[0],star:true)
        store.record(translations[0],star:false)
        let serialized = try JSONEncoder().encode(store)
        var loaded = try JSONDecoder().decode(Archive.self,from:serialized)
        precondition(loaded.words[0].favorite && loaded.words[0].hits == 2 && loaded.chats[0].lines == [line])
        loaded.remove(c.id,examples:true)
        precondition(loaded.chats.isEmpty && loaded.words[0].example == "" && loaded.words[0].favorite)
        store.remove(c.id,examples:false)
        precondition(store.words[0].example == line)
        var t = Transcript()
        for s in ["hola","hola a","hola a todos"] { _ = t.accept(Update(text:s,final:false)) }
        precondition(t.preview == "hola a todos")
        precondition(t.accept(Update(text:"Hola a todos.",final:true)) == "Hola a todos." && t.preview == "")
        func segment(_ n:Int64,_ text:String,_ final:Bool=false)-> Update {
            Update(text:text,final:final,range:CMTimeRange(start:CMTime(value:n,timescale:1),duration:CMTime(value:1,timescale:1)))
        }
        _ = t.accept(segment(0,"a")); _ = t.accept(segment(1,"b")); _ = t.accept(segment(0,"c"))
        precondition(t.preview == "c b")
        _ = t.accept(segment(0,"c",true))
        precondition(t.preview == "b")
        _ = t.accept(segment(0,"stale"))
        precondition(t.preview == "b")
        var apple = Transcript()
        let span = CMTimeRange(start:.zero,end:CMTime(value:2,timescale:1))
        let runs = [TimedWord(text:"Antes.",start:0,end:1),TimedWord(text:" Ahora.",start:1,end:2)]
        _ = apple.accept(Update(text:"Antes. Ahora.",final:false,range:span,appleRuns:runs))
        _ = apple.accept(segment(0,"Antes.",true))
        precondition(apple.preview == "Ahora.")
        _ = apple.accept(segment(1,"Ahora.",true))
        precondition(apple.preview.isEmpty)
        var tiny = Transcript()
        let words = [TimedWord(text:"Antes.",start:0,end:1),TimedWord(text:"Ahora",start:1,end:1.4),TimedWord(text:"mismo.",start:1.4,end:2)]
        _ = tiny.accept(Update(text:"Antes. Ahora mismo.",final:false,tinyWords:words))
        _ = tiny.accept(Update(text:"Antes.",final:true,tinyWords:[words[0]]))
        precondition(tiny.preview == "Ahora mismo.")
        _ = tiny.accept(Update(text:"",final:false,tinyWords:[]))
        precondition(tiny.withdrawn)
        _ = tiny.accept(Update(text:"Ahora mismo.",final:true,tinyWords:Array(words.dropFirst())))
        precondition(tiny.preview.isEmpty && !tiny.withdrawn)
        print("PASS · delayed prefix commit, withdrawn draft, stale Apple hypothesis")
        for useTiny in [false,true] {
            var stream = Transcript()
            let first = TimedWord(text:"No,",start:0,end:1)
            let shifted = TimedWord(text:"No,",start:0,end:1.05)
            let second = TimedWord(text:"no quiero.",start:1,end:2)
            let commit = useTiny ? Update(text:"No,",final:true,tinyWords:[first]) : segment(0,"No,",true)
            precondition(stream.accept(commit) == "No,")
            let revision = Update(text:"No, no quiero.",final:false,range:span,
                                  tinyWords:useTiny ? [shifted,second] : nil,appleRuns:[shifted,second])
            _ = stream.accept(revision)
            precondition(stream.preview == "no quiero.")
            precondition(stream.accept(commit) == nil && stream.preview == "no quiero.")
            if !useTiny {
                _ = stream.accept(Update(text:"No, no",final:false,range:span))
                precondition(stream.preview == "no quiero.")
            }
            let confirmed = Update(text:revision.text,final:true,range:span,tinyWords:revision.tinyWords,appleRuns:revision.appleRuns)
            precondition(stream.accept(confirmed) == "no quiero." && stream.preview.isEmpty)
            precondition(stream.accept(confirmed) == nil)
        }
        print("PASS · overlapping revisions, duplicate finals, genuine repeated no")
        let legacy = Data(#"{"chats":[],"words":[{"word":"tenías","lemma":"tener","meaning":"иметь","example":"","favorite":true,"hits":4}]}"#.utf8)
        var migrated = try JSONDecoder().decode(Archive.self,from:legacy)
        let item = migrated.words[0]
        precondition(item.progress.knowledge == .fresh && !item.readyForReview)
        let now = Date(timeIntervalSince1970:1_700_000_000)
        let question = Entry(word:"¿Cómo estás?",lemma:"cómo estar",meaning:"как дела? · как ты",example:"",source:nil)
        precondition(RecallResult.evaluate("  CÓMO   estás ",for:question,reverse:true) == .exact)
        precondition(RecallResult.evaluate("como estas",for:question,reverse:true) == .accents)
        precondition(RecallResult.evaluate("как ТЫ!",for:question,reverse:false) == .exact)
        precondition(RecallResult.evaluate("hola",for:question,reverse:false) == .different)
        precondition(RecallResult.evaluate("",for:question,reverse:true) == .skipped)
        var practice = ReviewRound(scheduled:false)
        let before = migrated.words
        practice.record(.again,entry:item,archive:&migrated,now:now)
        precondition(before == migrated.words && practice.difficult == [item.id])
        var scheduled = ReviewRound(scheduled:true)
        var sandbox = migrated
        scheduled.record(.good,entry:item,archive:&sandbox,now:now)
        precondition(sandbox.words[0].progress.attempts == 1 && sandbox.words[0].progress.interval == 2 && scheduled.difficult.isEmpty)
        print("PASS · written recall, accent feedback, synonyms, practice isolation, scheduled review")
        migrated.practice(item) { $0.scheduled = true }
        precondition(migrated.due(at:now).count == 1)
        migrated.practice(item) { $0.review(.again,now:now) }
        precondition(migrated.due(at:now).isEmpty && migrated.due(at:now.addingTimeInterval(600)).count == 1)
        migrated.practice(item) { $0.review(.good,now:now) }
        migrated.edit(item) { $0.customMeaning = "у тебя было" }
        migrated.recordLookup(translations)
        let round = try JSONDecoder().decode(Archive.self,from:JSONEncoder().encode(migrated))
        precondition(round.words[0].progress.knowledge == .known && round.words[0].progress.attempts == 2)
        precondition(round.words[0].favorite && round.words[0].definition == "у тебя было" && round.words[0].hits == 5)
        let personal = Glossary(dict,round.words)
        let hints = personal.blocks(line,adaptive:true)
        precondition(hints.first { $0.id == 5 }?.hint == nil && hints.last?.hint != nil)
        precondition(personal.blocks(line,adaptive:true,savedOnly:true).allSatisfy { $0.hint == nil })
        var learning = round.words[0]
        learning.study?.knowledge = .learning
        let targeted = Glossary(dict,[learning]).blocks(line,adaptive:true,savedOnly:true).filter { $0.hint != nil }
        precondition(targeted.count == 1 && targeted[0].id == 5 && targeted[0].hint == "у тебя было")
        let phraseHints = Glossary(dict,[translations[0]]).blocks(line,adaptive:true,savedOnly:true).filter { $0.hint != nil }
        precondition(phraseHints.count == 1 && phraseHints[0].words.count == 2)
        precondition(Glossary(dict,[learning]).blocks("Tienes café.",adaptive:true,savedOnly:true).allSatisfy { $0.hint == nil })
        print("PASS · personal hints, exact forms, known suppression, phrase and custom meaning")
        let glossary = Glossary(dict,[])
        let groups = glossary.blocks(line,adaptive:false)
        precondition(groups.map(\.id) == [0,5])
        let aligned = glossary.aligned(groups,to:"Я понял, что ты был прав.")
        precondition(aligned?.map(\.hint) == ["Я понял, что","ты был прав."])
        precondition(glossary.aligned(groups,to:"Ты был прав, я понял, что") == nil)
        let original = ReadingLine.rows(["Hola"],"tenía")
        let final = ReadingLine.rows(["Hola","tenías"],"")
        precondition(original.last?.id == final.last?.id)
        precondition(ReadingLine.rows([],"").isEmpty)
        let history = (0..<5000).map { "Línea " + String($0) }
        let lazyRows = ReadingLine.rows(history,"Una. ¿Dos?")
        precondition(lazyRows.count == 5002 && lazyRows[4999].text == history.last && !lazyRows[4999].draft)
        precondition(lazyRows[5000].draft && lazyRows.last?.text == "¿Dos?")
        let promoted = ReadingLine.rows(history + ["Una."],"¿Dos?")
        precondition(promoted.last?.id == lazyRows.last?.id && !promoted[5000].draft)
        precondition(Array(promoted.suffix(3)).map(\.id) == [4999,5000,5001])
        var steady = SteadyText()
        let shown = ["Me","Me di","Me di cuenta","Me di cuanta de","Me di cuenta de que","Me di cuenta de que tenías…"].map { steady.take($0); return steady.shown }
        precondition(shown == ["Me","Me","Me di","Me di","Me di","Me di cuenta de que"])
        steady.settle()
        precondition(steady.shown == "Me di cuenta de que tenías")
        var clock = TurnClock()
        precondition(!clock.commit("Hola.",start:0,end:1))
        clock.draft(2.2,empty:false)
        precondition(clock.draftJoins && clock.commit("¿Qué tal?",start:9,end:10))
        precondition(!clock.commit("Bueno.",start:13,end:14))
        precondition(!clock.commit(String(repeating:"a ",count:300),start:20,end:30) && !clock.commit("Sí.",start:30.5,end:31))
        let spread = CaptionSplitter.sentences(["uno dos","tres.","¿Sí?"])
        precondition(spread.map(\.first) == [true,false,true] && spread.map(\.count) == [2,2,1])
        print("PASS · settled words, one bubble per turn")
        print("PASS · lazy transcript rows, draft promotion and stable indices after 5000 lines")
        var buffer = TranslationBuffer()
        let a = SubtitleRequest(text:"Sí",partial:true,enabled:true)
        let b = SubtitleRequest(text:"Sí, gracias",partial:false,enabled:true)
        buffer.accept("Да",for:a)
        precondition(buffer.pending(b) && buffer.display(b) == "Да")
        buffer.accept("Да, спасибо",for:b)
        precondition(!buffer.pending(b) && buffer.display(b) == "Да, спасибо")
        print("PASS · archive migration, scheduling, overrides, adaptive hints, alignment, stable draft")
        let sizes = [39,51,50,16,80,32].map { CGSize(width:$0,height:25) }
        for width: CGFloat in [220,285,340,454,720] {
            let grid = CaptionGrid(width:width,sizes:sizes,sourceHeight:25,hintHeight:18,inline:true)
            let start = CaptionGrid(width:width,sizes:Array(sizes.prefix(3)),sourceHeight:25,hintHeight:18,inline:true)
            precondition(Array(grid.origins.prefix(3)) == start.origins)
            let slots = grid.origins.indices.map { grid.slot(for:Gloss(id:$0,words:["es"],hint:"слово"))! }
            for mask in 0..<64 {
                let widths:[CGFloat] = slots.indices.map { (mask >> $0) & 1 == 0 ? 10 : 170 }
                let fitted = grid.fittedSlots(slots,desired:widths)
                for i in fitted.indices {
                    let box = fitted[i]
                    precondition(box.minX >= 0 && box.maxX <= width && box.minX <= slots[i].midX && box.maxX >= slots[i].midX)
                    for other in fitted.prefix(i) { precondition(!other.intersects(box)) }
                }
            }
            let solo = grid.fittedSlots([slots[0]],desired:[160])
            precondition(solo[0].width == 160 && solo[0].minX == 0)
            let short = Gloss(id:1,words:["uno"],hint:"раз")
            let long = Gloss(id:1,words:["uno"],hint:"длинный перевод с уточнением")
            precondition(grid.slot(for:short) == grid.slot(for:long))
            for i in sizes.indices {
                let rect = grid.slot(for:Gloss(id:i,words:["a"],hint:"б"))!
                precondition(rect.minX >= 0 && rect.maxX <= width && rect.minY > grid.origins[i].maxY)
                for box in grid.origins { precondition(!rect.intersects(box)) }
            }
        }
        for size:CGFloat in [14,16,20,26,32,38] {
            let track = ceil(size*0.88)
            let sourceHeight = ceil(size*1.25)+track+1
            let compact = PhraseSpace(size:size,sourceHeight:sourceHeight,viewport:sourceHeight)
            let spare = PhraseSpace(size:size,sourceHeight:sourceHeight,viewport:sourceHeight+3*size)
            precondition(compact.lines == 1 && spare.lines == 2 && compact.top == spare.top)
            precondition(compact.top+compact.height == sourceHeight)
            precondition(spare.top+spare.height <= sourceHeight+3*size)
        }
        let russian = "Я хочу уточнить, когда придёт поезд."
        let balanced = PhraseSpace.balanced(russian)
        precondition(balanced == "Я хочу уточнить,\nкогда придёт поезд.")
        precondition(PhraseSpace.balanced("Мы уже дома.") == "Мы уже дома.")
        precondition(PhraseSpace.balanced("Я еду в центр города").replacingOccurrences(of:"\n",with:" ") == "Я еду в центр города")
        print("PASS · fallback translation uses spare height without moving Spanish rows")
        let continued = SubtitleRequest(text:line + " Gracias.",partial:true,enabled:true)
        buffer.accept("Я понял, что ты был прав.",for:SubtitleRequest(text:line,partial:true,enabled:true))
        precondition(!buffer.matches("Me di cuenta de que no tenías razón."))
        func inlineHints(_ text:String) -> CaptionHints {
            glossary.presentation(SubtitleRequest(text:text,partial:true,enabled:true),output:buffer,inline:true,adaptive:false)
        }
        let filmHints = inlineHints(line).hints
        precondition(filmHints.map(\.id) == [0,5] && filmHints.map(\.hint) == ["Я понял, что","ты был прав."])
        precondition(inlineHints("Gracias").hints.first?.hint == "спасибо")
        let hints2 = glossary.presentation(continued,output:buffer,inline:true,adaptive:false)
        precondition(hints2.hints.prefix(2).map(\.hint) == ["Я понял, что","ты был прав."])
        print("PASS · stable Spanish coordinates at 5 widths, nonoverlapping hints, translation during append")
        let hungry = SubtitleRequest(text:"Tengo mucha hambre.",partial:false,enabled:true)
        buffer.accept("Я очень голоден.",for:hungry)
        let fallback = inlineHints(hungry.text)
        precondition(fallback.hints.isEmpty && fallback.full == "Я очень голоден.")
        precondition(!buffer.matches("Tengo mucha prisa.") && !buffer.matches("Tengo mucha"))
        precondition(inlineHints("Tengo mucha prisa.").full == nil)
        precondition(!buffer.matches("Tengo mucha hambre y no quiero salir."))
        precondition(glossary.presentation(hungry,output:buffer,inline:true,adaptive:true).full == nil)
        precondition(CaptionSplitter.live("Antes. ¿") == ["Antes."])
        precondition(CaptionSplitter.live("Antes. ¿C") == ["Antes.","¿C"])
        precondition(ReadingLine.rows(["Hola."],"¡").map(\.text) == ["Hola."])
        precondition(CaptionSplitter.split("Antes. ¿") == ["Antes.","¿"])
        print("PASS · sentence fallback, corrected drafts, isolated opening punctuation")
        for (phrase,expected) in [("¿Me podés ayudar?", "можешь мне помочь"),
                                   ("¿Tenés tiempo?", "у тебя есть время"),
                                   ("No tengo hambre.", "я не хочу есть"),
                                   ("No estoy de acuerdo.", "я не согласен"),
                                   ("Tomar un café.", "выпить кофе"),
                                   ("¿Tomamos café?", "выпьем кофе"),
                                   ("No tengo tiempo.", "у меня нет времени"),
                                   ("¿Me lo podés escribir?", "можешь мне это написать"),
                                   ("No voy a poder.", "я не смогу"),
                                   ("Mañana por la mañana", "завтра утром")] {
            let quick = inlineHints(phrase).hints
            precondition(quick.count == 1 && quick.first?.hint == expected)
            precondition(dict.lookup(phrase,at:1,source:nil).first?.meaning.hasPrefix(expected) == true)
        }
        precondition(dict.lookup("No. Tengo hambre.",at:1,source:nil).first?.word == "Tengo hambre")
        precondition(inlineHints("El banco").hints.isEmpty)
        let custom = Entry(word:"banco",lemma:"banco",meaning:"банк",customMeaning:"скамейка",example:"",source:nil)
        let bank = SubtitleRequest(text:"El banco",partial:true,enabled:true)
        precondition(Glossary(dict,[custom]).presentation(bank,output:buffer,inline:true,adaptive:false).hints.first?.hint == "скамейка")
        precondition(glossary.presentation(bank,output:buffer,inline:true,adaptive:true).hints.isEmpty == false)
        let offline = SubtitleRequest(text:"Café",partial:true,enabled:false)
        precondition(glossary.presentation(offline,output:buffer,inline:true,adaptive:false).hints.first?.hint == "кофе")
        print("PASS · everyday expressions, voseo, negation, sentence boundaries, custom hints")
        let evolving = SubtitleRequest(text:"Nos encontramos",partial:true,enabled:true)
        buffer.accept("Мы встретились.",for:evolving)
        precondition(inlineHints("Nos encontramos en").full == "Мы встретились…")
        precondition(inlineHints("Nos encontramos.").full == "Мы встретились.")
        precondition(inlineHints("Nos encontramos sin tiempo").full == nil)
        precondition(inlineHints("Nos encontramos pero no hablamos").full == nil)
        precondition(inlineHints("Nos encontramos y ninguno vino").full == nil)
        precondition(inlineHints("Nos encontraremos").full == nil)
        buffer.accept("Нет, я хочу.",for:SubtitleRequest(text:"No, quiero",partial:true,enabled:true))
        precondition(!buffer.matches("No quiero"))
        buffer.accept("Иметь",for:SubtitleRequest(text:"Tener",partial:true,enabled:true))
        let idiom = inlineHints("Tener razón")
        precondition(idiom.full == nil && idiom.hints.first?.hint == "быть правым")
        print("PASS · retain translated prefix, reject negation, punctuation edits and new idioms")
        let paragraph = "Metropolitan grandes que la vista no alcanza el cielo, coches que vuelan entre edificios, batallas en puentes levadizos, persecuciones entre bloques de cemento infinitos, mundos que, en lugar de crecer a lo ancho, crecieron a lo alto."
        precondition(!buffer.matches("coches que vuelan entre edificios,"))
        let pieces = CaptionSplitter.split(paragraph)
        precondition(pieces.count == 6 && pieces.joined(separator:" ") == paragraph)
        precondition(pieces[1] == "coches que vuelan entre edificios,")
        let sample = Conversation(backend:.tiny,locale:"es",lines:[paragraph])
        let encoded = try JSONEncoder().encode(sample)
        let restored = try JSONDecoder().decode(Conversation.self,from:encoded)
        precondition(restored.lines == [paragraph] && restored.captions == pieces)
        precondition(ReadingLine.rows([],paragraph).map(\.text) == ReadingLine.rows(restored.captions,"").map(\.text))
        precondition(CaptionSplitter.split("Hola. ¿Qué tal? ¡Muy bien!").count == 3)
        precondition(CaptionSplitter.split("El Dr. López llegó a las 8.30.").count == 1)
        let stream = Array(repeating:"estamos hablando y vamos al parque con todos los amigos",count:20).joined(separator:" ")
        let chunks = CaptionSplitter.split(stream)
        precondition(chunks.joined(separator:" ") == stream)
        precondition(chunks.allSatisfy { $0.count <= 58 && $0.split(separator:" ").count <= 10 })
        let compactGrid = CaptionGrid(width:115,sizes:Array(repeating:CGSize(width:50,height:20),count:6),sourceHeight:20,hintHeight:18,inline:true)
        let plain = compactGrid.compact([])
        precondition(plain.height == 66)
        var label = compactGrid.slot(for:Gloss(id:2,words:["uno"],hint:"один"))!
        label.size.height = 15
        let one = compactGrid.compact([label])
        precondition(one.height == 82 && one.positions[2].minY == 23 && one.positions[4].minY == 62)
        print("PASS · 6 compact clauses, preview/history, punctuation, unpunctuated stream, empty tracks")
        print("PASS · dictionary, selection, archive, favorites, deletion, revisions")
    }
}
