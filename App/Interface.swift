import SwiftUI
import AVFoundation

#if os(macOS)
import AppKit
func adaptive(_ light: UInt32,_ dark: UInt32) -> Color {
    Color(nsColor:NSColor(name:nil) { mode in
        let rgb = mode.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark : light
        return NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    })
}
#else
import UIKit
func adaptive(_ light: UInt32,_ dark: UInt32) -> Color {
    Color(uiColor:UIColor { trait in
        let rgb = trait.userInterfaceStyle == .dark ? dark : light
        return UIColor(red:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    })
}
#endif
let accentInk = adaptive(0x216BB2,0x81BBF2)
let readingInk = adaptive(0x1D2F43,0xE2EAF3)
let paper = adaptive(0xF0F4F8,0x17212B)
let coral = Color(red:0.87,green:0.31,blue:0.21)
// The person's choice. Cinema stays dark in every theme.
enum Theme: String, CaseIterable {
    case auto, light, dark
    var title: String { [.auto:"Как в системе",.light:"Светлая",.dark:"Тёмная"][self]! }
}
struct Themed: ViewModifier {
    @AppStorage("theme") private var theme = Theme.auto
    func body(content: Content) -> some View {
        #if os(macOS)
        content.onChange(of:theme,initial:true) {
            NSApp.appearance = theme == .auto ? nil : NSAppearance(named:theme == .dark ? .darkAqua : .aqua)
        }
        #else
        content.preferredColorScheme(theme == .auto ? nil : theme == .dark ? .dark : .light)
        #endif
    }
}
struct Selection: Identifiable {
    let id = UUID()
    let entries: [Entry]
    var full: String? = nil
    var sentence: String? = nil
}

struct MissingWord: View {
    @EnvironmentObject var session: Session
    let entry:Entry
    @State private var result=[String:String]()
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            if let text=result["translation"] {
                Text(text)
                Text("Машинный перевод · проверь значение").font(.caption).foregroundStyle(.secondary)
                Button("В словарик") {
                    session.archive.edit(entry) { $0.customMeaning=text }
                    session.archive.practice(entry) { $0.scheduled=true; $0.due=nil }
                    session.save()
                }.disabled(session.readOnly)
            } else {
                Text(result["hint"] ?? "Ищу перевод на устройстве…").foregroundStyle(.secondary)
            }
        }.task(id:entry.id) {
            result=[:]
            let value=await WordTranslation.lookup(entry.word,from:entry.language)
            if !Task.isCancelled { result=value }
        }
    }
}

struct TranslationCard: View {
    @EnvironmentObject var session: Session
    let selection: Selection
    var close: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text((selection.entries.first?.language.uppercased() ?? session.pack.short) + "   →   RU").font(.caption.bold()).foregroundStyle(accentInk)
                Spacer()
                Button(action:close) { Image(systemName:"xmark.circle.fill").font(.title2) }.buttonStyle(.plain).accessibilityLabel("Закрыть")
            }
            ForEach(selection.entries) { e in
                let selected = session.glossary(for:e.language).byID[e.id] ?? e
                let starred = selected.favorite
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(e.word).font(.title3.bold())
                        if e.lemma.lowercased() != e.word.lowercased() { Text("Начальная форма · " + e.lemma).foregroundStyle(.secondary) }
                        if selected.definition.isEmpty { MissingWord(entry:selected) }
                        else { Text(selected.definition.components(separatedBy:" · ").prefix(3).joined(separator:" · ")).font(.body) }
                    }
                    Spacer()
                    Button {
                        session.archive.record(e,star:true)
                        session.save()
                    } label: {
                        Image(systemName:starred ? "star.fill":"star").font(.title2).foregroundStyle(.orange).frame(width:44,height:44)
                    }.disabled(session.readOnly).buttonStyle(.plain).accessibilityLabel(starred ? "Убрать из избранного":"В избранное")
                }
                if e.id == selection.entries.first?.id,
                   let full = selection.full ?? session.glossary(for:e.language).phrase(selection.sentence ?? e.example),
                   e.word.split(separator:" ").count < (selection.sentence ?? e.example).split(separator:" ").count {
                    VStack(alignment:.leading,spacing:2) {
                        Text("Вся фраза").font(.caption).foregroundStyle(.secondary)
                        Text(full)
                    }
                }
                if !selected.definition.isEmpty && !session.readOnly {
                    Button {
                        if !selected.progress.scheduled {
                            session.archive.practice(selected) { $0.scheduled = true; $0.due = nil }
                            session.save()
                        }
                        close()
                    } label: {
                        Label(selected.progress.scheduled ? "Готово" : "В словарик",
                              systemImage:selected.progress.scheduled ? "checkmark" : "plus")
                            .frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                    DisclosureGroup("Изменить перевод или уровень") { LearningControls(entry:selected) }
                } else {
                    LearningControls(entry:selected)
                }
                if e.id != selection.entries.last?.id { Divider() }
            }
        }.padding(16).background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).stroke(.secondary.opacity(0.2)))
    }
}

struct TimingPicker: View {
    @EnvironmentObject var s:Session
    var body:some View {
        Picker("Показывать текст",selection:$s.finalOnly) {
            Text("Сразу").tag(false)
            Text("Целыми фразами").tag(true)
        }.pickerStyle(.segmented).labelsHidden()
        Text(s.finalOnly ? "Фраза появляется целиком и больше не меняется. При длинной речи возможна пауза." : "Текст виден сразу. Последние слова могут уточняться.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
}

struct Feed: View {
    @EnvironmentObject var subtitles: Subtitles
    @EnvironmentObject var session: Session
    let chat: Conversation?
    var highlight:Int? = nil
    var live = false
    var sampleDraft: String? = nil
    var playDemo: (() -> Void)? = nil
    @State private var selection: Selection?
    @State private var follow = true
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var scrollTicket = 0
    @State private var askVoice = false
    var preview: String { session.finalOnly ? "" : sampleDraft ?? (live ? session.steady.shown : "") }
    // Rows with a chosen or guessed speaker keep their own bubbles.
    private var plain:Bool {
        #if VOICE_ENGINE
        if session.voiceQueue != nil { return chat?.reviews?.isEmpty != false }
        #endif
        return chat?.attribution?.isEmpty != false && chat?.reviews?.isEmpty != false
    }
    private func joins(_ index:Int,_ rows:ReadingLine.Rows) -> Bool {
        guard index > 0, let chat else { return false }
        let confirmed = rows.confirmed.count
        if index < confirmed { return !chat.turns.contains(index) }
        return index > confirmed || sampleDraft == nil && session.turn.draftJoins
    }
    // An unclear reply stays where it was said and changes nobody's name.
    private func speakers(_ rows:ReadingLine.Rows) -> [Int] {
        var result=[Int]()
        guard live,sampleDraft==nil,plain,let known=chat?.attribution else{return result}
        for i in 0..<rows.count {
            let tag=i<rows.confirmed.count ? known[i] ?? -1 : -1
            // A separate short «no» may be another person: ask instead of guessing.
            let same = i>=rows.confirmed.count || known[i] == -2 || chat?.near.contains(i) == true
            result.append(tag>=0 ? tag : i>0 && same && joins(i,rows) ? result[i-1] : tag)
        }
        return result
    }
    // Confirmed replies that stand under one name.
    private func replies(_ first:Int,_ rows:ReadingLine.Rows,_ who:[Int],merged:Bool) -> Range<Int> {
        let count = rows.confirmed.count
        guard first < count else { return count..<count }
        var end = first+1
        while merged, end < count, joins(end,rows), end >= who.count || who[end] == who[end-1] { end += 1 }
        return first..<end
    }
    private func named(_ members:Range<Int>) -> Bool {
        guard let chat, !members.isEmpty else { return false }
        return members.allSatisfy { chat.review($0) != nil || chat.named.contains($0) }
    }
    private func lastTurn(_ rows:ReadingLine.Rows) -> Int {
        guard plain else { return rows.count-1 }
        let confirmed = rows.confirmed.count
        if !rows.drafts.isEmpty && !joins(confirmed,rows) { return confirmed }
        return chat?.turns.max() ?? 0
    }
    func open(_ line: String, _ index: Int, _ full:String?, _ sentence:String? = nil) {
        let entries = session.lookup(line,at:index,source:sampleDraft == nil ? chat?.id : nil,code:chat?.language)
        guard !entries.isEmpty else { return }
        follow = false
        selection = Selection(entries:Array(entries.reversed()),full:full,sentence:sentence)
        guard !session.readOnly else { return }
        session.archive.recordLookup(entries)
        session.save()
    }
    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing:8) {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0) {
                        let lines = chat?.captions ?? []
                        let rows = ReadingLine.rows(lines,preview,sentences:chat?.sentences ?? [])
                        let merged = live && plain
                        let turn = lastTurn(rows)
                        let who = speakers(rows)
                        let same = { (i:Int) in i < 1 || i >= who.count || who[i] == who[i-1] }
                        ForEach(rows) { row in
                            // A live sentence is one piece, however long it is.
                            if !merged || row.sentence?.first != false {
                            let text = merged ? row.sentence?.text ?? row.text : row.text
                            let scope = merged ? nil : row.sentence
                            let joined = merged && joins(row.id,rows) && same(row.id)
                            let next = row.id + (row.sentence?.count ?? 1)
                            let open = merged && next < rows.count && joins(next,rows) && same(next)
                            Group {
                            #if VOICE_ENGINE
                            let active = sampleDraft == nil && live && session.voiceQueue != nil
                            let role = chat?.review(row.id)?.speaker
                            // One name covers the whole bubble: a guess inside it takes the tick away.
                            let members:Range<Int> = replies(row.id,rows,who,merged:merged)
                            let sure:Bool = named(members)
                            let tag:Int? = role == .me ? 0 : role == .other ? 6 : active && row.id < who.count && !(row.draft && who[row.id] < 0) ? who[row.id] : chat?.attribution?[row.id] ?? (active && row.draft ? -2 : nil)
                            let bubble=Bubble(line:text,sentence:scope,language:chat?.language,partial:row.draft,current:highlight == row.id || live && row.id >= turn,voice:tag,joined:joined,open:open) { self.open(text,$0,$1,row.sentence?.text) }
                            if let tag {
                                VoiceRow(role:tag,draft:row.draft,verified:role != nil,sure:sure,several:Set(who.filter{(1...5).contains($0)}).count != 1,joined:joined,bubble:bubble,readOnly:session.readOnly){ mine in
                                    askVoice = session.nameVoice(chat?.id,members,mine:mine)
                                }
                            }else{bubble}
                            #else
                            Bubble(line:text,sentence:scope,language:chat?.language,partial:row.draft,current:highlight == row.id || live && (session.phase == .live || sampleDraft != nil) && row.id >= turn,joined:joined,open:open) { self.open(text,$0,$1,row.sentence?.text) }
                            #endif
                            }.padding(.top,joined ? 0 : 10)
                            }
                        }
                        if lines.isEmpty && preview.isEmpty {
                            if session.finalOnly && (sampleDraft != nil || !session.transcript.preview.isEmpty) {
                                Label("Жду подтверждения…",systemImage:"waveform").foregroundStyle(.secondary).padding()
                            } else if session.phase == .idle {
                                Welcome()
                                if let playDemo, session.language == "es" {
                                    Button("Демо без микрофона",systemImage:"play.circle.fill",action:playDemo)
                                        .buttonStyle(.borderless).frame(maxWidth:.infinity).padding(.top,4)
                                }
                                if selection == nil, let example = DemoScript.sample[session.language] {
                                    Text("Попробуй перевод").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.top,16)
                                    Bubble(line:example) { open(example,$0,$1) }
                                }
                            } else {
                                Label(session.phase == .paused ? "На паузе" : "Жду речь · " + session.pack.short,systemImage:"waveform").foregroundStyle(.secondary).padding()
                            }
                        }
                        Color.clear.frame(height:1).id("end")
                    }.padding(.horizontal,18).padding(.top,8)
                }
                .onScrollGeometryChange(for:CGFloat.self) { $0.contentSize.height.rounded() } action: { old,new in
                    guard follow,live,chat != nil,new > old else { return }
                    scrollTicket += 1
                }
                .onScrollPhaseChange { _,phase in
                    if phase == .interacting && live && chat != nil { follow = false }
                }
                .task(id:scrollTicket) {
                    guard scrollTicket > 0, follow,live,chat != nil else { return }
                    do { try await Task.sleep(for:.milliseconds(65)) } catch { return }
                    guard follow,!Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration:0.42)) { proxy.scrollTo("end",anchor:.bottom) }
                }
                .onChange(of:session.phase) {
                    if session.phase == .idle && session.transcript.preview.isEmpty && chat == nil { follow = true }
                }
                .onChange(of:chat?.id) { selection = nil; follow = true }
                .task(id:highlight) {
                    guard let index = highlight else { return }
                    selection = nil
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(index,anchor:.center)
                }
                .onAppear { if live && follow { proxy.scrollTo("end",anchor:.bottom) } }
                #if VOICE_ENGINE
                .alert("Запомнить твой голос?",isPresented:$askVoice){
                    Button("Запомнить"){session.voiceQueue?.remember=true}
                    Button("Только сейчас",role:.cancel){}
                }message:{Text("В следующем разговоре Habla подпишет тебя сама. На этом Mac сохранятся только числа, не запись.")}
                #endif
                if let selection {
                    ScrollView {
                        TranslationCard(selection:selection) {
                            self.selection = nil
                            if live { follow = true; scrollTicket += 1 }
                        }.id(selection.id)
                        .task(id:selection.id) {
                            guard selection.full == nil, let text = selection.sentence,
                                  subtitles.active, subtitles.mode == .sentences,
                                  session.glossary(for:chat?.language ?? session.language).phrase(text) == nil,
                                  let value = try? await subtitles.translate(text),
                                  self.selection?.id == selection.id else { return }
                            self.selection?.full = value
                        }
                    }
                        .frame(maxHeight:250).padding(.horizontal,16)
                }
                if live && !follow && chat != nil {
                    Button("К текущей реплике",systemImage:"arrow.down.circle.fill") {
                        follow = true
                        selection = nil
                        withAnimation(reduceMotion ? nil : .easeOut(duration:0.42)) { proxy.scrollTo("end",anchor:.bottom) }
                    }.buttonStyle(.borderless)
                }
            }
        }
    }
}

struct Welcome: View {
    var body: some View {
        VStack(spacing:20) {
            Spacer().frame(height:28)
            HStack(spacing:4) {
                ForEach(Array([15,28,50,22,38,65,43,25,48,32,15].enumerated()),id:\.offset) { i,h in
                    Capsule().fill(i == 5 ? accentInk : accentInk.opacity(0.68)).frame(width:6,height:CGFloat(h))
                }
            }.accessibilityHidden(true)
            Text("¿Hablamos?").font(.largeTitle.bold())
            Text("Запусти субтитры и коснись слова, чтобы увидеть перевод.").font(.title3).foregroundStyle(.secondary)
            Label("Аудио не сохраняется",systemImage:"lock.fill").font(.callout).foregroundStyle(accentInk)
        }.multilineTextAlignment(.center).padding(.horizontal,18).frame(maxWidth:.infinity)
    }
}

struct Live: View {
    @EnvironmentObject var s: Session
    @EnvironmentObject var subtitles: Subtitles
    @EnvironmentObject var teacher: TeacherSession
    @State private var voiceSheet = false
    @State private var options = false
    @State private var reply = false
    @State private var sample: Conversation?
    @State private var sampleDraft = ""
    @State private var ended = false

    func startDemo() {
        sampleDraft = "Hola,"
        ended = false
        sample = Conversation(backend:s.backend,locale:s.locale,lang:s.language)
    }
    func runDemo() async {
        guard let id = sample?.id else { return }
        for phrase in DemoScript.phrases {
            for draft in phrase {
                guard !Task.isCancelled, sample?.id == id else { return }
                sampleDraft = draft
                do { try await Task.sleep(for:.milliseconds(850)) } catch { return }
            }
            guard !Task.isCancelled, sample?.id == id else { return }
            sample?.append(sampleDraft)
            sampleDraft = ""
            do { try await Task.sleep(for:.milliseconds(450)) } catch { return }
        }
        ended = true
    }
    var subtitle: String {
        if sample != nil { return "Демо · Без микрофона" }
        switch s.phase {
        case .live: return "Микрофон включён"
        case .paused: return "На паузе"
        case .preparing: return "Подготовка…"
        case .finishing: return "Завершаю…"
        case .idle: return "Микрофон выключен"
        }
    }
    var body: some View {
        VStack(spacing:10) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text("Диалог").font(.largeTitle.bold())
                    Label(subtitle,systemImage:s.phase == .live ? "mic.fill":"mic.slash")
                        .font(.caption).foregroundStyle(s.phase == .live ? coral : .secondary)
                }
                Spacer()
                #if VOICE_ENGINE
                Button {voiceSheet=true} label:{Label("Кто говорит",systemImage:"person.wave.2")}
                    .disabled(s.readOnly || s.phase != .idle || sample != nil)
                    .sheet(isPresented:$voiceSheet){VoiceSetup().environmentObject(s)}
                #endif
                ModeMenu()
                LanguageMenu().disabled(s.readOnly || s.phase != .idle || sample != nil)
                Button { options = true } label:{
                    Label(s.backend.rawValue,systemImage:"slider.horizontal.3")
                }.buttonStyle(.bordered).disabled(s.phase != .idle || sample != nil)
            }.padding(.horizontal,18).padding(.top,12)
            TranslationBar()
            Feed(chat:sample ?? s.chat,live:true,sampleDraft:sample == nil ? nil : sampleDraft,playDemo:startDemo)
                .id(sample?.id ?? s.chat?.id)
                .task(id:sample?.id) { await runDemo() }
            if reply {
                ReplyComposer { reply = false }.padding(.horizontal,18)
            } else {
                Button("Как сказать?",systemImage:"text.bubble") { reply = true }
                    .buttonStyle(.borderless).help("Написать ответ по-русски")
            }
            HStack(spacing:12) {
                if sample != nil {
                    if ended { Button("Ещё раз",systemImage:"arrow.clockwise",action:startDemo).buttonStyle(.bordered) }
                    Button("Закрыть демо") { sample = nil; sampleDraft = "" }.buttonStyle(.borderedProminent)
                } else if s.phase == .idle || s.phase == .paused {
                    Button {
                        if s.ready { Task { await s.begin() } } else { options = true }
                    } label: {
                        Label(!s.ready ? (s.backend == .tiny ? "Добавить модель TinyASR" : "Настроить Apple") : s.phase == .paused ? "Продолжить":"Начать разговор",systemImage:s.ready ? "mic.fill":"arrow.down.circle").frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent).tint(Color(red:0.14,green:0.42,blue:0.72)).disabled(s.readOnly)
                } else if s.phase == .live {
                    Button { s.end(pause:true) } label: { Label("Пауза",systemImage:"pause.fill").frame(maxWidth:.infinity) }.buttonStyle(.bordered)
                } else { ProgressView().frame(maxWidth:.infinity) }
                if s.phase != .idle && s.phase != .finishing {
                    Button { s.end() } label: { Label("Стоп",systemImage:"stop.fill") }.buttonStyle(.borderedProminent).tint(coral)
                }
            }.controlSize(.large).font(.headline).padding(.horizontal,18).padding(.bottom,10)
        }.background(paper).sheet(isPresented:$options) { Options().environmentObject(s).environmentObject(teacher).environmentObject(subtitles) }
    }
}
