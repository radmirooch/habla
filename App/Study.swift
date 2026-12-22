import SwiftUI
import UniformTypeIdentifiers

struct LearningControls: View {
    @EnvironmentObject var s: Session
    let entry: Entry
    @State private var editing = false
    var body: some View {
        HStack(spacing:12) {
            Menu {
                ForEach(Knowledge.allCases,id:\.self) { level in
                    Button {
                        s.archive.practice(entry) { $0.knowledge = level }
                        s.save()
                    } label: {
                        if level == entry.progress.knowledge { Label(level.rawValue,systemImage:"checkmark") }
                        else { Text(level.rawValue) }
                    }
                }
            } label: {
                Label(entry.progress.knowledge.rawValue,systemImage:entry.progress.knowledge.needsHint ? "circle.dotted":"checkmark.circle.fill")
            }.fixedSize()
            Button {
                if entry.definition.isEmpty { editing = true; return }
                s.archive.practice(entry) { p in
                    p.scheduled.toggle()
                    if p.scheduled { p.due = nil }
                }
                s.save()
            } label: {
                Label(entry.progress.scheduled ? "На повторении" : "В карточки",systemImage:entry.progress.scheduled ? "checkmark":"plus")
            }.buttonStyle(.bordered)
            Spacer(minLength:0)
            Button { editing = true } label: {
                Image(systemName:"pencil").frame(width:26,height:26)
            }.buttonStyle(.borderless).accessibilityLabel("Изменить перевод")
        }.font(.callout).disabled(s.readOnly)
        .sheet(isPresented:$editing) { EditWord(existing:entry) }
    }
}

struct EditWord: View {
    @EnvironmentObject var s: Session
    @Environment(\.dismiss) var dismiss
    let existing: Entry?
    @State private var spanish = ""
    @State private var russian = ""
    @State private var add = true
    private var key: String { spanish.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var meaning: String { russian.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var glossary:Glossary { s.glossary(for:existing?.language ?? s.language) }
    private var previous: Entry? { glossary.saved[key.lowercased()] }
    private var suggestion: [String]? { glossary.dictionary?.items[key.lowercased()] }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text(existing == nil ? "Новое слово" : "Мой перевод").font(.title2.bold())
            TextField("Слово или выражение",text:$spanish).disabled(existing != nil)
            TextField("Перевод на русский",text:$russian,axis:.vertical).lineLimit(2...5)
            if let hint = previous?.definition ?? suggestion?.last, !hint.isEmpty && hint != meaning {
                Button { russian = hint } label: { Label(hint,systemImage:"arrow.up.left").lineLimit(3) }.buttonStyle(.borderless)
            }
            if previous != nil && existing == nil { Text("Уже в словаре. Изменения обновят эту запись.").foregroundStyle(.secondary) }
            Toggle("Повторять в карточках",isOn:$add)
            HStack {
                Button("Отмена") { dismiss() }
                Spacer()
                Button("Сохранить") {
                    let word = existing ?? previous ?? Entry(word:key,lemma:suggestion?.first ?? key,meaning:suggestion?.last ?? "",example:"",source:nil,lang:s.language)
                    s.archive.edit(word) { item in
                        item.customMeaning = meaning == item.meaning ? nil : meaning
                        var p = item.progress
                        if add && !p.scheduled { p.due = nil }
                        p.scheduled = add
                        item.study = p
                    }
                    s.save()
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(s.readOnly || key.isEmpty || meaning.isEmpty)
            }
        }.textFieldStyle(.roundedBorder).padding(24)
        .onAppear { if let existing { spanish = existing.word; russian = existing.definition; add = existing.progress.scheduled || existing.definition.isEmpty } }
        #if os(macOS)
        .frame(width:390)
        #endif
    }
}

struct Study: View {
    @EnvironmentObject var s: Session
    @AppStorage("reversePractice") private var reverse = false
    @AppStorage("writtenRecall") private var written = false
    @State private var answer = ""
    @State private var round = ReviewRound(scheduled:true)
    @State private var queue: [String] = []
    @State private var initial = 0
    @State private var revealed = false
    @State private var finished = false
    @State private var newWord = false
    @State private var grammar = false
    @State private var transfer = false
    @State private var seconds = Date()
    private var deck: [Entry] { s.words.filter(\.readyForReview) }
    private var due: [Entry] { s.archive.due(at:seconds,language:s.language) }
    private var next: Date? { deck.compactMap { $0.progress.due }.min() }
    private var current: Entry? { queue.first.flatMap { s.glossary.byID[$0] } }
    private var suggestions: [Entry] {
        s.words.filter { !$0.progress.scheduled && !$0.definition.isEmpty && $0.progress.knowledge.needsHint }
    }

    func start(_ items:[Entry], scheduled:Bool = true) {
        guard !items.isEmpty else { return }
        round = ReviewRound(scheduled:scheduled)
        answer = ""
        queue = items.map(\.id)
        initial = queue.count
        revealed = false
        finished = false
    }
    func grade(_ answer: Grade,_ entry: Entry) {
        guard queue.first == entry.id, revealed else { return }
        let now = Date()
        round.record(answer,entry:entry,archive:&s.archive,now:now)
        if round.scheduled { s.save() }
        self.answer = ""
        queue.removeFirst()
        seconds = now
        revealed = false
        finished = queue.isEmpty
    }
    var body: some View {
        VStack(spacing:14) {
            HStack {
                Text("Карточки").font(.largeTitle.bold())
                Spacer()
                if current != nil {
                    Button("Завершить") { queue = []; finished = false }
                } else {
                    Button { transfer = true } label: { Image(systemName:"arrow.left.arrow.right").frame(width:32,height:30) }
                        .accessibilityLabel("Перенос занятий").disabled(s.phase != .idle)
                    Button { newWord = true } label: { Image(systemName:"plus").font(.title3) }.accessibilityLabel("Добавить слово").disabled(s.readOnly)
                }
            }
            if let current {
                practiceView(current)
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        Button { grammar = true } label: {
                            HStack {
                                Label("Моя грамматика",systemImage:"text.book.closed")
                                Spacer()
                                Text(String(s.archive.personalTasks.count)).monospacedDigit()
                                Image(systemName:"chevron.right").font(.caption)
                            }.padding(.vertical,6)
                        }.buttonStyle(.bordered)
                        if finished {
                            Label("Готово · \(initial) из \(initial)",systemImage:"checkmark.circle.fill")
                                .font(.headline).foregroundStyle(accentInk)
                            Text("Уверенно · \(initial-round.difficult.count)    Сложно · \(round.difficult.count)")
                                .font(.callout).foregroundStyle(.secondary)
                            if !round.difficult.isEmpty {
                                Button("Закрепить сложные без изменения сроков") {
                                    start(round.difficult.compactMap { s.glossary.byID[$0] },scheduled:false)
                                }.buttonStyle(.borderless)
                            }
                        }
                        VStack(alignment:.leading,spacing:14) {
                            HStack {
                                Label("К повторению",systemImage:"rectangle.stack").font(.headline)
                                Spacer()
                                Text("На повторении · \(deck.count)").foregroundStyle(.secondary)
                            }
                            Text("\(due.count)").font(.system(size:48,weight:.semibold,design:.rounded))
                            if due.isEmpty, let next {
                                Text("Следующее повторение · " + next.formatted(date:.abbreviated,time:.shortened)).foregroundStyle(.secondary)
                            } else if deck.isEmpty {
                                Text("Добавь слова из разговора, словаря или введи свои.").foregroundStyle(.secondary)
                            }
                            Picker("Направление",selection:$reverse) {
                                Text(s.pack.short + " → RU").tag(false)
                                Text("RU → " + s.pack.short).tag(true)
                            }.labelsHidden().pickerStyle(.segmented)
                            Picker("Режим",selection:$written) {
                                Text("Карточки").tag(false)
                                Text("Ввод ответа").tag(true)
                            }.labelsHidden().pickerStyle(.segmented)
                            if !due.isEmpty {
                                Button { start(Array(due.prefix(20))) } label: {
                                    Text("Повторить по плану · \(min(20,due.count))").frame(maxWidth:.infinity)
                                }.buttonStyle(.borderedProminent).controlSize(.large).disabled(s.readOnly)
                            }
                            if !deck.isEmpty {
                                Button { start(Array(deck.shuffled().prefix(20)),scheduled:false) } label: {
                                    Label("Тренировка без изменения сроков",systemImage:"shuffle").frame(maxWidth:.infinity)
                                }.buttonStyle(.bordered).controlSize(.large)
                            }
                        }.padding(20).background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
                        if !suggestions.isEmpty {
                            Text("Из словаря").font(.headline)
                            ForEach(suggestions.prefix(12)) { word in
                                candidate(word)
                            }
                        }
                        if deck.isEmpty && s.language == "es" {
                            Text("Для начала").font(.headline)
                            ForEach(["buenos días","¿Cómo estás?","por favor","tenías razón","hasta mañana"],id:\.self) { word in
                                let key = word.lowercased().trimmingCharacters(in:.punctuationCharacters)
                                if s.glossary.saved[key] == nil, let pair = s.dictionary?.items[key] {
                                    candidate(Entry(word:key,lemma:pair[0],meaning:pair[1],example:"",source:nil,lang:s.language))
                                }
                            }
                        }
                    }
                }
            }
        }.padding(18).background(paper)
        .sheet(isPresented:$transfer) { StudyTransferView().environmentObject(s) }
        .sheet(isPresented:$grammar) { GrammarLibrary().environmentObject(s) }
        .sheet(isPresented:$newWord) { EditWord(existing:nil) }
        .task {
            while !Task.isCancelled {
                seconds = Date()
                do { try await Task.sleep(for:.seconds(15)) } catch { break }
            }
        }
    }
    func candidate(_ word:Entry) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:3) {
                Text(word.word).font(.headline)
                Text(word.definition).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {
                s.archive.practice(word) { $0.scheduled = true; $0.due = nil }
                s.save()
            } label: { Image(systemName:"plus.circle.fill").font(.title2).frame(width:36,height:36) }
                .buttonStyle(.borderless).accessibilityLabel("Добавить " + word.word).disabled(s.readOnly)
        }
    }
    func practiceView(_ entry:Entry) -> some View {
        VStack(spacing:14) {
            HStack {
                Text(reverse ? "RU → " + s.pack.short : s.pack.short + " → RU")
                Text(round.scheduled ? "По плану" : "Тренировка")
                Spacer()
                Text("\(initial-queue.count+1) / \(initial)").monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary)
            ProgressView(value:Double(initial - queue.count),total:Double(max(1,initial)))
            ScrollView {
                if written {
                    WrittenRecall(entry:entry,reverse:reverse,answer:$answer,revealed:$revealed,language:s.pack).id(entry.id)
                } else {
                Button { revealed.toggle() } label: {
                    VStack(spacing:16) {
                        Text(reverse ? "РУССКИЙ":s.pack.name.uppercased()).font(.caption.bold()).tracking(1.3).foregroundStyle(accentInk)
                        Text(reverse ? entry.definition : entry.word).font(.largeTitle.weight(.semibold))
                        if revealed {
                            Divider()
                            Text(reverse ? entry.word : entry.definition).font(.title2).foregroundStyle(accentInk)
                            if !entry.example.isEmpty { Text(entry.example).italic().foregroundStyle(.secondary) }
                        } else {
                            Label("Показать ответ",systemImage:"arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                        }
                    }.multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                    .padding(22).frame(maxWidth:.infinity,minHeight:230)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                }
            }
            if revealed {
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                    ForEach(Grade.allCases,id:\.self) { answer in
                        Button { grade(answer,entry) } label: {
                            VStack(spacing:3) {
                                Text(answer.rawValue).font(.headline)
                                if round.scheduled {
                                    Text(answer == .again ? "10 мин" : "\(entry.progress.delay(answer)) дн.").font(.caption)
                                }
                            }.frame(maxWidth:.infinity,minHeight:44)
                        }.buttonStyle(.bordered).tint(answer == .again ? coral : accentInk)
                    }
                }
            } else if !written {
                Text("Вспомни перевод и коснись карточки").foregroundStyle(.secondary).font(.callout)
            }
        }
    }
}

struct WrittenRecall: View {
    let entry:Entry
    let reverse:Bool
    @Binding var answer:String
    @Binding var revealed:Bool
    var language:LanguagePack? = nil
    @FocusState private var typing:Bool
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text(reverse ? "Переведи на " + (language?.lowercaseName ?? "испанский") : "Переведи на русский")
                .font(.callout.weight(.medium)).foregroundStyle(.secondary)
            Text(reverse ? entry.definition : entry.word)
                .font(.title.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
            if revealed {
                let outcome = RecallResult.evaluate(answer,for:entry,reverse:reverse)
                if outcome != .skipped {
                    Text(answer).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Divider()
                switch outcome {
                case .exact: Label("Совпадает",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                case .accents: Label("Проверь ударение и диакритику",systemImage:"character.cursor.ibeam").foregroundStyle(.orange)
                case .different: Label("Сравни с карточкой",systemImage:"text.magnifyingglass").foregroundStyle(.secondary)
                case .skipped: Text("Ответ").foregroundStyle(.secondary)
                }
                Text(reverse ? entry.word : entry.definition).font(.title2).foregroundStyle(accentInk)
                if !entry.example.isEmpty { Text(entry.example).italic().foregroundStyle(.secondary) }
            } else {
                TextField(reverse ? (language.map { $0.native.isEmpty ? $0.name : $0.native } ?? "En español") : "По-русски",text:$answer)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .autocorrectionDisabled().focused($typing)
                    .onSubmit { if !answer.isEmpty { revealed = true } }
                HStack {
                    Button("Показать ответ") { revealed = true }.buttonStyle(.borderless)
                    Spacer()
                    Button("Проверить") { revealed = true }
                        .buttonStyle(.borderedProminent).disabled(answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
            .onAppear { typing = !revealed }
    }
}

private struct StudyTransferView:View {
    @EnvironmentObject private var session:Session
    @Environment(\.dismiss) private var dismiss
    @State private var words = true
    @State private var grammar = false
    @State private var importing = false
    @State private var saving = false
    @State private var document:VocabularyFile?
    @State private var preview:StudyTransfer?
    @State private var message = ""

    private func read(_ result:Result<URL,Error>) {
        preview = nil
        message = ""
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let handle = try FileHandle(forReadingFrom:url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount:5_000_001) ?? Data()
            let file = try StudyTransfer.decode(data)
            if file.additions(to:session.archive).empty { message = "Новых слов и заданий нет." }
            else { preview = file }
        } catch { message = "Не удалось прочитать данные. Выбери JSON занятий Habla до 5 МБ." }
    }
    private func write() {
        message = ""
        do {
            var file = StudyTransfer.export(session.archive,words:words,grammar:grammar)
            let skipped = file.dropInvalid()
            guard !file.entries.isEmpty || !(file.lessons ?? []).isEmpty else {
                message = "В выбранных разделах пока нет материала."
                return
            }
            document = VocabularyFile(bytes:try file.data())
            if skipped > 0 { message = "Пропущено слишком длинных записей: \(skipped)." }
            saving = true
        } catch { message = "Не удалось собрать файл. Проверь длину фраз и размер словаря." }
    }

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if let file = preview {
                        let additions = file.additions(to:session.archive)
                        Text("Проверь перед добавлением").font(.title2.bold())
                        Text("Новых слов · \(additions.words.count)     Заданий · \(additions.lessons.count)")
                        if !additions.lessons.isEmpty {
                            Text("Каждая фраза появится в истории как твоя учебная реплика. Подтверди, только если это твои фразы.").foregroundStyle(.secondary)
                            ForEach(additions.lessons.prefix(4)) { chat in
                                Text(chat.captions.first ?? "").font(.headline)
                            }
                        }
                        Text("Существующие записи и сроки повторений сохранятся.").font(.callout)
                        Button(additions.lessons.isEmpty ? "Добавить слова" : "Это мои фразы · Добавить") {
                            guard !session.readOnly else { return }
                            let pending = file.additions(to:session.archive)
                            var next = session.archive
                            next.words.insert(contentsOf:pending.words,at:0)
                            next.chats.insert(contentsOf:pending.lessons,at:0)
                            do { try session.commitBookWord(next) }
                            catch { message = "Не удалось сохранить. Освободи место и повтори. Данные не изменены."; return }
                            preview = nil
                            message = "Добавлено слов · \(pending.words.count), заданий · \(pending.lessons.count)"
                        }.buttonStyle(.borderedProminent).disabled(session.readOnly || session.phase != .idle)
                        Button("Отмена") { preview = nil }
                    } else {
                        Text("На другое устройство").font(.headline)
                        Toggle("Словарь и прогресс",isOn:$words)
                        Toggle("Мои подтверждённые ошибки",isOn:$grammar)
                        Text(grammar ? "Файл содержит проверенные тобой фразы, исправления и упражнения. Остальные реплики и примеры из разговоров остаются на устройстве." : "В файле будут слова, переводы, избранное и сроки повторений без цитат.").font(.callout).foregroundStyle(.secondary)
                        Button("Сохранить JSON занятий",action:write)
                            .buttonStyle(.borderedProminent).disabled(!words && !grammar)
                        Divider()
                        Text("С другого устройства").font(.headline)
                        Text("Открой файл Habla из приложения на телефоне. Сначала покажем, что будет добавлено.").foregroundStyle(.secondary)
                        Button("Выбрать файл") { importing = true }.disabled(session.readOnly).buttonStyle(.bordered)
                    }
                    if !message.isEmpty { Text(message).font(.callout) }
                }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
            }.navigationTitle("Перенос занятий")
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Готово") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width:500,height:500)
        #endif
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json],onCompletion:read)
        .fileExporter(isPresented:$saving,document:document,contentType:.json,defaultFilename:"Habla-study") { result in
            document = nil
            if case .failure = result { message = "Не удалось записать файл." }
        }
    }
}
