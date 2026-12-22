import SwiftUI
import Translation

@MainActor
final class Subtitles: ObservableObject {
    static let russian = Locale.Language(identifier:"ru")
    // Source of phrase translation. Follows the learned language.
    @Published private(set) var source = Locale.Language(identifier:UserDefaults.standard.string(forKey:"language") ?? "es")
    var code: String { source.minimalIdentifier.uppercased() }
    @Published var mode = ReadingMode(rawValue: UserDefaults.standard.string(forKey:"readingMode") ?? "") ??
        (UserDefaults.standard.object(forKey:"parallelRU") as? Bool == false ? .original : .gloss) {
        didSet { UserDefaults.standard.set(mode.rawValue,forKey:"readingMode") }
    }
    var enabled: Bool { mode == .sentences || mode == .gloss }
    @Published var status: LanguageAvailability.Status?
    @Published var preparing = false
    @Published var request: TranslationSession.Configuration?
    private var translator: TranslationSession?
    private var monitor: Task<Void,Never>?
    private var serial = 0

    var bundled:Bool {
#if os(macOS)
        OfflineTranslator.shared.supports(source.minimalIdentifier)
#else
        false
#endif
    }
    var active: Bool { enabled && (status == .installed || bundled) }
    func use(_ language:String) {
        let next = Locale.Language(identifier:language)
        guard next != source else { return }
        source = next
        translator = nil
        request = nil
        status = nil
        preparing = false
        monitor?.cancel()
        monitor = nil
        Task { await check() }
    }
    func check() async {
        serial += 1
        let revision = serial
        let result = await LanguageAvailability().status(from:source,to:Self.russian)
        guard serial == revision else { return }
        if result != .installed { translator = nil }
        if result == .installed {
            monitor?.cancel()
            monitor = nil
            preparing = false
        }
        status = result
    }
    func download() {
        guard !preparing else { return }
        preparing = true
        if request == nil { request = .init(source: source,target: Self.russian) }
        else { request?.invalidate() }
        // System downloads can outlive the confirmation sheet.
        monitor?.cancel()
        monitor = Task { [weak self] in
            for i in 1...120 {
                do { try await Task.sleep(for:.seconds(5)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                await self.check()
                if self.status == .installed { return }
                if i == 12 { self.preparing = false }
            }
        }
    }
    func translate(_ text: String) async throws -> String {
        try Task.checkCancellation()
        guard active else { throw CancellationError() }
#if os(macOS)
        if status != .installed {
            return try await OfflineTranslator.shared.translate(text,from:source.minimalIdentifier)
        }
#endif
        let session = translator ?? TranslationSession(installedSource:source,target:Self.russian)
        translator = session
        let result = try await session.translate(text)
        try Task.checkCancellation()
        return result.targetText
    }
}

// Never request a download or contact a server during a lookup.
@MainActor
enum WordTranslation {
    static func lookup(_ text:String, from code:String) async -> [String:String] {
        let source=Locale.Language(identifier:code)
        let status=await LanguageAvailability().status(from:source,to:Subtitles.russian)
        let unavailable=["hint":"Не удалось перевести. Введи свой вариант."]
        guard !Task.isCancelled else { return unavailable }
        func answer(_ value:String?) -> [String:String]? {
            guard let text=value?.trimmingCharacters(in:.whitespacesAndNewlines),
                  text.utf16.count<=600,text.range(of:"[а-яА-ЯёЁ]",options:.regularExpression) != nil else {return nil}
            return ["translation":text]
        }
        if status == .installed {
            let service=TranslationSession(installedSource:source,target:Subtitles.russian)
            if let response=try? await service.translate(text),let result=answer(response.targetText) {return result}
        }
#if os(macOS)
        if OfflineTranslator.shared.supports(code) {
            return answer(try? await OfflineTranslator.shared.translate(text,from:code)) ?? unavailable
        }
#endif
        if status != .installed {
            return ["hint":status == .supported
                ? "Для слов вне словаря открой «Модели и словари» → «Переводит фразы» и скачай пакет Apple."
                : "Для этого языка нет перевода на устройстве."]
        }
        return unavailable
    }
}

struct TranslationBar: View {
    @EnvironmentObject var subtitles: Subtitles
    var body: some View {
        if subtitles.enabled && !subtitles.active, let status = subtitles.status {
            HStack(spacing:8) {
                Image(systemName:"translate")
                if subtitles.preparing {
                    ProgressView().controlSize(.small)
                    Text("Подготовка перевода…")
                } else if status == .supported {
                    Text("Для перевода нужен пакет \(subtitles.code) → RU")
                    Spacer()
                    Button("Загрузить") { subtitles.download() }.buttonStyle(.bordered)
                } else { Text("Перевод \(subtitles.code) → RU недоступен на устройстве") }
            }.font(.callout).padding(.horizontal,16).padding(.vertical,6)
        }
    }
}

enum ReadingMode: String, CaseIterable {
    case gloss = "Блоки"
    case literal = "По словам"
    case adaptive = "Только незнакомые"
    case personal = "Только из словаря"
    case sentences = "По фразам"
    case original = "Оригинал"
    // Same words as on the phone. Raw values stay as stored.
    var title: String {
        switch self {
        case .gloss: return "Перевод под словами"
        case .literal: return "Каждое слово отдельно"
        case .adaptive: return "Только незнакомые"
        case .personal: return "Только из моего словаря"
        case .sentences: return "Перевод под фразой"
        case .original: return "Без перевода"
        }
    }
    var explanation: String {
        switch self {
        case .gloss: return "Слова и устойчивые выражения"
        case .sentences: return "Одна строка со смыслом всей фразы"
        case .adaptive: return "Слова с уровнем «Знаю» остаются без подписи"
        case .original: return "Коснись слова, чтобы узнать значение"
        case .literal: return "Без объединения в выражения"
        case .personal: return "Слова, которые ты сохраняешь"
        }
    }
    var icon: String {
        switch self {
        case .gloss, .literal: return "textformat.abc"
        case .adaptive: return "lightbulb"
        case .personal: return "book"
        case .sentences: return "translate"
        case .original: return "text.alignleft"
        }
    }
}

struct ModeMenu: View {
    @EnvironmentObject var subtitles: Subtitles
    private func choices(_ modes:[ReadingMode]) -> some View {
        ForEach(modes,id:\.self) { m in
            Button { subtitles.mode = m } label: {
                Label(m.title,systemImage:subtitles.mode == m ? "checkmark" : m.icon)
                Text(m.explanation)
            }
        }
    }
    var body: some View {
        Menu {
            choices([.gloss,.sentences,.adaptive,.original])
            Menu("Ещё") { choices([.literal,.personal]) }
        } label: {
            Label(subtitles.mode.title,systemImage:subtitles.mode.icon)
                .labelStyle(.iconOnly).font(.title3).frame(minWidth:30,minHeight:30)
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        #endif
        .fixedSize()
        .help(subtitles.mode.title)
    }
}

// Only the original determines the number of reserved lines.
private struct PhraseLayout: Layout {
    let reserved: Bool
    let characters: Int
    // Room comes from the length of the original, before a translation exists.
    private func rows(_ width:CGFloat) -> CGFloat { max(1,(CGFloat(characters)*8/max(1,width)).rounded(.up)) }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) -> CGSize {
        let source = subviews[0].sizeThatFits(.init(width:proposal.width,height:nil))
        let track:CGFloat = reserved ? rows(proposal.width ?? source.width)*18+2 : 0
        return CGSize(width:reserved ? proposal.width ?? source.width : source.width,height:source.height + track)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        let width = bounds.width
        let source = subviews[0].sizeThatFits(.init(width:width,height:nil))
        subviews[0].place(at:bounds.origin,anchor:.topLeading,proposal:.init(source))
        if subviews.count > 1 {
            subviews[1].place(at:CGPoint(x:bounds.minX,y:bounds.minY+source.height+2),anchor:.topLeading,
                              proposal:.init(width:width,height:max(0,bounds.height-source.height-2)))
        }
    }
}

extension Bubble {
    init(line:String,language:String? = nil,current:Bool = false,tap:@escaping (Int) -> Void) {
        self.init(line:line,language:language,current:current,tap:{ i,_ in tap(i) })
    }
}

struct Bubble: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var subtitles: Subtitles
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @ScaledMetric(relativeTo:.callout) private var hintHeight: CGFloat = 16
    let line: String
    var sentence:CaptionSplitter.Sentence? = nil
    var language:String? = nil
    var partial = false
    var current = false
    var voice:Int? = nil
    // Sentences of one turn share a bubble: flat edges between them.
    var joined = false
    var open = false
    var tap: (Int,String?) -> Void
    @State var output = TranslationBuffer()
    @State private var pump = TranslationPump()
    @State private var appeared = false

    private var fill: Color {
        if let voice {
            switch voice {
            case 0:return adaptive(0xC5E2FF,0x173E61)
            case 1:return adaptive(0xD1F5E9,0x153F39)
            case 2:return adaptive(0xEADFFF,0x392D59)
            case 3:return adaptive(0xFFE4CA,0x56351D)
            case 4:return adaptive(0xFBE1EE,0x532A40)
            case 5:return adaptive(0xF2EFC8,0x49421C)
            default:break
            }
        }
        if current && voice==nil { return accentInk.opacity(0.13) }
        return scheme == .dark ? Color.white.opacity(0.055) : .white
    }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration:0.19) }
    private var hintInk: Color {
        adaptive(0x235F92,0x91C2EB)
    }

    var body: some View {
        let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
        let mode = subtitles.mode
        let targeted = mode == .adaptive || mode == .personal
        let inline = mode == .gloss || mode == .literal || targeted
        let glossary = session.glossary(for:language ?? session.language)
        let whole = sentence?.text ?? line
        let last = sentence?.last ?? true
        let known = glossary.phrase(whole)
        let source = mode == .sentences ? whole : line
        let request = SubtitleRequest(text:source,partial:partial,enabled:subtitles.active && (mode != .sentences || last && known == nil))
        let pending = output.pending(request)
        let full = known ?? (output.source == whole ? output.value : nil)
        let select: (Int) -> Void = { i in tap(i,full) }
        let presentation = glossary.presentation(request,output:output,inline:inline,adaptive:targeted,savedOnly:mode == .personal)
        let hints = (mode == .literal ? glossary.blocks(line,adaptive:false,single:true).filter{$0.hint != nil} : presentation.full != nil && mode == .gloss ? glossary.blocks(line,adaptive:false).filter { $0.hint != nil } : presentation.hints)
            .filter { block in
                guard block.words.count == 1, let word = block.words.first else { return true }
                return glossary.saved[word.trimmingCharacters(in:.punctuationCharacters).lowercased()] != nil
                    || !QuietWords.contains(word,language:language ?? session.language)
            }
        let shape = UnevenRoundedRectangle(topLeadingRadius:joined ? 0 : 16,bottomLeadingRadius:open ? 0 : 16,bottomTrailingRadius:open ? 0 : 16,topTrailingRadius:joined ? 0 : 16,style:.continuous)
        PhraseLayout(reserved:mode == .sentences && last && (subtitles.active || known != nil),characters:whole.count) {
            CaptionLayout(count:words.count,glosses:hints,inline:inline,
                          hintHeight:hintHeight) {
                ForEach(words.indices,id:\.self) { i in
                    Button { select(i) } label: {
                        Text(words[i]).font(.system(size:24,weight:.medium))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(readingInk.opacity(partial ? 0.72 : 1))
                            .padding(.vertical,1).contentShape(Rectangle())
                            .contentTransition(.opacity)
                    }.buttonStyle(.plain).accessibilityHint("Перевести слово")
                        .transition(.opacity)
                }
                ForEach(hints) { block in
                    Button { select(block.id) } label: {
                        Text(block.hint ?? "").font(.system(size:14)).lineLimit(1).minimumScaleFactor(0.85)
                            .multilineTextAlignment(.center).foregroundStyle(hintInk)
                            .contentTransition(.opacity)
                    }.buttonStyle(.plain).transition(.opacity)
                }
            }
            if mode == .sentences, last, let text = known ?? presentation.full {
                Text(text).font(.system(size:14)).minimumScaleFactor(0.8)
                    .foregroundStyle(hintInk.opacity(pending ? 0.8 : 1))
                    .contentTransition(.opacity)
            }
        }
        .padding(.horizontal,14).padding(.top,joined ? 5 : 10).padding(.bottom,open ? 3 : 10)
        .frame(maxWidth:voice == nil ? .infinity : nil,alignment:.leading)
        .background(fill,in:shape)
        .animation(motion,value:line)
        .animation(motion,value:current)
        .animation(motion,value:partial)
        .animation(motion,value:output.value)
        .animation(motion,value:mode)
        .animation(motion,value:hints.map(\.hint))
        
        .onAppear { withAnimation(motion) { appeared = true } }
        .onChange(of:request,initial:true) { _, latest in
            guard latest.enabled,output.source != latest.text else { pump.stop(); return }
            output.failed = nil
            pump.submit(latest,gap:1400,translate:{ try await subtitles.translate($0) }) { submitted, result in
                if let result { output.accept(result,for:submitted) }
                else {
                    output.failed = submitted
                    Task { await subtitles.check() }
                }
            }
        }
        .onDisappear { pump.stop() }
    }
}

// Ephemeral reply aid. This view has no archive or audio input dependency.
struct ReplyComposer:View {
    @EnvironmentObject private var subtitles:Subtitles
    @State private var input:String
    @State private var output = ""
    @State private var status:LanguageAvailability.Status?
    @State private var translator:TranslationSession?
    @State private var download:TranslationSession.Configuration?
    @State private var preparing = false
    @State private var issue:String?
    @State private var attempt = 0
    @FocusState private var editing:Bool
    let close:()->Void

    init(initial:String = "",close:@escaping ()->Void) {
        _input = State(initialValue:initial)
        self.close = close
    }

    private var phrase:String { input.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func check() async {
        let availability = await LanguageAvailability().status(from:Subtitles.russian,to:subtitles.source)
        guard !Task.isCancelled else { return }
        status = availability
        if availability == .installed {
            translator = TranslationSession(installedSource:Subtitles.russian,target:subtitles.source)
            attempt += 1
        } else { translator = nil }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Как сказать?").font(.headline)
                Text("RU → " + subtitles.code).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action:close) { Image(systemName:"xmark.circle.fill").font(.title2) }
                    .buttonStyle(.plain).accessibilityLabel("Закрыть подсказку")
            }
            HStack {
                TextField("Напиши ответ по-русски",text:$input,axis:.vertical)
                    .lineLimit(1...3).textFieldStyle(.roundedBorder).focused($editing)
                if !input.isEmpty {
                    Button { input = ""; editing = true } label: { Image(systemName:"delete.left") }
                        .buttonStyle(.borderless).accessibilityLabel("Очистить ответ")
                }
            }
            if preparing || status == nil {
                ProgressView("Проверяю языковые пакеты…").controlSize(.small)
            } else if status == .supported {
                Button("Загрузить перевод RU → " + subtitles.code) {
                    preparing = true
                    issue = nil
                    if download == nil { download = .init(source:Subtitles.russian,target:subtitles.source) }
                    else { download?.invalidate() }
                }
            } else if status != .installed {
                Text("Перевод RU → \(subtitles.code) недоступен на этом устройстве.").foregroundStyle(.secondary)
            } else if !phrase.isEmpty && issue == nil {
                if output.isEmpty { ProgressView().controlSize(.small) }
                else {
                    let reply = Text(verbatim:output).font(.title3.weight(.medium)).foregroundStyle(accentInk)
                        .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                        .fixedSize(horizontal:false,vertical:true)
                    if output.count <= 75 {
                        reply
                    } else {
                        ScrollView { reply }.frame(height:88).scrollBounceBehavior(.basedOnSize)
                    }
                }
            }
            if let issue {
                HStack {
                    Text(issue).font(.callout).foregroundStyle(.secondary)
                    Button("Повторить") { Task { await check() } }.buttonStyle(.borderless)
                }
            }
        }
        .padding(14).background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
        .task { editing = true; await check() }
        .translationTask(download) { service in
            do { try await service.prepareTranslation() }
            catch { if !Task.isCancelled { issue = "Не удалось загрузить пакет." } }
            await check()
            preparing = false
        }
        .task(id:Request(phrase:phrase,attempt:attempt)) {
            output = ""
            guard let translator else { return }
            issue = nil
            guard !phrase.isEmpty else { return }
            let source = phrase
            do {
                try await Task.sleep(for:.milliseconds(280))
                let translated = try await translator.translate(source)
                try Task.checkCancellation()
                guard source == phrase else { return }
                output = translated.targetText
                if output.isEmpty { issue = "Перевод пуст." }
            } catch {
                if !Task.isCancelled && source == phrase { issue = "Не удалось перевести ответ." }
            }
        }
    }
    private struct Request:Equatable {
        let phrase:String
        let attempt:Int
    }
}

#if os(macOS)
import Foundation
import JavaScriptCore

// One JavaScriptCore VM for the active language. No browser, file or network
// API is exposed to the engine. Only the signed application resources are loaded.
actor OfflineTranslator {
    static let shared=OfflineTranslator()
    private var current:String?
    private var vm:JSContext?
    private var idle:Task<Void,Never>?
    private var generation=0
    private struct Manifest:Decodable {
        struct Translator:Decodable {
            struct File:Decodable { let file:String, role:String, bytes:Int }
            let parts:[String:[File]]
            let routes:[String:[String]]
        }
        let translator:Translator
    }
    private let root:URL
    private let script:URL
    private let models:Manifest.Translator?
    private let available:Set<String>
    enum Failure:Error { case unavailable, engine }
    init(root:URL=Bundle.main.resourceURL ?? Bundle.main.bundleURL,script:URL?=nil){
        self.root=root
        let file=script ?? root.appendingPathComponent("translator.js")
        self.script=file
        let catalog=try? JSONDecoder().decode(Manifest.self,from:Data(contentsOf:root.appendingPathComponent("packs.json"))).translator
        models=catalog
        var ready=Set<String>()
        if let catalog,FileManager.default.fileExists(atPath:file.path) {
            for (code,path) in catalog.routes where !path.isEmpty {
                let present=(["engine"]+path).allSatisfy { part in
                    guard let files=catalog.parts[part],!files.isEmpty else {return false}
                    return files.allSatisfy { FileManager.default.fileExists(atPath:root.appendingPathComponent($0.file).path) }
                }
                if present {ready.insert(code)}
            }
        }
        available=ready
    }
    nonisolated func supports(_ code:String)->Bool {available.contains(code)}
    private func load(_ code:String)throws->JSContext {
        guard supports(code),let models,let path=models.routes[code],let context=JSContext() else {throw Failure.unavailable}
        func data(_ group:String,_ role:String)throws->Data {
            guard let info=models.parts[group]?.first(where:{$0.role==role}) else {throw Failure.unavailable}
            let bytes=try Data(contentsOf:root.appendingPathComponent(info.file),options:.mappedIfSafe)
            guard bytes.count==info.bytes else {throw Failure.unavailable}
            return bytes
        }
        func buffer(_ group:String,_ role:String)throws->JSValue {
            let bytes=try data(group,role)
            guard let array=JSObjectMakeTypedArray(context.jsGlobalContextRef,kJSTypedArrayTypeUint8Array,bytes.count,nil),
                  let target=JSObjectGetTypedArrayBytesPtr(context.jsGlobalContextRef,array,nil) else {throw Failure.engine}
            bytes.copyBytes(to:target.assumingMemoryBound(to:UInt8.self),count:bytes.count)
            return JSValue(jsValueRef:array,in:context)
        }
        func check() throws {
            if context.exception != nil {throw Failure.engine}
        }
        context.evaluateScript("var performance={now:()=>Date.now()};")
        context.evaluateScript(try String(contentsOf:script,encoding:.utf8))
        try check()
        context.objectForKeyedSubscript("prepareOffline")?.call(withArguments:[try buffer("engine","wasm")])
        try check()
        context.evaluateScript(String(decoding:try data("engine","glue"),as:UTF8.self))
        try check()
        for part in path {
            try Task.checkCancellation()
            context.objectForKeyedSubscript("addModel")?.call(withArguments:[part,try buffer(part,"vocab"),try buffer(part,"model"),try buffer(part,"lex")])
            try check()
        }
        return context
    }
    func translate(_ text:String,from code:String)throws->String {
        try Task.checkCancellation()
        guard !text.isEmpty, text.utf16.count<=4000 else {throw Failure.unavailable}
        if current != code || vm==nil {
            vm=nil
            vm=try load(code)
            current=code
        }
        generation+=1
        let id=generation
        idle?.cancel()
        idle=Task { [weak self] in
            try? await Task.sleep(for:.seconds(180))
            if !Task.isCancelled {await self?.release(id)}
        }
        try Task.checkCancellation()
        guard let result=vm?.objectForKeyedSubscript("translate")?.call(withArguments:[text]),
              vm?.exception==nil,result.isString,let value=result.toString(),!value.isEmpty else {
            vm=nil
            throw Failure.engine
        }
        return value
    }
    private func release(_ id:Int) { if id==generation {vm=nil;current=nil} }
}
#endif
