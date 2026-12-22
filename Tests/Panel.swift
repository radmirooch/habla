#if os(macOS)
import AppKit
import SwiftUI
import WebKit

// Compiled without App/Main.swift. The session is in memory only.
let panelOut = ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r"
@main struct PanelCheck {
    @MainActor static func books() async throws {
        let resources=URL(fileURLWithPath:"Data")
        let history=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"/History.v2.json")
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:970,height:710),styleMask:[.titled],backing:.buffered,defer:false)
        defer { window.orderOut(nil) }
        for dark in [false,true] {
            let session=Session(history:history,resources:resources)
            session.select(language:"es")
            let reader=LibraryBridge(session,dark:dark).reader()
            window.contentView=reader
            window.orderFront(nil)
            func run(_ code:String) async throws -> Any? {
                try await reader.evaluateJavaScript("(()=>{const r=document.querySelector('#library')?.shadowRoot,q=s=>r?.querySelector(s);"+code+"})()")
            }
            func wait(_ selector:String) async throws {
                for _ in 0..<100 {
                    if try await run("return !!q('\(selector)')") as? Bool == true { return }
                    try await Task.sleep(for:.milliseconds(60))
                }
                let info=try await run("return r?.textContent || document.body.innerText")
                fatalError("Reader timeout \(selector) \(String(describing:info))")
            }
            func shot(_ name:String) async throws {
                try await Task.sleep(for:.milliseconds(200))
                let image=try await reader.takeSnapshot(configuration:nil)
                let data=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
                try data.write(to:URL(fileURLWithPath:panelOut+"/books-"+name+".png"))
            }
            try await wait("#results")
            if !dark {
                _=try await run("q('[data-do=catalog]').click()")
                try await shot("catalog")
                _=try await run("q('[value=sur]').click()")
                try await wait("article")
                _=try await run("Array.from(r.querySelectorAll('.word')).find(el=>el.textContent==='casa').click()")
                try await wait("[data-do=save]")
                try await shot("translation")
                _=try await run("q('[data-do=save]').click()")
                try await wait(".actions b")
                _=try await run("q('[data-do=type]').click()")
                try await wait("#face")
                _=try await run("""
                const face=q('#face')
                face.value='avenir'
                face.dispatchEvent(new Event('change'))
                q('[data-pref=theme][value=paper]').click()
                q('[data-pref=margin][value=tight]').click()
                q('[data-pref=spacing][value=loose]').click()
                q('[data-pref=size][value="1"]').click()
                q('#highlight').click()
                """)
                let rowsSeparated=try await run("""
                const rows=Array.from(q('#appearance').children)
                return rows.every((el,i)=>i===0 || el.getBoundingClientRect().top >= rows[i-1].getBoundingClientRect().bottom)
                """)
                precondition(rowsSeparated as? Bool == true)
                try await shot("appearance")
                _=try await run("q('[data-do=done]').click()")
                _=try await run("q('[data-do=next]').click()")
                try await wait("[data-do=next]:disabled")
            } else {
                precondition(session.glossary.saved["casa"]?.readyForReview == true)
                try await shot("shelf")
                _=try await run("q('[data-do=open]').click()")
                try await wait("[data-do=next]:disabled")
                _=try await run("q('[data-do=type]').click()")
                try await wait("#face")
                let restored=try await run("""
                return q('#face').value==='avenir' && q('#view').dataset.theme==='paper'
                    && q('article').style.fontSize==='22px' && !q('#highlight').checked
                    && q('[data-pref=margin][aria-pressed=true]').value==='tight'
                    && q('[data-pref=spacing][aria-pressed=true]').value==='loose'
                """)
                precondition(restored as? Bool == true)
                _=try await run("q('[data-pref=reset]').click(); q('[data-do=done]').click()")
                try await shot("night")
                _=try await run("q('[data-do=mine]').click()")
                try await wait("#results")
                _=try await run("""
                const dt=new DataTransfer(),f=q('input[type=file]')
                dt.items.add(new File(['Hola mundo por favor'],'local.txt'))
                f.files=dt.files
                f.dispatchEvent(new Event('change'))
                """)
                try await wait("article")
                let title=try await run("return q('.tools b').innerText")
                precondition(title as? String == "local")
                _=try await run("Array.from(r.querySelectorAll('.word')).find(el=>el.textContent==='por').click()")
                try await wait("[data-do=selectPhrase]")
                _=try await run("q('[data-do=selectPhrase]').click()")
                _=try await run("Array.from(r.querySelectorAll('.word')).find(el=>el.textContent==='favor').click()")
                try await wait("[data-do=save]")
                let phrase=try await run("return q('aside').innerText")
                precondition((phrase as? String)?.contains("пожалуйста") == true)
            }
        }
    }
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            UserDefaults.standard.set("По словам",forKey:"readingMode")
            let session = Session(history:nil,resources:URL(fileURLWithPath:"Data"))
            // Render known intermediate states without depending on the speed
            // of the system translator or timing a screenshot between callbacks.
            var output = TranslationBuffer()
            let original = SubtitleRequest(text:"Nos encontramos",partial:true,enabled:true)
            output.accept("Мы встретились.",for:original)
            for (name,text) in [("prefix","Nos encontramos"),("growth","Nos encontramos en"),
                                ("changed","Nos encontramos sin tiempo")] {
                let request = SubtitleRequest(text:text,partial:true,enabled:true)
                let captions = session.glossary.presentation(request,output:output,inline:true,adaptive:false)
                let source = SourceWords(text:text,size:24,draft:true,captions:captions,targeted:true)
                    .frame(width:530,height:86,alignment:.topLeading)
                    .padding(12).background(Color(red:0.035,green:0.06,blue:0.10))
                let renderer = ImageRenderer(content:source)
                renderer.scale = 2
                let rep = NSBitmapImageRep(cgImage:renderer.cgImage!)
                try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/" + name + ".png"))
            }
            for (name,width,height,font) in [("compact",364,63,14), ("wide",764,122,26)] {
                for (variant,spanish) in [("short","¿Podrías volver a explicármelo?"),
                                          ("wrapped","¿Me podés ayudar a encontrar la estación de trenes?")] {
                    let translation = variant == "short"
                        ? "Не мог бы ты ещё раз объяснить мне, что именно ты имел в виду?"
                        : "Можешь помочь мне найти железнодорожный вокзал?"
                    let source = SourceWords(text:spanish,size:CGFloat(font),draft:false,
                                             captions:CaptionHints(full:translation),targeted:true,viewport:CGFloat(height))
                        .frame(width:CGFloat(width),height:CGFloat(height),alignment:.topLeading)
                        .padding(.horizontal,18).background(Color(red:0.035,green:0.06,blue:0.10))
                    let renderer = ImageRenderer(content:source)
                    renderer.scale = 2
                    let rep = NSBitmapImageRep(cgImage:renderer.cgImage!)
                    let path = panelOut + "/track-" + name + "-" + variant + ".png"
                    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
                }
            }
            // Dialog bubbles with real speech-like lines. Look at bubbles-light.png and bubbles-dark.png.
            let reading = Subtitles()
            for (scheme,look) in [(ColorScheme.light,NSAppearance.Name.aqua),(.dark,.darkAqua)] {
            app.appearance = NSAppearance(named:look)
            let bubbles = VStack(alignment:.leading,spacing:6) {
                ForEach(["Mirá, la verdad es que yo no me había dado","cuenta de que ustedes ya habían llegado a casa",
                         "Entonces nos encontramos mañana a las ocho en la puerta","Sí, claro.","Me di cuenta de que tenías razón."],id:\.self) { text in
                    Bubble(line:text,language:"es",tap:{ _ in })
                }
                VStack(spacing:0) {
                    Bubble(line:"Ayer fuimos al centro con mi hermana porque queríamos comprar un regalo.",current:true,open:true,tap:{ _,_ in })
                    Bubble(line:"Pero cuando llegamos la tienda ya estaba",partial:true,current:true,joined:true,tap:{ _,_ in })
                }
            }.frame(width:460).padding(14).background(paper)
                .environmentObject(session).environmentObject(reading).environment(\.colorScheme,scheme)
            let sheet = ImageRenderer(content:bubbles)
            sheet.scale = 2
            try! NSBitmapImageRep(cgImage:sheet.cgImage!).representation(using:.png,properties:[:])!
                .write(to:URL(fileURLWithPath:panelOut + "/bubbles-\(scheme == .dark ? "dark" : "light").png"))
            }
            let phrases = Subtitles()
            phrases.mode = .sentences
            phrases.status = .installed
            for (scheme,look) in [(ColorScheme.light,NSAppearance.Name.aqua),(.dark,.darkAqua)] {
                app.appearance = NSAppearance(named:look)
                let theme = scheme == .dark ? "dark" : "light"
                let samples = [("Nunca te dije eso.","Я никогда тебе этого не говорил."),
                               ("Entonces nos encontramos mañana a las ocho","Значит, договорились встретиться завтра в восемь часов у входа в ресторан.")]
                @MainActor func sample(_ pair:(String,String), _ translated:Bool) -> some View {
                    var buffer = TranslationBuffer()
                    if translated { buffer.accept(pair.1,for:.init(text:pair.0,partial:false,enabled:true)) }
                    return Bubble(line:pair.0,tap:{ _,_ in },output:buffer).frame(width:370)
                        .environmentObject(session).environmentObject(phrases).environment(\.colorScheme,scheme)
                }
                for pair in samples {
                    let before = ImageRenderer(content:sample(pair,false)).cgImage!
                    let after = ImageRenderer(content:sample(pair,true)).cgImage!
                    precondition(before.height == after.height && before.width == after.width)
                }
                let card = Selection(entries:Array(session.lookup(samples[0].0,at:2,source:nil).reversed()),full:samples[0].1)
                let comparison = VStack(alignment:.leading,spacing:8) {
                    sample(samples[0],true)
                    sample(samples[1],true)
                    TranslationCard(selection:card) {}.frame(width:370)
                }.padding(16).background(paper).environmentObject(session).environment(\.colorScheme,scheme)
                let image = ImageRenderer(content:comparison)
                image.scale = 2
                try! NSBitmapImageRep(cgImage:image.cgImage!).representation(using:.png,properties:[:])!
                    .write(to:URL(fileURLWithPath:panelOut + "/phrases-" + theme + ".png"))
            }
            app.appearance = nil
            let cinema = Cinema()
            cinema.connect(session)
            cinema.translation = .sentence
            cinema.bilingual = true
            cinema.font = 26
            cinema.defaultSize()
            session.finalOnly = false
            cinema.reset()
            cinema.demo()
            try? await Task.sleep(for:.seconds(1.4))
            guard let p = app.windows.first(where: { $0.title == "Субтитры Habla" }) as? NSPanel,
                  let view = p.contentView else { fatalError("Panel not found") }
            precondition(p.isVisible && !p.canBecomeKey && !p.hidesOnDeactivate)
            precondition(p.collectionBehavior.contains([.canJoinAllSpaces,.fullScreenAuxiliary]))
            @MainActor func snapshot(_ name:String) {
                let rect = view.bounds
                let rep = view.bitmapImageRepForCachingDisplay(in:rect)!
                view.cacheDisplay(in:rect,to:rep)
                try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/\(name).png"))
            }
            snapshot("draft")
            try? await Task.sleep(for:.seconds(0.95))
            precondition(!cinema.sampleDraft)
            snapshot("panel")
            let before = p.frame
            cinema.dragCorner(p,start:before,delta:.init(width:-320,height:-20))
            precondition(before.maxY == p.frame.maxY && before.minX == p.frame.minX && p.frame.width == 480)
            cinema.sample = "Me di cuenta de que tenías razón desde el primer momento."
            try? await Task.sleep(for:.milliseconds(620))
            snapshot("narrow")
            cinema.dragCorner(p,start:p.frame,delta:.init(width:-300,height:300))
            try? await Task.sleep(for:.milliseconds(130))
            precondition(p.frame.size == CGSize(width:400,height:116))
            snapshot("small")
            cinema.adjustFont(2)
            precondition(cinema.font == 16 && p.frame.width >= 404 && p.frame.height >= 126)
            cinema.adjustFont(-2)
            precondition(cinema.font == 14)
            session.finalOnly = true
            cinema.sampleDraft = true
            cinema.sampleIndex = 1
            cinema.sample = "¿Podés"
            try? await Task.sleep(for:.milliseconds(320))
            snapshot("confirmed")
            cinema.defaultSize()
            cinema.pause()
            precondition(cinema.pausedDemo)
            cinema.pause()
            precondition(!cinema.pausedDemo)
            cinema.stopDemo()
            var conversation = Conversation(backend:.tiny,locale:"es_ES")
            session.archive.chats = [conversation]
            session.current = conversation.id
            session.phase = .live
            session.transcript.drafts = [(nil,"Nunca mostrar este borrador.")]
            try? await Task.sleep(for:.milliseconds(350))
            snapshot("waiting")
            conversation.append("Buenos días. ¿Cómo estás? Hasta mañana.")
            session.archive.chats = [conversation]
            try? await Task.sleep(for:.milliseconds(420))
            snapshot("batch1")
            session.phase = .paused
            try? await Task.sleep(for:.seconds(1.15))
            snapshot("held")
            session.phase = .live
            try? await Task.sleep(for:.milliseconds(880))
            snapshot("batch2")
            session.finalOnly = false
            cinema.translation = .inline
            let prefix = TimedWord(text:"Antes.",start:0,end:1)
            let next = TimedWord(text:"Me di cuenta de que tenías razón.",start:1,end:4)
            var stream = Transcript()
            _ = stream.accept(Update(text:prefix.text + " " + next.text,final:false,tinyWords:[prefix,next]))
            session.transcript = stream
            try? await Task.sleep(for:.milliseconds(650))
            snapshot("ahead")
            _ = stream.accept(Update(text:prefix.text,final:true,tinyWords:[prefix]))
            conversation.append(prefix.text)
            session.archive.chats = [conversation]
            session.transcript = stream
            try? await Task.sleep(for:.milliseconds(500))
            snapshot("late")
            let echo = TimedWord(text:"Antes",start:0,end:1.05)
            _ = stream.accept(Update(text:"Antes " + next.text,final:false,tinyWords:[echo,next]))
            session.transcript = stream
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("echo")
            _ = stream.accept(Update(text:next.text,final:true,tinyWords:[next]))
            conversation.append(next.text)
            session.archive.chats = [conversation]
            session.transcript = stream
            try? await Task.sleep(for:.milliseconds(450))
            snapshot("aligned")
            cinema.dragCorner(p,start:p.frame,delta:CGSize(width:-500,height:500))
            try? await Task.sleep(for:.milliseconds(250))
            snapshot("alignedSmall")
            session.transcript.drafts = [(nil,"¿")]
            try? await Task.sleep(for:.milliseconds(350))
            snapshot("openingMark")
            session.transcript.drafts = [(nil,"Tengo mucha hambre.")]
            try? await Task.sleep(for:.milliseconds(900))
            snapshot("phraseFallback")
            session.transcript.drafts = [(nil,"Estoy de acuerdo con lo que acabás de decir.")]
            try? await Task.sleep(for:.milliseconds(900))
            snapshot("wrappedFallback")
            session.transcript.drafts = [(nil,"¿Me podés ayudar a encontrar la estación de trenes?")]
            try? await Task.sleep(for:.milliseconds(850))
            snapshot("wrappedQuestion")
            cinema.translation = .adaptive
            session.transcript.drafts = [(nil,"¿Me podés ayudar?")]
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("voseoOffline")
            session.finalOnly = true
            try? await Task.sleep(for:.milliseconds(450))
            snapshot("onlyConfirmed")
            session.finalOnly = false
            try? await Task.sleep(for:.milliseconds(450))
            snapshot("liveAgain")
            session.transcript.drafts = [(nil,"Todo bien. muchas")]
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("beforeMerge")
            session.transcript.drafts = [(nil,"Todo bien, muchas gracias.")]
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("afterMerge")
            conversation.append("Todo bien, muchas gracias.")
            session.archive.chats = [conversation]
            session.transcript = Transcript()
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("confirmedMerge")
            precondition(session.chat?.captions.last == "Todo bien, muchas gracias.")
            session.finalOnly = true
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("fullMerge")
            session.finalOnly = false
            cinema.defaultSize()
            cinema.translation = .sentence
            let context = RecentPhrases(chat:conversation,visible:"Me di cuenta de que tenías razón.",index:3,partial:false)!
            let settings = Subtitles()
            settings.mode = .original
            let review = NSHostingView(rootView:PhraseReview(context:context).environmentObject(session).environmentObject(settings))
            review.frame = CGRect(x:0,y:0,width:470,height:510)
            let window = NSWindow(contentRect:review.frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = review
            window.orderFrontRegardless()
            try? await Task.sleep(for:.milliseconds(500))
            let bitmap = review.bitmapImageRepForCachingDisplay(in:review.bounds)!
            review.cacheDisplay(in:review.bounds,to:bitmap)
            try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/review.png"))
            precondition(session.archive.words.isEmpty && session.phase == .live)
            session.archive.words = [
                Entry(word:"tenías razón",lemma:"tener razón",meaning:"ты был прав",example:"Me di cuenta de que tenías razón.",source:nil,favorite:true),
                Entry(word:"despacio",lemma:"despacio",meaning:"медленно",study:Practice(scheduled:true),example:"¿Podés hablar más despacio?",source:nil),
                Entry(word:"café",lemma:"café",meaning:"кофе",example:"",source:nil)
            ]
            session.phase = .idle
            session.finalOnly = false
            cinema.demo()
            cinema.pause()
            cinema.sampleDraft = false
            cinema.sample = "Me di cuenta de que tenías razón."
            cinema.translation = .personal
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("personal")
            cinema.translation = .adaptive
            try? await Task.sleep(for:.milliseconds(400))
            snapshot("adaptive")
            cinema.translation = .personal
            session.archive.words.append(Entry(word:"Ya",lemma:"ya",meaning:"уже сейчас",example:"",source:nil))
            cinema.sample = "Ya vamos a tomar un café despacio."
            cinema.dragCorner(p,start:p.frame,delta:CGSize(width:-500,height:500))
            try? await Task.sleep(for:.milliseconds(450))
            snapshot("smallHints")
            session.archive.words.removeLast()
            cinema.defaultSize()
            cinema.stopDemo()
            cinema.translation = .sentence
            let list = NSHostingView(rootView:Words().environmentObject(session))
            list.frame = review.frame
            window.contentView = list
            try? await Task.sleep(for:.milliseconds(480))
            let listImage = list.bitmapImageRepForCachingDisplay(in:list.bounds)!
            list.cacheDisplay(in:list.bounds,to:listImage)
            try! listImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/words.png"))
            let export = NSHostingView(rootView:ExportWords(entries:session.archive.words))
            export.frame = CGRect(x:0,y:0,width:440,height:500)
            window.contentView = export
            try? await Task.sleep(for:.milliseconds(330))
            let docImage = export.bitmapImageRepForCachingDisplay(in:export.bounds)!
            export.cacheDisplay(in:export.bounds,to:docImage)
            try! docImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/export.png"))
            let recall = NSHostingView(rootView:WrittenRecall(entry:session.archive.words[0],reverse:true,answer:.constant("tenias razon"),revealed:.constant(true)).padding().frame(width:390,height:350).background(paper))
            recall.frame = CGRect(x:0,y:0,width:390,height:350)
            window.contentView = recall
            try? await Task.sleep(for:.milliseconds(350))
            let recallImage = recall.bitmapImageRepForCachingDisplay(in:recall.bounds)!
            recall.cacheDisplay(in:recall.bounds,to:recallImage)
            try! recallImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/recall.png"))
            let reply = NSHostingView(rootView:ReplyComposer(initial:"Можешь говорить немного медленнее?") {}.padding().frame(width:390,height:270).background(paper).environmentObject(settings))
            reply.frame = CGRect(x:0,y:0,width:390,height:270)
            window.contentView = reply
            let record = session.archive.words
            let count = session.archive.chats.count
            try? await Task.sleep(for:.seconds(1.6))
            let replyImage = reply.bitmapImageRepForCachingDisplay(in:reply.bounds)!
            reply.cacheDisplay(in:reply.bounds,to:replyImage)
            try! replyImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/reply.png"))
            precondition(session.archive.words == record && session.archive.chats.count == count && session.phase == .idle)
            var movie = Conversation(backend:.apple,locale:"es",lines:["Hoy vemos una película."])
            movie.media = true
            session.archive.chats.append(movie)
            let history = NSHostingView(rootView:History().environmentObject(session).environmentObject(settings))
            history.frame = CGRect(x:0,y:0,width:440,height:500)
            window.contentView = history
            try? await Task.sleep(for:.milliseconds(480))
            let historyImage = history.bitmapImageRepForCachingDisplay(in:history.bounds)!
            history.cacheDisplay(in:history.bounds,to:historyImage)
            try! historyImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/history.png"))
            let many = Conversation(backend:.tiny,locale:"es",lines:(1...50).map { "Frase número \($0)." })
            session.archive.chats.append(many)
            let detail = NSHostingView(rootView:HistoryDetail(match:HistoryMatches(id:many.id,positions:[35,42])).environmentObject(session).environmentObject(settings))
            detail.frame = CGRect(x:0,y:0,width:440,height:500)
            window.contentView = detail
            try? await Task.sleep(for:.milliseconds(600))
            let detailImage = detail.bitmapImageRepForCachingDisplay(in:detail.bounds)!
            detail.cacheDisplay(in:detail.bounds,to:detailImage)
            try! detailImage.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/match.png"))
            var example = Conversation(backend:.tiny,locale:"es",lines:["Yo no sabe dónde está.", "¿Vos tenés tiempo?"])
            let lesson = GrammarLesson.suggest(example.captions[0])!
            example.mark(0,speaker:.me,spoken:example.captions[0],lesson:lesson)
            session.archive.chats.append(example)
            let key = PersonalTask(chat:example.id,line:0)
            @MainActor func grammarScreen<V:View>(_ content:V, name:String, width:Int) async {
                let host = NSHostingView(rootView:content.environmentObject(session).environmentObject(TeacherSession()).tint(accentInk))
                host.frame = CGRect(x:0,y:0,width:width,height:575)
                window.contentView = host
                window.setContentSize(CGSize(width:CGFloat(width),height:575))
                try? await Task.sleep(for:.milliseconds(350))
                let image = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
                host.cacheDisplay(in:host.bounds,to:image)
                try! image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:panelOut + "/" + name + ".png"))
            }
            await grammarScreen(SpeechEditor(chatID:example.id,index:0,original:example.captions[0],item:example.review(0)),name:"grammar-edit",width:375)
            await grammarScreen(TeacherView(),name:"teacher",width:390)
            await grammarScreen(Options().environmentObject(settings),name:"settings",width:500)
            await grammarScreen(GrammarLibrary(),name:"grammar-library",width:445)
            await grammarScreen(GrammarLibrary(rules:true),name:"grammar-rules",width:445)
            await grammarScreen(GrammarExercise(key:key,lesson:lesson),name:"grammar-task",width:375)
            precondition(session.archive.personalTasks == [key])
            window.orderOut(nil)
            session.phase = .idle
            cinema.toggleLock()
            precondition(p.ignoresMouseEvents)
            let old = p.frame
            cinema.bilingual.toggle()
            precondition(old.height != p.frame.height)
            cinema.reset()
            precondition(cinema.unlocked)
            cinema.close()
            precondition(!cinema.visible && !cinema.runningDemo && !p.isVisible)
            try! await books()
            // Use the bundled engine even on a Mac with Apple packs installed.
            let local=OfflineTranslator(root:URL(fileURLWithPath:"Data"),script:URL(fileURLWithPath:"Web/translator.js"))
            for (code,word,line) in [("en","water","I want to read this book."),
                                     ("es","agua","Quiero leer este libro."),
                                     ("it","acqua","Voglio leggere questo libro."),
                                     ("pt","água","Quero ler este livro.")] {
                precondition(local.supports(code))
                let translation=try! await local.translate(line,from:code)
                let single=try! await local.translate(word,from:code)
                precondition(translation.lowercased().contains("книг"),"Unexpected translation for "+code)
                precondition(single.lowercased().contains("вод"),"Unexpected word for "+code)
            }
            print("PASS · floating panel, demo, pause, lock, resize, reset, close")
            app.terminate(nil)
        }
        app.run()
    }
}
#endif
