#if os(macOS)
import AppKit
import SwiftUI
import Translation

private struct DragSurface: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
        override func mouseDown(with event:NSEvent) { window?.performDrag(with:event) }
        override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
    }
    func makeNSView(context:Context) -> Handle { Handle() }
    func updateNSView(_ view:Handle,context:Context) {}
}

private struct ResizeGrip: NSViewRepresentable {
    let cinema:Cinema
    final class Corner:NSView {
        weak var cinema:Cinema?
        private var initial:(CGRect,CGPoint)?
        override var mouseDownCanMoveWindow:Bool { false }
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds,cursor:NSCursor.frameResize(position:.bottomRight,directions:.all))
        }
        override func mouseDown(with event:NSEvent) {
            guard let window else { return }
            initial = (window.frame,NSEvent.mouseLocation)
        }
        override func mouseDragged(with event:NSEvent) {
            guard let window,let (frame,point) = initial else { return }
            let now = NSEvent.mouseLocation
            cinema?.dragCorner(window,start:frame,delta:CGSize(width:now.x-point.x,height:now.y-point.y))
        }
        override func mouseUp(with event:NSEvent) { initial = nil }
    }
    func makeNSView(context:Context) -> Corner { let view = Corner(); view.cinema = cinema; return view }
    func updateNSView(_ view:Corner,context:Context) { view.cinema = cinema }
}

private struct PlaybackKey:Equatable {
    var chat:UUID?
    var committed:Int
    var paused:Bool
    var index:Int
    var text:String
}

// Accept the first click while the video player is the active application.
// Capture the action on mouse down so a new hypothesis cannot change its index.
struct MovieWordHit:NSViewRepresentable {
    let action:()->Void
    final class Target:NSView {
        var pick:(()->Void)?
        override var mouseDownCanMoveWindow:Bool {false}
        override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
        override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
        override func mouseDown(with event:NSEvent){
            pick?()
        }
    }
    func makeNSView(context:Context)->Target { Target() }
    func updateNSView(_ v:Target,context:Context) { v.pick=action }
}

struct MovieWordCard:View {
    @EnvironmentObject var s:Session
    let entries:[Entry]
    let draft:Bool
    let close:()->Void
    let review:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:11){
            HStack {
                Label(draft ? "Кино · черновик" : "Кино",systemImage:"film").foregroundStyle(.secondary)
                Spacer()
                Button(action:close){Image(systemName:"xmark.circle.fill").font(.title2)}.buttonStyle(.plain).accessibilityLabel("Закрыть")
            }
            ForEach(entries){e in
                let saved=s.glossary(for:e.language).byID[e.id]
                let current=saved ?? e
                VStack(alignment:.leading,spacing:6){
                    Text(verbatim:e.word).font(.title3.bold()).lineLimit(2)
                    if current.definition.isEmpty { MissingWord(entry:current).environmentObject(s) }
                    else {
                        Text(verbatim:current.definition)
                            .foregroundStyle(Color(red:0.68,green:0.85,blue:1)).lineLimit(3).fixedSize(horizontal:false,vertical:true)
                    }
                    HStack {
                        Button {
                            s.archive.record(e,star:false)
                            s.save()
                        }label:{Label(saved == nil ? "В словарь" : "В словаре",systemImage:saved == nil ? "book" : "checkmark")}
                        .disabled(s.readOnly || saved != nil)
                        if !current.definition.isEmpty {
                            Button {
                                s.archive.practice(e){p in p.scheduled=true;p.due=nil}
                                s.save()
                            }label:{Label(current.readyForReview ? "В повторении" : "В повторение",systemImage:current.readyForReview ? "checkmark" : "plus")}
                            .disabled(s.readOnly || current.readyForReview)
                        }
                    }.buttonStyle(.bordered).controlSize(.regular)
                }
                Divider()
            }
            Button(action:review){Label("Разобрать фразу",systemImage:"text.magnifyingglass")}.buttonStyle(.borderless)
        }.padding(16).frame(width:360,alignment:.leading)
         .background(Color(red:0.06,green:0.11,blue:0.18),in:RoundedRectangle(cornerRadius:16))
         .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.18)).allowsHitTesting(false))
    }
}

struct SourceWords:View {
    let text:String
    let size:CGFloat
    let draft:Bool
    let captions:CaptionHints
    private var hints:[Gloss] { captions.hints }
    let targeted:Bool
    var viewport:CGFloat = 0
    var pick:(Int)->Void = {_ in}
    var body:some View {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        CaptionLayout(count:words.count,glosses:hints,inline:targeted,hintHeight:ceil(size*0.88),fixedTrack:targeted) {
            ForEach(words.indices,id:\.self) { i in
                Text(verbatim:words[i])
                    .font(.system(size:size,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.4)
                    .foregroundStyle(.white)
                    .overlay { MovieWordHit { pick(i) } }
                    .accessibilityAddTraits(.isButton).accessibilityAction { pick(i) }
            }
            ForEach(hints) { hint in
                Text(verbatim:hint.hint ?? "")
                    .font(.system(size:size*0.667,weight:.medium))
                    .foregroundStyle(Color(red:0.65,green:0.84,blue:1))
                    .lineLimit(1).minimumScaleFactor(0.70)

            }
        }
        .overlay(alignment:.bottomLeading) {
            if let phrase = captions.full {
                GeometryReader { bounds in
                    let region = PhraseSpace(size:size,sourceHeight:bounds.size.height,viewport:viewport)
                    ViewThatFits(in:.horizontal) {
                        if region.lines == 2 {
                            Text(verbatim:phrase).lineLimit(1).fixedSize()
                            Text(verbatim:PhraseSpace.balanced(phrase)).lineLimit(2).fixedSize()
                        }
                        Text(verbatim:phrase).lineLimit(region.lines).minimumScaleFactor(0.65)
                    }
                    .font(.system(size:region.font,weight:.medium))
                    .foregroundStyle(Color(red:0.65,green:0.84,blue:1))
                    .frame(width:bounds.size.width,height:region.height,alignment:.topLeading)
                    .offset(y:region.top)
                    .allowsHitTesting(false)
                }.allowsHitTesting(false)
            }
        }
        .transaction { $0.animation=nil }
        .shadow(color:.black.opacity(0.7),radius:0,x:0.5,y:0.5)
        .shadow(color:.black.opacity(0.7),radius:0,x:-0.5,y:-0.5)
        .accessibilityElement(children:.contain)
    }
}

private struct FloatingRequest: Equatable {
    var source:String
    let enabled:Bool
    let chat:UUID?
    let index:Int
    let demo:Bool
    let partial:Bool
    func displaying(_ text:String) -> Self {
        var copy = self
        copy.source = text
        return copy
    }
    func sameLine(as other:Self?) -> Bool {
        guard let other else { return false }
        return chat == other.chat && index == other.index && demo == other.demo
    }
}

private struct ExpiryKey:Equatable { let request:FloatingRequest; let paused:Bool }

struct FloatingCaptions: View {
    @EnvironmentObject var s:Session
    @EnvironmentObject var c:Cinema
    @Environment(\.accessibilityReduceMotion) var reduce
    @State private var hover = false
    @State private var output = TranslationBuffer()
    @State private var pump = TranslationPump()
    @State private var last:FloatingRequest?
    @State private var translator:TranslationSession?
    @State private var translatorLanguage = ""
    @State private var expired:FloatingRequest?
    @State private var error = false
    private var active:Bool { c.runningDemo || s.phase != .idle }
    private var paused:Bool { s.phase == .paused || s.resuming || c.pausedDemo }
    @State private var cursor = CaptionCursor()
    @State private var anchor:MovieAnchor?
    @State private var opened = false
    private var now:TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var confirmed:[String] { s.chat?.captions ?? [] }
    private var draft:[String] { s.finalOnly ? [] : CaptionSplitter.live(s.transcript.preview) }
    private func request(_ pieces:[String]) -> FloatingRequest {
        if let sample = c.sample {
            let previous = (c.sampleIndex + DemoScript.phrases.count - 1) % DemoScript.phrases.count
            if s.finalOnly && c.sampleDraft {
                return .init(source:c.sampleIndex == 0 ? "" : DemoScript.phrases[previous].last!,enabled:c.translatesSentence,chat:nil,index:previous,demo:true,partial:false)
            }
            return .init(source:sample,enabled:c.translatesSentence,chat:nil,index:c.sampleIndex,demo:true,partial:c.sampleDraft)
        }
        let lines = confirmed
        let newest = max(0,lines.count+pieces.count-1)
        let index = s.finalOnly && opened && cursor.session == s.current && cursor.confirmedOnly ? min(cursor.index,newest) : newest
        let partial = index >= lines.count
        var source = ""
        if s.phase != .idle && (s.phase != .preparing || s.resuming) {
            if !partial { source = !s.finalOnly && s.transcript.withdrawn ? "" : lines[index] }
            else if pieces.indices.contains(index-lines.count) { source = pieces[index-lines.count] }
        }
        return .init(source:source,enabled:c.translatesSentence,chat:s.current,index:index,demo:false,partial:partial)
    }
    private func glosses(_ key:FloatingRequest) -> CaptionHints {
        guard c.bilingual, c.translation != .sentence else { return CaptionHints() }
        if c.translation == .literal {return CaptionHints(hints:s.glossary.blocks(key.source,adaptive:false,single:true).filter{$0.hint != nil})}
        let request = SubtitleRequest(text:key.source,partial:key.partial,enabled:key.enabled && !error)
        return s.glossary.presentation(request,output:key.sameLine(as:last) && !error ? output : TranslationBuffer(),
                                       inline:true,adaptive:c.translation != .inline,savedOnly:c.translation == .personal)
    }
    private var pageMode:Bool { !c.bilingual || c.translation == .pages || c.translation == .literal }
    private func pageView(_ key:FloatingRequest,_ pieces:[String],_ bounds:CGSize)->some View {
        let limit=max(0,confirmed.count-12)
        let source=key.demo || s.finalOnly ? [key.source] : Array(confirmed.dropFirst(limit))+pieces
        let first=key.demo || s.finalOnly ? key.index : limit
        let font=min(CGFloat(c.font),max(14,bounds.height/(c.bilingual ? 2.35 : 1.4)))
        return MoviePages(sources:source,first:first,glossary:s.glossary,
                          measure:PageMeasure(width:bounds.width,font:font,bilingual:c.bilingual),
                          height:bounds.height,single:c.translation == .literal,paused:paused) { line,caption,word in
            c.pickWord(line,word:word,caption:caption,partial:key.demo || s.finalOnly ? key.partial : caption>=confirmed.count)
        }
            .id(key.demo || s.finalOnly ? key.index : 0)
    }
    private var status:String {
        if c.runningDemo { return "Демо" }
        if s.phase == .preparing { return "Подключение…" }
        if s.phase == .finishing { return "Завершение…" }
        if s.phase == .idle { return "Habla" }
        return s.fromPlayer ? c.name : "Микрофон"
    }
    private var motion:Animation? { nil }
    var body: some View {
        let pieces = draft
        let raw = request(pieces)
        let progress = MovieAnchor.resolve(previous:anchor,chat:raw.chat,index:raw.index,
                                           source:raw.source,drafts:pieces,immediate:!s.finalOnly && !raw.demo)
        let key = raw.displaying(progress.text)
        // Immediate mode follows the latest draft directly. Avoid a second
        // split and a cursor update for every word when no timer is needed.
        let play = s.finalOnly && !key.demo
            ? PlaybackKey(chat:s.current,committed:confirmed.count,paused:paused,index:cursor.index,text:key.source)
            : nil
        let controls = (hover || !active || paused) && c.unlocked
        let waiting = key.source.isEmpty || (expired == key && !paused && !c.runningDemo)
        VStack(spacing:4) {
            HStack(spacing:12) {
                Circle().fill(active && !paused ? (c.runningDemo ? Color.cyan : Color.orange) : Color.white.opacity(0.5)).frame(width:7,height:7)
                Text(status).font(.caption.weight(.semibold)).lineLimit(1)
                if paused { Text("Пауза").font(.caption) }
                if !key.source.isEmpty && !paused && !controls && !waiting {
                    Text(key.partial ? "Черновик" : "Подтверждено").font(.caption).lineLimit(1)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength:4).overlay(DragSurface())
                if controls {
                    if active {
                        Button { c.pause() } label: { Image(systemName:paused ? "play.fill":"pause.fill") }
                            .disabled(s.phase == .preparing || s.phase == .finishing).help(paused ? "Продолжить":"Пауза")
                        Button { c.stop() } label: { Image(systemName:"stop.fill") }.help("Стоп")
                    }
                    if !waiting {
                        Button { c.inspect(raw.source,index:raw.index,partial:raw.partial) } label: {
                            Image(systemName:"book")
                        }.help("Разобрать эту фразу").accessibilityLabel("Разобрать эту фразу")
                    }
                    Button { c.adjustFont(-2) } label: { Image(systemName:"textformat.size.smaller") }.help("Уменьшить текст")
                    Button { c.adjustFont(2) } label: { Image(systemName:"textformat.size.larger") }.help("Увеличить текст")
                    Button { s.finalOnly.toggle() } label: { Image(systemName:s.finalOnly ? "checkmark.circle.fill" : "bolt.fill") }.help(s.finalOnly ? "Показывать сразу" : "Только после подтверждения")
                    Button { c.bilingual.toggle() } label: { Text("RU").font(.headline).foregroundStyle(c.bilingual ? Color.cyan : .secondary) }
                        .help("Перевод · Правый клик для выбора режима")
                        .contextMenu {
                            ForEach(MovieTranslation.allCases,id:\.self) { mode in
                                Button { c.translation = mode; c.bilingual = true } label: {
                                    if c.bilingual && c.translation == mode { Label(mode.rawValue,systemImage:"checkmark") }
                                    else { Text(mode.rawValue) }
                                }
                            }
                        }
                    Button { c.reveal() } label: { Image(systemName:"slider.horizontal.3") }.help("Открыть Habla")
                    Button { c.close() } label: { Image(systemName:"xmark") }.help("Остановить и закрыть")
                } else {
                    Image(systemName:c.unlocked ? "ellipsis" : "lock.fill").font(.caption)
                }
            }.buttonStyle(.plain).font(.body).foregroundStyle(.white.opacity(controls ? 1 : 0.82)).frame(height:24)
            VStack(spacing:7) {
                if s.phase == .idle && !c.runningDemo && s.message != nil {
                    Text("Проверь сообщение в Habla").font(.headline)
                    Button("Открыть Habla") { c.reveal() }
                } else if waiting {
                    Text(paused ? "На паузе" : active ? (s.finalOnly && (c.runningDemo || !s.transcript.preview.isEmpty) ? "Жду подтверждения…" : "Жду речь · " + s.pack.short) : "Субтитры Habla").font(.title2.weight(.medium))
                    Text(active ? (c.runningDemo ? "Демо без звука" : s.fromPlayer ? "Проверь звук и выбранное приложение" : "Здесь появится текст") : "Перетащи окно и нажми «Начать» в Habla")
                        .font(.callout).foregroundStyle(.white.opacity(0.77))
                } else if pageMode {
                    GeometryReader { proxy in pageView(key,pieces,proxy.size) }
                } else {
                    GeometryReader { proxy in
                        // A constant size for this viewport keeps the prefix anchored as the line grows.
                        let size = min(CGFloat(c.font),max(14,proxy.size.width/23),max(14,(proxy.size.height-6)/(c.bilingual ? 4.4 : 2.5)))
                        VStack(alignment:.leading,spacing:5) {
                            let targeted = c.bilingual && c.translation != .sentence
                            let hints = glosses(key)
                            SourceWords(text:key.source,size:size,draft:key.partial,captions:hints,targeted:targeted,viewport:proxy.size.height) { word in
                                c.pickWord(key.source,word:word,caption:key.index,partial:key.partial)
                            }
                                .animation(motion,value:hints.hints.map(\.hint))
                            if c.bilingual && c.translation == .sentence {
                                let show = key.sameLine(as:last) && output.matches(key.source)
                                Text(error ? "Перевод недоступен · Проверь языковые пакеты" : show ? output.value : " ")
                                    .font(.system(size:size*0.77,weight:.medium))
                                    .foregroundStyle(Color(red:0.65,green:0.84,blue:1))

                                    .lineLimit(3).minimumScaleFactor(0.55)
                                    .frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }.frame(width:proxy.size.width,height:proxy.size.height,alignment:.topLeading)
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity).multilineTextAlignment(.leading)
             .shadow(color:.black.opacity(0.9),radius:3,y:1).background { if s.message == nil { DragSurface() } }
        }
        .padding(.horizontal,18).padding(.top,7).padding(.bottom,14)
        .background(Color(red:0.035,green:0.06,blue:0.10).opacity(c.opacity),in:RoundedRectangle(cornerRadius:20))
        .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.white.opacity(controls ? 0.24 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color(red:0.60,green:0.82,blue:1).opacity(!key.partial && !waiting ? 0.48 : 0),lineWidth:1.25))
        .overlay(alignment:.bottomTrailing) {
            if c.unlocked {
                Image(systemName:"arrow.down.right").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(.white.opacity(controls ? 0.85 : 0.28))
                    .frame(width:31,height:31).overlay(ResizeGrip(cinema:c))
            }
        }
        .environment(\.colorScheme,.dark).onHover { hover = $0 }
        .animation(motion,value:key).animation(motion,value:output.value).animation(motion,value:controls)
        .task(id:play) {
            guard !Task.isCancelled else { return }
            guard let play else {
                if opened { opened = false; cursor = CaptionCursor() }
                return
            }
            var next = cursor
            if !play.paused { next.setPaused(false,now:now) }
            next.update(chat:play.chat,committed:play.committed,drafts:0,finalOnly:true,now:now,opening:!opened)
            if play.paused { next.setPaused(true,now:now) }
            opened = true
            cursor = next
            guard !play.paused, next.index == play.index, let delay = next.delay(count:play.committed,characters:play.text.count,now:now) else { return }
            do { try await Task.sleep(for:.seconds(delay)) } catch { return }
            guard !Task.isCancelled else { return }
            next.index += 1
            next.started = now
            cursor = next
        }
        .onChange(of:progress.anchor,initial:true) { _,value in anchor = value }
        .onChange(of:key,initial:true) { _, next in
            error = false
            guard next.enabled,!next.source.isEmpty else {
                pump.stop()
                last = nil
                output = TranslationBuffer()
                return
            }
            if next.sameLine(as:last), next.source == output.source { pump.stop(); return }
            let scope = (next.demo ? "demo" : next.chat?.uuidString ?? "") + "/"+String(next.index)
            let request = SubtitleRequest(text:next.source,partial:next.partial,enabled:true)
            pump.submit(request,scope:scope,translate:{ text in
                let code = s.language
                if translator == nil || translatorLanguage != code {
                    let source = Locale.Language(identifier:code)
                    let status = await LanguageAvailability().status(from:source,to:Subtitles.russian)
                    try Task.checkCancellation()
                    guard status == .installed else {
                        return try await OfflineTranslator.shared.translate(text,from:code)
                    }
                    translator = TranslationSession(installedSource:source,target:Subtitles.russian)
                    translatorLanguage = code
                }
                guard let translator else { throw CancellationError() }
                return try await translator.translate(text).targetText
            }) { submitted, result in
                guard let result,!result.isEmpty else { error = true; translator = nil; return }
                error = false
                output.accept(result,for:submitted)
                last = FloatingRequest(source:submitted.text,enabled:true,chat:next.chat,index:next.index,demo:next.demo,partial:submitted.partial)
            }
        }
        .onDisappear { pump.stop() }
        .task(id:ExpiryKey(request:key,paused:paused)) {
            expired = nil
            guard !paused,!key.demo,!key.source.isEmpty else { return }
            do { try await Task.sleep(for:.seconds(8)) } catch { return }
            if !Task.isCancelled { expired = key }
        }
    }
}

struct PhraseReview: View {
    @EnvironmentObject var s:Session
    @Environment(\.dismiss) var dismiss
    let context:RecentPhrases
    @State private var selection:Selection?
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Разбор фразы").font(.title2.bold())
                Spacer()
                ModeMenu()
                Button("Готово") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,16)
            Text("Нажми на слово для перевода. Фразы здесь останутся на месте.")
                .font(.callout).foregroundStyle(.secondary).padding(.horizontal,16)
            ScrollView {
                VStack(alignment:.leading,spacing:8) {
                    ForEach(context.lines.indices.reversed(),id:\.self) { i in
                        let line = context.lines[i]
                        let first = i == context.lines.count-1
                        if first && context.draft {
                            Label("Черновик на момент выбора",systemImage:"clock").font(.caption).foregroundStyle(.secondary)
                        }
                        if !first && i == context.lines.count-2 {
                            Text("Перед этим").font(.headline).padding(.top,6)
                        }
                        Bubble(line:line,current:first) { index in
                            let items = s.lookup(line,at:index,source:context.source)
                            guard !items.isEmpty else { return }
                            selection = Selection(entries:Array(items.reversed()))
                            guard !s.readOnly else { return }
                            s.archive.recordLookup(items)
                            s.save()
                        }
                    }
                }.padding(.horizontal,16)
            }
            if let selection {
                ScrollView {
                    TranslationCard(selection:selection) { self.selection = nil }.id(selection.id)
                }.frame(maxHeight:245).padding(.horizontal,16)
            }
        }.padding(.vertical,16).frame(width:470,height:510).background(paper)
    }
}

struct MovieView: View {
    @EnvironmentObject var s:Session
    @EnvironmentObject var c:Cinema
    @EnvironmentObject var subtitles:Subtitles
    @State private var options = false
    var disabled:Bool { s.phase != .idle || c.runningDemo }
    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text("Кино").font(.largeTitle.bold())
                Spacer()
                Button { options = true } label: { Label(s.backend.rawValue,systemImage:"slider.horizontal.3") }.disabled(disabled)
            }.padding(.horizontal,18)
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    VStack(alignment:.leading,spacing:12) {
                        Label("Звук приложения",systemImage:"speaker.wave.2.fill").font(.headline)
                        HStack {
                            Picker("Источник",selection:$c.selected) {
                                Text("Выбери браузер или плеер").tag(Int32(0))
                                ForEach(c.players,id:\.processIdentifier) { player in
                                    Text(player.localizedName ?? "Плеер").tag(player.processIdentifier)
                                }
                            }.labelsHidden()
                            Button { c.refreshPlayers() } label: { Image(systemName:"arrow.clockwise") }.help("Обновить список")
                        }.disabled(disabled)
                        Text("Слышны все вкладки выбранного приложения. Микрофон выключен. Для звука macOS может запросить разрешение на запись экрана и системного звука.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        if s.phase != .idle {
                            Label(s.phase == .paused ? "На паузе" : s.phase == .preparing ? "Подключение…" : "Источник · " + c.name,systemImage:"waveform").foregroundStyle(accentInk)
                        }
                    }.padding(16).background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
                    VStack(alignment:.leading,spacing:12) {
                        HStack {
                            Label("Поверх окон",systemImage:"macwindow.on.rectangle").font(.headline)
                            Spacer()
                            Button(c.visible ? "Вернуть вниз" : "Показать") { if c.visible { c.reset() } else { c.show() } }
                        }
                        if c.runningDemo, let sample = c.sample, !s.finalOnly || !c.sampleDraft {
                            Button("Разобрать фразу из демо",systemImage:"book") {
                                c.inspect(sample,index:c.sampleIndex,partial:c.sampleDraft)
                            }
                        } else if !c.runningDemo, s.fromPlayer, let lines = s.chat?.captions, let last = lines.last {
                            Button("Последние фразы",systemImage:"book") {
                                c.inspect(last,index:lines.count-1,partial:false)
                            }
                        }
                        TimingPicker()
                        Toggle("Русский перевод",isOn:$c.bilingual)
                        if c.bilingual {
                            Picker("Перевод",selection:$c.translation) {
                                ForEach(MovieTranslation.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.menu)
                            if c.translation == .pages { Text("Страницы без прокрутки. Перевод по смысловым блокам. Минимальный интервал смены — 1,2 с.") } else if c.translation == .literal { Text("Отдельная подсказка для каждого известного слова.") } else if c.translation == .inline {
                                Text("Сначала видны словарные подсказки. Если перевод сложно разделить по словам, он появится целиком под фразой.")
                                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                            } else if !c.translatesSentence {
                                Text(c.translation == .personal ? "Подсказки только для сохранённых слов и выражений, которые ты ещё учишь." : "Подсказки из локального словаря. Отметь слово как «Знаю», чтобы скрыть перевод.")
                                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                            }
                        }
                        if c.translatesSentence && !subtitles.bundled && subtitles.status != .installed {
                            Button(subtitles.preparing ? "Подготовка…" : "Загрузить перевод " + subtitles.code + " → RU") { subtitles.download() }.disabled(subtitles.preparing)
                        }
                        Stepper("Размер текста · \(c.font)",onIncrement:{ c.adjustFont(2) },onDecrement:{ c.adjustFont(-2) })
                        Stepper("Ширина окна · \(c.width)",value:$c.width,in:400...8192,step:40)
                        Button("Стандартный размер") { c.defaultSize() }.buttonStyle(.borderless)
                        HStack { Text("Фон"); Slider(value:$c.opacity,in:0.15...1); Text(c.opacity,format:.percent.precision(.fractionLength(0))).monospacedDigit() }
                        Toggle("На всех мониторах",isOn:$c.mirror)
                        if !c.mirror && NSScreen.screens.count > 1 {
                            Menu("Перенести на монитор") {
                                ForEach(NSScreen.screens,id:\.self) { screen in
                                    Button(screen.localizedName) { if !c.visible { c.show() }; c.place(on:screen) }
                                }
                            }
                        }
                        if c.visible {
                            Toggle("Пропускать клики к видео",isOn:Binding(get:{ !c.unlocked },set:{ _ in c.toggleLock() }))
                            Button("Закрыть плавающее окно") { c.hide() }.buttonStyle(.borderless)
                        }
                        Text("Нажми на слово, чтобы сохранить его или добавить в повторение. Перетаскивай окно за свободное место, меняй размер за угол. При пропуске кликов выбор слов отключён. Наведи курсор для управления. Когда Habla свёрнута, нажми значок субтитров в строке меню.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }.padding(16).background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
                    if s.phase == .idle {
                        Button(c.runningDemo ? "Завершить демо" : "Демо поверх окон без захвата звука") {
                            if c.runningDemo { c.close() } else { c.demo() }
                        }.buttonStyle(.borderless).frame(maxWidth:.infinity)
                    }
                }.padding(.horizontal,16)
            }
            if !c.runningDemo {
                HStack {
                    if s.phase == .idle {
                        Button { if s.ready { c.startPlayer() } else { options = true } } label: {
                            Label(s.ready ? "Начать" : "Настроить Apple",systemImage:"play.fill").frame(maxWidth:.infinity)
                        }.buttonStyle(.borderedProminent).disabled(s.readOnly || c.selected == 0 && s.ready)
                    } else {
                        if s.phase == .live || s.phase == .paused {
                            Button(s.phase == .paused ? "Продолжить":"Пауза") { c.pause() }
                        }
                        Button("Стоп") { c.stop() }.disabled(s.phase == .finishing)
                    }
                }.controlSize(.large).padding(.horizontal,16).padding(.bottom,8)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(paper)
        .toggleStyle(.switch).onAppear { if !disabled { c.refreshPlayers() } }
        .sheet(isPresented:$options) { Options() }
    }
}
#endif
