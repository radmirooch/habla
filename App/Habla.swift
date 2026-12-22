import UniformTypeIdentifiers
import SwiftUI
import Translation
import AVFoundation
#if os(macOS)
import AppKit
#endif

private struct HistorySearch:Equatable {
    let term:String
    let scope:HistoryScope
    let counts:[UUID:Int]
}

// The person's own assistant with any plan: the text goes through the
// clipboard, so there is no key and no server. Same request as in Web/app.js.
struct LessonShare:View {
    @Environment(\.dismiss) private var dismiss
    @State var text:String
    @State private var copied = false
    private let apps = [("ChatGPT","https://chatgpt.com/"),("Claude","https://claude.ai/new"),("Gemini","https://gemini.google.com/app")]

    static func request(_ chat:Conversation,language:String) -> String {
        let movie = chat.media == true
        var said = chat.captions.enumerated().map { i,line -> String in
            guard !movie, let review = chat.review(i) else { return line }
            let name = review.speaker == .me ? "Я: " : review.speaker == .other ? "Собеседник: " : ""
            return name + (review.speaker == .me ? review.spoken ?? line : line)
        }
        while said.count > 1, said.reduce(0,{ $0+$1.count+1 }) > 12000 { said.removeFirst(max(1,said.count/20)) }
        let task = movie ? "Это субтитры видео. Выбери 7 полезных выражений, объясни их по-русски и придумай по примеру."
            : "Это расшифровка живого разговора. Подписи «Я» и «Собеседник» есть не везде. Не приписывай мне чужие реплики: если автор неясен, спроси. Исправь ошибки в моих репликах и объясни по-русски. Потом выбери 5 полезных выражений собеседника."
        return "Я учу \(language.lowercased()) язык, родной русский. \(task) В конце дай 5 коротких упражнений и проверяй мои ответы по одному. Текст распознан автоматически, возможны неточности.\n\n" + said.joined(separator:"\n")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Разобрать с ИИ").font(.title2.bold())
            Text("Подойдёт приложение, которым ты уже пользуешься. Ключи и настройка не нужны.").foregroundStyle(.secondary)
            TextEditor(text:$text).font(.body).frame(minHeight:220)
            Text(copied ? "Скопировано. Вставь текст в открывшемся окне." : "Текст можно сократить. Пока ты не отправишь его сам, он остаётся здесь.").font(.callout).foregroundStyle(.secondary)
            HStack {
                ForEach(apps,id:\.0) { app in
                    Button(app.0) {
                        #if os(macOS)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text,forType:.string)
                        #else
                        UIPasteboard.general.string = text
                        #endif
                        copied = true
                        if let url = URL(string:app.1) { openURL(url) }
                    }.buttonStyle(.borderedProminent)
                }
                Spacer()
                Button("Закрыть") { dismiss() }
            }
        }.padding(20).frame(minWidth:320,idealWidth:520)
    }
    @Environment(\.openURL) private var openURL
}

struct HistoryDetail:View {
    @EnvironmentObject var s:Session
    let match:HistoryMatches
    @State private var position = 0
    @State private var reviewing = false
    @State private var sharing = false
    @StateObject private var historyTranslation = Subtitles()
    var body:some View {
        if let chat = s.archive.chats.first(where: { $0.id == match.id }) {
            VStack {
                HStack {
                    if !match.positions.isEmpty {
                        Text("Совпадение · \(position+1) из \(match.positions.count)").monospacedDigit()
                        Button { position -= 1 } label: { Image(systemName:"chevron.up") }
                            .disabled(position == 0).accessibilityLabel("Предыдущее совпадение")
                        Button { position += 1 } label: { Image(systemName:"chevron.down") }
                            .disabled(position+1 >= match.positions.count).accessibilityLabel("Следующее совпадение")
                    }
                    Spacer()
                    ModeMenu()
                }.padding(.horizontal)
                if chat.media != true && (chat.id != s.current || s.phase == .idle) {
                    Button { reviewing = true } label: {
                        Label("Разобрать",systemImage:"person.text.rectangle").frame(maxWidth:.infinity)
                    }.buttonStyle(.bordered).padding(.horizontal).disabled(s.readOnly)
                    .sheet(isPresented:$reviewing) { SpeechReviewList(chatID:chat.id).environmentObject(s) }
                }
                if chat.id != s.current || s.phase == .idle {
                    Button { sharing = true } label: { Label("Разобрать с ИИ",systemImage:"sparkles").frame(maxWidth:.infinity) }
                        .buttonStyle(.bordered).padding(.horizontal)
                        .sheet(isPresented:$sharing) {
                            LessonShare(text:LessonShare.request(chat,language:LanguagePack.displayName(chat.language)))
                        }
                }
                TranslationBar()
                Feed(chat:chat,highlight:match.positions.isEmpty ? nil : match.positions[position])
            }.environmentObject(historyTranslation)
            .task(id:chat.language) {
                historyTranslation.use(chat.language)
                await historyTranslation.check()
            }
            .translationTask(historyTranslation.request) { service in
                do { try await service.prepareTranslation() }
                catch { if !Task.isCancelled { s.message = error.localizedDescription } }
                await historyTranslation.check()
                historyTranslation.preparing = false
            }
            .background(paper).navigationTitle(chat.media == true ? "Кино" : "Диалог")
        }
    }
}

struct History: View {
    @EnvironmentObject var s: Session
    @State private var deleting: UUID?
    @State private var scope = HistoryScope.all
    @State private var query = ""
    @State private var results = [UUID:[Int]]()
    @State private var completed:HistorySearch?
    var body: some View {
        let chats = s.archive.chats.filter { scope.includes($0) }
        let key = HistorySearch(term:WordIndex.normalized(query),scope:scope,counts:Dictionary(chats.map { ($0.id,$0.captions.count) },uniquingKeysWith:max))
        let pending = !key.term.isEmpty && completed != key
        let visible = chats.filter { key.term.isEmpty || (completed?.term == key.term && results[$0.id] != nil) }
        NavigationStack {
            VStack(spacing:10) {
                Picker("Источник",selection:$scope) {
                    ForEach(HistoryScope.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).padding(.horizontal).padding(.top,10)
                HStack(spacing:8) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Найти фразу",text:$query).textFieldStyle(.plain)
                    if pending { ProgressView().controlSize(.small) }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Очистить поиск")
                    }
                }.padding(9).background(.quaternary,in:RoundedRectangle(cornerRadius:10)).padding(.horizontal)
                List(visible) { c in
                    let hits = key.term.isEmpty ? [] : (results[c.id] ?? []).filter { c.captions.indices.contains($0) }
                    HStack {
                        NavigationLink(value:HistoryMatches(id:c.id,positions:hits)) {
                            VStack(alignment:.leading,spacing:5) {
                                Text(c.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(Locale(identifier:"ru_RU")))).font(.headline)
                                Text(c.captions[hits.first ?? 0]).lineLimit(2)
                                HStack {
                                    Label(c.media == true ? "Кино" : "Диалог",systemImage:c.media == true ? "film" : "mic")
                                    Text(c.studyPhrase == true ? "Учебная фраза" : c.backend.rawValue)
                                    if !hits.isEmpty { Text("Найдено · \(hits.count)").foregroundStyle(accentInk) }
                                }.font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,5).contentShape(Rectangle())
                        }
                        Spacer(minLength:4)
                        if c.id != s.current || s.phase == .idle {
                            Button(role:.destructive) { deleting = c.id } label: { Image(systemName:"trash") }.buttonStyle(.borderless).accessibilityLabel("Удалить разговор").disabled(s.readOnly)
                        }
                    }
                }.overlay {
                    if visible.isEmpty && !pending {
                        ContentUnavailableView(key.term.isEmpty ? "Пока нет записей" : "Фраза не найдена",systemImage:key.term.isEmpty ? "clock" : "magnifyingglass")
                    }
                }
            }.background(paper).navigationTitle("История")
            .navigationDestination(for:HistoryMatches.self) { match in HistoryDetail(match:match) }
            .confirmationDialog("Удалить разговор?",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } }),titleVisibility:.visible,presenting:deleting) { id in
                Button("Удалить вместе с примерами",role:.destructive) { remove(id,true) }
                Button("Удалить, сохранив примеры",role:.destructive) { remove(id,false) }
                Button("Отмена",role:.cancel) {}
            } message: { _ in Text("Слова и избранное останутся в словаре.") }
        }
        .task(id:key) {
            if key.term.isEmpty { results = [:]; completed = key; return }
            do {
                try await Task.sleep(for:.milliseconds(180))
                let matches = try await HistoryMatches.find(key.term,in:chats)
                try Task.checkCancellation()
                results = matches
                completed = key
            } catch { return }
        }
    }
    func remove(_ id: UUID, _ examples: Bool) {
        s.archive.remove(id,examples:examples)
        if s.current == id { s.current = nil }
        s.save()
    }
}

struct WordRow: View {
    @EnvironmentObject var s: Session
    let entry: Entry
    @Binding var expanded: String?
    var open: Bool { expanded == entry.id }
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:10) {
                Button {
                    withAnimation(.easeOut(duration:0.16)) { expanded = open ? nil : entry.id }
                } label: {
                    HStack(spacing:12) {
                        VStack(alignment:.leading,spacing:4) {
                            Text(entry.word).font(.headline).foregroundStyle(readingInk)
                            Text(entry.definition.isEmpty ? "Нет в словаре" : entry.definition)
                                .font(.body).foregroundStyle(.secondary).lineLimit(open ? nil : 1)
                        }
                        Spacer()
                        if entry.progress.scheduled {
                            Image(systemName:"rectangle.stack").foregroundStyle(accentInk).accessibilityLabel("На повторении")
                        }
                        Image(systemName:open ? "chevron.up":"chevron.down").font(.caption).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button { s.archive.edit(entry) { $0.favorite.toggle() }; s.save() } label: {
                    Image(systemName:entry.favorite ? "star.fill":"star").font(.title3)
                        .foregroundStyle(entry.favorite ? Color.orange : Color.secondary.opacity(0.7)).frame(width:34,height:38)
                }.buttonStyle(.borderless).accessibilityLabel(entry.favorite ? "Убрать из избранного":"В избранное").disabled(s.readOnly)
            }
            if open {
                LearningControls(entry:entry)
                if entry.progress.scheduled, let date = entry.progress.due { Text("Повторить · " + date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary) }
                if entry.lemma.lowercased() != entry.word.lowercased() { Text("Начальная форма · " + entry.lemma).foregroundStyle(accentInk) }
                if !entry.example.isEmpty {
                    Text(entry.example).italic().foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                HStack {
                    if entry.hits > 0 { Text("Запросов · \(entry.hits)").foregroundStyle(.secondary) }
                    Spacer()
                    Button(role:.destructive) { s.archive.words.removeAll { $0.same(entry) }; s.save() } label: {
                        Label("Удалить",systemImage:"trash")
                    }.buttonStyle(.borderless).disabled(s.readOnly)
                }.font(.callout)
            }
        }.padding(.vertical,6)
    }
}

struct Words: View {
    @EnvironmentObject var s: Session
    @State private var query = ""
    @State private var scope = WordScope.mine
    @State private var subset = WordSubset.all
    @State private var order = WordOrder.recent
    @State private var exporting = false
    @State private var creating = false
    @State private var expanded: String?
    var body: some View {
        let entries = s.glossary.index.results(query:query,scope:scope,subset:subset,order:order)
        let filtered = subset != .all || scope != .mine || !query.isEmpty
        NavigationStack {
            VStack(spacing:10) {
                HStack(spacing:10) {
                    Picker("Список",selection:$scope) {
                        ForEach(WordScope.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented)
                    Menu {
                        Picker("Показать",selection:$subset) {
                            ForEach(WordSubset.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.inline)
                        Divider()
                        Picker("Порядок",selection:$order) {
                            ForEach(WordOrder.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.inline)
                    } label: {
                        Image(systemName:subset == .all && order == .recent ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    #if os(macOS)
                    .menuStyle(.borderlessButton).fixedSize()
                    #endif
                    .accessibilityLabel("Фильтр и порядок")
                    Button { creating = true } label: { Image(systemName:"plus").font(.title3) }.accessibilityLabel("Новое слово").disabled(s.readOnly)
                }.padding(.horizontal).padding(.top,10)
                .sheet(isPresented:$creating) { EditWord(existing:nil) }
                #if os(macOS)
                HStack(spacing:8) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Слово, начальная форма или перевод",text:$query)
                        .textFieldStyle(.plain).accessibilityLabel("Поиск в словаре")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Очистить поиск")
                    }
                }.padding(9).background(.quaternary,in:RoundedRectangle(cornerRadius:10)).padding(.horizontal)
                #endif
                HStack {
                    Text(subset == .all ? order.rawValue : subset.rawValue).lineLimit(1)
                    Text("· \(entries.count)").monospacedDigit()
                    Spacer()
                    if !entries.isEmpty {
                        Button("Экспорт",systemImage:"square.and.arrow.up") { exporting = true }
                            .buttonStyle(.borderless)
                    }
                    if filtered || order != .recent {
                        Button("Сбросить") { query = ""; scope = .mine; subset = .all; order = .recent }.buttonStyle(.borderless)
                    }
                }.font(.callout).foregroundStyle(.secondary).padding(.horizontal)
                .sheet(isPresented:$exporting) { ExportWords(entries:entries) }
                List(entries) { entry in
                    WordRow(entry:entry,expanded:$expanded)
                }.overlay {
                    if entries.isEmpty {
                        if filtered {
                            ContentUnavailableView("Нет совпадений",systemImage:"magnifyingglass",description:Text("Измени запрос или сбрось фильтры."))
                        } else {
                            ContentUnavailableView("Словарь пока пуст",systemImage:"book",description:Text("Нажми на слово в субтитрах или добавь своё через плюс."))
                        }
                    }
                }
            }.background(paper).navigationTitle("Словарь")
                #if os(iOS)
                .searchable(text:$query,prompt:"Слово, начальная форма или перевод")
                #endif
                .onChange(of:scope) { expanded = nil }
                .onChange(of:subset) { expanded = nil }
                .onChange(of:query) { expanded = nil }
        }
    }
}

struct Home: View {
    @EnvironmentObject var s: Session
    @Environment(\.scenePhase) var scene
    @State private var tab = 0
    @StateObject private var subtitles = Subtitles()
    @StateObject private var teacher = TeacherSession()
    #if os(macOS)
    @StateObject private var cinema = Cinema()
    #endif
    var body: some View {
        VStack(spacing:0) {
            if s.readOnly {
                Label("Только чтение. Запись разговоров и изменение данных недоступны.",systemImage:"lock.fill")
                    .font(.callout).padding(8)
            }
            #if os(macOS)
            if tab == 0 {
                HStack {
                    Picker("Режим",selection:$cinema.movie) {
                        Text("Диалог").tag(false)
                        Text("Кино").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:270)
                        .disabled(s.phase != .idle)
                    Spacer()
                    Button {
                        if cinema.visible { cinema.hide() } else { cinema.show() }
                    } label: {
                        Image(systemName:cinema.visible ? "captions.bubble.fill":"captions.bubble")
                            .font(.title3).frame(width:32,height:26)
                    }.help(cinema.visible ? "Скрыть субтитры" : "Субтитры поверх окон")
                    .accessibilityLabel(cinema.visible ? "Скрыть субтитры" : "Субтитры поверх окон")
                }.padding(.horizontal,18).padding(.top,10)
            }
            #endif
            if tab != 0 && s.phase != .idle {
                Button { tab = 0 } label: {
                    Label(s.fromPlayer ? "Вернуться к видео" : s.phase == .live ? "Микрофон включён · К разговору":"Вернуться к разговору",systemImage:"waveform").frame(maxWidth:.infinity)
                }.buttonStyle(.bordered).tint(coral).padding(8)
            }
            Group {
                switch tab {
                #if os(macOS)
                case 5: Books().id(s.language)
                #endif
                case 1: History()
                case 2: Words()
                case 3: Study()
                case 4 where teacher.visible: TeacherView()
                default:
                    #if os(macOS)
                    if cinema.movie { MovieView() } else { Live() }
                    #else
                    Live()
                    #endif
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider()
            HStack {
                #if os(macOS)
                item(0,cinema.movie ? "Кино" : "Диалог",cinema.movie ? "film":"waveform")
                #else
                item(0,"Диалог","waveform")
                #endif
                #if os(macOS)
                item(5,"Книги","books.vertical")
                #endif
                item(1,"История","clock")
                item(2,"Словарь","book")
                item(3,"Практика","rectangle.stack")
                if teacher.visible { item(4,"С ИИ","sparkles") }
            }.padding(.vertical,8).background(.bar)
        }.tint(accentInk)
        .environmentObject(subtitles)
        .environmentObject(teacher)
        .task { await s.refresh() }
        .onChange(of:s.language,initial:true) {
            subtitles.use(s.language)
            teacher.adapt(s.pack,directory:s.directory)
            teacher.restore()
        }
        .onChange(of:teacher.visible) { if !teacher.visible && tab == 4 { tab = 0 } }
        .task { await subtitles.check() }
        .translationTask(subtitles.request) { service in
            do {
                try await service.prepareTranslation()
            } catch {
                if !Task.isCancelled && subtitles.status != .installed { s.message = "Перевод не настроен. " + error.localizedDescription }
            }
            await subtitles.check()
            subtitles.preparing = false
        }
        .onChange(of:scene) {
            if scene != .active { s.save() }
            if scene == .active { Task { await s.refresh() }; Task { await subtitles.check() } }
            #if os(iOS)
            if scene == .background { s.end(); s.save() }
            #endif
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { _ in s.end(pause:true) }
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.routeChangeNotification)) { n in
            if let reason = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt, reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { s.end(pause:true) }
        }
        #else
        .sheet(item:$cinema.recent) { context in
            PhraseReview(context:context).environmentObject(s).environmentObject(subtitles)
        }
        .environmentObject(cinema)
        .onAppear { cinema.connect(s) }
        .onChange(of:cinema.movie) { cinema.stopDemo() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didChangeScreenParametersNotification)) { _ in cinema.rebuild() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in s.close() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didTerminateApplicationNotification)) { note in
            if s.fromPlayer, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.processIdentifier == s.playerPID { s.end() }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.willCloseNotification)) { n in
            if let window = n.object as? NSWindow, window.identifier?.rawValue.contains("dialog") == true { cinema.close(); s.close() }
        }

        #endif
        .alert("Habla",isPresented:Binding(get:{s.message != nil},set:{ if !$0 {s.message = nil} })) { Button("Понятно") { s.message = nil } } message: { Text(s.message ?? "") }
    }
    func item(_ index: Int, _ title: String, _ symbol: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing:4) {
                Image(systemName:symbol).font(.title3)
                Text(title).font(.caption.weight(.medium))
            }.foregroundStyle(tab == index ? accentInk : Color.secondary)
            .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct VocabularyFile:FileDocument {
    static let markdownType = UTType(filenameExtension:"md") ?? .plainText
    static var readableContentTypes:[UTType] { [markdownType,.json] }
    let bytes:Data
    init(bytes:Data) { self.bytes = bytes }
    init(configuration:ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = data
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:bytes)
    }
}

struct ExportWords:View {
    let entries:[Entry]
    @Environment(\.dismiss) var dismiss
    @State private var selected:Set<String> = []
    @State private var examples = false
    @State private var format = VocabularyFormat.markdown
    @State private var document:VocabularyFile?
    @State private var saving = false
    @State private var error:String?
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Экспорт словаря").font(.title2.bold())
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Picker("Формат",selection:$format) {
                ForEach(VocabularyFormat.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented)
            Text(format == .json ? "Данные слов, избранное, запросы и расписание повторения." : "Слова, переводы и уровень знания для занятий.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if format == .markdown { Toggle("Включить примеры из разговоров",isOn:$examples) }
            HStack {
                Text("Выбрано · \(selected.count) из \(entries.count)").monospacedDigit()
                Spacer()
                Button(selected.count == entries.count ? "Снять выбор" : "Выбрать все") {
                    selected = selected.count == entries.count ? [] : Set(entries.map(\.id))
                }.buttonStyle(.borderless)
            }.font(.callout)
            ScrollView {
                LazyVStack(spacing:6) {
                    ForEach(entries) { entry in
                        Button {
                            if !selected.insert(entry.id).inserted { selected.remove(entry.id) }
                        } label: {
                            HStack(spacing:12) {
                                Image(systemName:selected.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(entry.id) ? accentInk : Color.secondary).font(.title3)
                                VStack(alignment:.leading,spacing:3) {
                                    Text(entry.word).font(.headline)
                                    Text(entry.definition).foregroundStyle(.secondary)
                                    if examples && !entry.example.isEmpty { Text(entry.example).italic().font(.callout).foregroundStyle(.secondary) }
                                }.multilineTextAlignment(.leading)
                                Spacer()
                            }.padding(10).background(.regularMaterial,in:RoundedRectangle(cornerRadius:12)).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityValue(selected.contains(entry.id) ? "Выбрано" : "Не выбрано")
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.secondary) }
            Button {
                do {
                    let export = VocabularyExport(entries,selected:selected,includeExamples:examples)
                    document = VocabularyFile(bytes:try export.data(format))
                    saving = true
                } catch { self.error = error.localizedDescription }
            } label: {
                Label("Сохранить файл",systemImage:"square.and.arrow.down").frame(maxWidth:.infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(selected.isEmpty)
        }.padding(18).background(paper)
        #if os(macOS)
        .frame(width:440,height:500)
        #endif
        .fileExporter(isPresented:$saving,document:document,contentType:format == .json ? .json : VocabularyFile.markdownType,defaultFilename:"Habla." + format.suffix) { result in
            document = nil
            switch result {
            case .success: dismiss()
            case .failure(let problem): error = problem.localizedDescription
            }
        }
    }
}
