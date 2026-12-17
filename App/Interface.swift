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
struct Selection: Identifiable {
    let id = UUID()
    let entries: [Entry]
}

struct TranslationCard: View {
    @EnvironmentObject var session: Session
    let selection: Selection
    var close: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("ES   →   RU").font(.caption.bold()).foregroundStyle(accentInk)
                Spacer()
                Button(action:close) { Image(systemName:"xmark.circle.fill").font(.title2) }.buttonStyle(.plain).accessibilityLabel("Закрыть")
            }
            ForEach(selection.entries) { e in
                let selected = session.glossary.saved[e.id] ?? e
                let starred = selected.favorite
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(e.word).font(.title3.bold())
                        if e.lemma.lowercased() != e.id { Text(e.lemma).foregroundStyle(.secondary) }
                        Text(selected.definition.isEmpty ? "Нет в словаре" : selected.definition).font(.body)
                    }
                    Spacer()
                    Button {
                        session.archive.record(e,star:true)
                        session.save()
                    } label: {
                        Image(systemName:starred ? "star.fill":"star").font(.title2).foregroundStyle(.orange).frame(width:44,height:44)
                    }.buttonStyle(.plain).accessibilityLabel(starred ? "Убрать из избранного":"В избранное")
                }
                LearningControls(entry:selected)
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
            Text("После подтверждения").tag(true)
        }.pickerStyle(.segmented).labelsHidden()
        Text(s.finalOnly ? "Только финальные фразы движка. При длинной речи возможна пауза." : "Текст виден сразу. Последние слова могут уточняться.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
}

struct Feed: View {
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
    var preview: String { session.finalOnly ? "" : sampleDraft ?? (live ? session.transcript.preview : "") }
    func open(_ line: String, _ index: Int) {
        guard let entries = session.dictionary?.lookup(line,at:index,source:sampleDraft == nil ? chat?.id : nil), !entries.isEmpty else { return }
        follow = false
        selection = Selection(entries:Array(entries.reversed()))
        session.archive.recordLookup(entries)
        session.save()
    }
    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing:8) {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:7) {
                        let lines = chat?.captions ?? []
                        let rows = ReadingLine.rows(lines,preview)
                        ForEach(rows) { row in
                            #if VOICE_ENGINE
                            let active = sampleDraft == nil && live && session.voiceQueue != nil
                            let role = chat?.review(row.id)?.speaker
                            let tag:Int? = role == .me ? 0 : role == .other ? 6 : chat?.attribution?[row.id] ?? (active && row.draft ? -2 : nil)
                            let bubble=Bubble(line:row.text,partial:row.draft,current:highlight == row.id || live && row.id == rows.last?.id,voice:tag) { open(row.text,$0) }
                            if let tag {
                                VoiceRow(role:tag,draft:row.draft,verified:role != nil,bubble:bubble){ choice in
                                    guard let index=session.archive.chats.firstIndex(where:{$0.id==chat?.id}),chat?.review(row.id)==nil else{return}
                                    if session.archive.chats[index].attribution==nil {session.archive.chats[index].attribution=[:]}
                                    session.archive.chats[index].attribution?[row.id]=choice;session.save()
                                }
                            }else{bubble}
                            #else
                            Bubble(line:row.text,partial:row.draft,current:highlight == row.id || live && (session.phase == .live || sampleDraft != nil) && row.id == rows.last?.id) { open(row.text,$0) }
                            #endif
                        }
                        if lines.isEmpty && preview.isEmpty {
                            if session.finalOnly && (sampleDraft != nil || !session.transcript.preview.isEmpty) {
                                Label("Жду подтверждения…",systemImage:"waveform").foregroundStyle(.secondary).padding()
                            } else if session.phase == .idle {
                                Welcome()
                                if let playDemo {
                                    Button("Демо без микрофона",systemImage:"play.circle.fill",action:playDemo)
                                        .buttonStyle(.borderless).frame(maxWidth:.infinity).padding(.top,4)
                                }
                                if selection == nil {
                                    Text("Попробуй перевод").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.top,16)
                                    let example = "Me di cuenta de que tenías razón."
                                    Bubble(line:example) { open(example,$0) }
                                }
                            } else {
                                Label(session.phase == .paused ? "На паузе" : "Жду испанскую речь…",systemImage:"waveform").foregroundStyle(.secondary).padding()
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
                if let selection {
                    ScrollView { TranslationCard(selection:selection) { self.selection = nil } }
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
    @State private var voiceSheet = false
    @State private var options = false
    @State private var reply = false
    @State private var sample: Conversation?
    @State private var sampleDraft = ""
    @State private var ended = false

    func startDemo() {
        sampleDraft = "Hola,"
        ended = false
        sample = Conversation(backend:s.backend,locale:s.locale)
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
                Button {voiceSheet=true} label:{Label("Мой голос",systemImage:"person.wave.2")}
                    .disabled(s.phase != .idle || sample != nil)
                    .sheet(isPresented:$voiceSheet){VoiceSetup().environmentObject(s)}
                #endif
                ModeMenu()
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
                        Label(!s.ready ? "Настроить Apple" : s.phase == .paused ? "Продолжить":"Начать разговор",systemImage:s.ready ? "mic.fill":"arrow.down.circle").frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent).tint(Color(red:0.14,green:0.42,blue:0.72))
                } else if s.phase == .live {
                    Button { s.end(pause:true) } label: { Label("Пауза",systemImage:"pause.fill").frame(maxWidth:.infinity) }.buttonStyle(.bordered)
                } else { ProgressView().frame(maxWidth:.infinity) }
                if s.phase != .idle && s.phase != .finishing {
                    Button { s.end() } label: { Label("Стоп",systemImage:"stop.fill") }.buttonStyle(.borderedProminent).tint(coral)
                }
            }.controlSize(.large).font(.headline).padding(.horizontal,18).padding(.bottom,10)
        }.background(paper).sheet(isPresented:$options) { Options() }
    }
}

struct Options: View {
    @EnvironmentObject var s: Session
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack {
            HStack {
                Text("Распознавание").font(.title2.bold())
                Spacer()
                Button("Готово") { dismiss() }.disabled(s.loading)
            }.padding()
            Form {
                #if os(macOS)
                if let url=Bundle.main.url(forResource:"roadmap",withExtension:"html"){
                    Section("О Habla"){Button("План развития · версии Mac и iPhone"){NSWorkspace.shared.open(url)}}
                }
                #endif
                Section("Показывать текст") { TimingPicker() }
                Section("Испанская речь") {
                    Picker("Модель",selection:$s.backend) {
                        ForEach(Backend.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).disabled(s.loading)
                    if s.backend == .tiny {
                        Label("TinyASR · готова офлайн",systemImage:"checkmark.circle.fill").foregroundStyle(accentInk)
                        Text("Испанский · 37 МиБ вместе с обнаружением речи. Входит в приложение.")
                    } else if !s.checked { ProgressView() }
                    else if s.locales.isEmpty { Text("Apple Speech не поддерживает испанский на этом устройстве.") }
                    else {
                        Picker("Испанский",selection:$s.locale) {
                            ForEach(s.locales,id:\.self) { Text(Locale(identifier:"ru").localizedString(forIdentifier:$0) ?? $0).tag($0) }
                        }.disabled(s.loading)
                        if s.loading { ProgressView("Загрузка…") }
                        else if s.ready { Label("Пакет установлен",systemImage:"checkmark.circle.fill").foregroundStyle(accentInk) }
                        else {
                            Text("Для загрузки потребуется интернет. Размер пакета определяет система.")
                            Button("Загрузить пакет Apple") { Task { await s.install() } }
                        }
                    }
                }
                Section("На этом устройстве") {
                    Text("Звук обрабатывается в памяти. Текст остаётся в истории до удаления. Другие участники должны знать о расшифровке.")
                    Text("Словарь ES → RU · \(s.dictionary?.items.count ?? 0) записей")
                    Link("Викисловарь · авторы статей",destination:URL(string:"https://ru.wiktionary.org/")!)
                    Link("Адаптировано через Kaikki · CC BY-SA 4.0",destination:URL(string:"https://creativecommons.org/licenses/by-sa/4.0/")!)
                    Link("TinyASR · GPLv3+ · Silero VAD (MIT)",destination:URL(string:"https://github.com/dkaraush/tinyasr")!)
                }
            }.formStyle(.grouped)
        }.interactiveDismissDisabled(s.loading)
        #if os(macOS)
        .frame(width:460,height:510)
        #endif
    }
}
