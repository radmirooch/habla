import SwiftUI

struct SpeechReviewList: View {
    @EnvironmentObject var session:Session
    @Environment(\.dismiss) var dismiss
    let chatID:UUID
    // Nothing is graded before the person confirms the author.
    private func guessed(_ chat:Conversation) -> [Int] {
        (chat.attribution ?? [:]).filter{ $0.value == 0 && chat.review($0.key) == nil && chat.captions.indices.contains($0.key) }.keys.sorted()
    }
    private func confirm(_ rows:[Int]) {
        guard !session.readOnly,let i = session.archive.chats.firstIndex(where:{ $0.id == chatID }) else { return }
        for j in rows { session.archive.chats[i].mark(j,speaker:.me,spoken:session.archive.chats[i].captions[j],lesson:nil) }
        session.save()
    }
    private func hasFix(_ item:SpeechReview?,_ chat:Conversation) -> Bool {
        guard let item, item.speaker == .me, let spoken = item.spoken, session.supports(.grammar,chat.language) else { return false }
        return GrammarLesson.suggest(spoken,regional:session.supports(.regions,chat.language)) != nil
    }
    var body:some View {
        NavigationStack {
            Group {
                if let chat = session.archive.chats.first(where: { $0.id == chatID && $0.media != true }) {
                    List {
                        Text("Выбери свою реплику и проверь, что именно ты сказал. Остальные можно пропустить.")
                            .foregroundStyle(.secondary)
                        let mine = guessed(chat)
                        if !mine.isEmpty {
                            Button("Подтвердить мои реплики · \(mine.count)",systemImage:"checkmark.circle.fill") { confirm(mine) }
                                .disabled(session.readOnly)
                            Text("Их подписал как твои «Кто говорит». Если реплика чужая, открой её и измени автора.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(chat.captions.indices,id:\.self) { index in
                            let item = chat.review(index)
                            NavigationLink {
                                SpeechEditor(chatID:chat.id,index:index,original:chat.captions[index],item:item)
                            } label: {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(item?.spoken ?? chat.captions[index]).font(.body)
                                    Text(item?.lesson?.topic ?? (hasFix(item,chat) ? "Я · возможная ошибка" : item?.speaker.rawValue ?? chat.voiceHint(index)))
                                        .font(.caption).foregroundStyle(item?.lesson == nil ? Color.secondary : accentInk)
                                }.padding(.vertical,5)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Разбор диалога")
            .toolbar { Button("Готово") { dismiss() } }
        }
        #if os(macOS)
        .frame(minWidth:420,idealWidth:480,minHeight:490,idealHeight:590)
        #endif
    }
}

struct SpeechEditor: View {
    @EnvironmentObject private var teacher:TeacherSession
    @State private var aiSuggestion:GrammarLesson?
    @State private var checking = false
    @State private var sending = false
    @State private var feedback = ""
    @State private var request:Task<Void,Never>?
    @State private var ticket = UUID()
    @EnvironmentObject var session:Session
    @Environment(\.dismiss) var dismiss
    let chatID:UUID
    let index:Int
    let original:String
    let existing:SpeechReview?
    @State private var speaker:Speaker
    @State private var spoken:String
    @State private var manual:Bool
    @State private var correction:String
    @State private var note:String
    @State private var removing = false

    init(chatID:UUID,index:Int,original:String,item:SpeechReview?) {
        self.chatID = chatID
        self.index = index
        self.original = original
        existing = item
        _speaker = State(initialValue:item?.speaker ?? .unknown)
        _spoken = State(initialValue:item?.spoken ?? original)
        let custom = item?.lesson != nil && item?.lesson?.transfer == nil
        _manual = State(initialValue:custom)
        _correction = State(initialValue:custom ? item?.lesson?.correction ?? "" : "")
        _note = State(initialValue:custom ? item?.lesson?.explanation ?? "" : "")
    }
    private var lesson:GrammarLesson? {
        guard speaker == .me else { return nil }
        if !manual, let aiSuggestion { return aiSuggestion }
        if !manual, existing?.spoken == spoken, let saved = existing?.lesson { return saved }
        // Local rules exist only for languages with the "grammar" feature.
        let code = session.archive.chats.first { $0.id == chatID }?.language ?? session.language
        let local = session.supports(.grammar,code)
        return manual ? GrammarLesson.custom(spoken:spoken,correction:correction,note:note) : local ? GrammarLesson.suggest(spoken,regional:session.supports(.regions,code)) : nil
    }
    private func resetAI() {
        ticket = UUID()
        request?.cancel()
        request = nil
        checking = false
        sending = false
        aiSuggestion = nil
        feedback = ""
    }
    private func inspect() {
        guard let provider = teacher.api,speaker == .me,!manual,
              let code = session.archive.chats.first(where:{ $0.id == chatID })?.language else { return }
        let name = session.catalog.pack(code)?.lowercaseName ?? LanguagePack.displayName(code)
        let api = provider.adapted(code:code,name:name,regional:session.supports(.regions,code),directory:session.directory)
        resetAI()
        let key = ticket
        let source = spoken.trimmingCharacters(in:.whitespacesAndNewlines)
        sending = true
        request = Task { @MainActor in
            defer { if key == ticket { sending = false; request = nil } }
            do {
                let raw = try await api.ask(source,grammar:true)
                guard key == ticket,!Task.isCancelled else { return }
                aiSuggestion = try TeacherAPI.lesson(raw,source:source)
                feedback = aiSuggestion == nil ? "ИИ не нашёл явной ошибки. Локальные подсказки можно проверить ниже." : "Предложение ИИ. Проверь смысл перед сохранением."
            } catch {
                guard key == ticket,!Task.isCancelled else { return }
                feedback = (error as? TeacherAPI.Failure)?.errorDescription ?? "Не удалось получить ответ. Проверь подключение."
            }
        }
    }
    private func confirmation(_ api:TeacherAPI) -> String {
        let recipient = api.model + " · " + api.url.absoluteString
        return [recipient,spoken,"Модель получит только эту реплику и инструкцию по проверке грамматики."].joined(separator:"\n\n")
    }
    @ViewBuilder private var teacherActions:some View {
        if !manual {
            if let api = teacher.api {
                if sending {
                    Button("Отменить запрос",action:resetAI)
                } else {
                    Button("Разобрать с ИИ") { checking = true }
                        .disabled(GrammarLesson.normalized(spoken).isEmpty || spoken.utf16.count > 500)
                        .alert("Отправить эту фразу?",isPresented:$checking) {
                            Button("Отправить",action:inspect)
                            Button("Отмена",role:.cancel) {}
                        } message: {
                            Text(verbatim:confirmation(api))
                        }
                }
                if !feedback.isEmpty { Text(feedback).font(.callout).foregroundStyle(.secondary) }
            } else {
                Text("Для разбора с ИИ включи помощника в настройках.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private func apply(_ lesson:GrammarLesson?) {
        guard let i = session.archive.chats.firstIndex(where: { $0.id == chatID }),
              session.archive.chats[i].captions.indices.contains(index),
              session.archive.chats[i].captions[index] == original else { return }
        #if VOICE_ENGINE
        // «Not me» also stops a voice that is about to be remembered.
        if speaker != .me { session.voiceEpoch += 1 }
        #endif
        session.archive.chats[i].mark(index,speaker:speaker,spoken:spoken,lesson:lesson)
        session.save()
        dismiss()
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text(original).font(.title3.weight(.medium))
                Picker("Автор",selection:$speaker) {
                    ForEach(Speaker.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                if speaker == .me {
                    Text("Как я сказал").font(.headline)
                    TextField("Точная реплика",text:$spoken,axis:.vertical)
                        .lineLimit(1...5).textFieldStyle(.roundedBorder).autocorrectionDisabled()
                    Text("Исправь только неточности распознавания. Если слышно двоих, оставь свою часть.")
                        .font(.callout).foregroundStyle(.secondary)
                    teacherActions
                    Toggle("Своё исправление",isOn:$manual)
                    if manual {
                        TextField("Исправленный вариант",text:$correction,axis:.vertical)
                            .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                        TextField("Что запомнить (необязательно)",text:$note,axis:.vertical).textFieldStyle(.roundedBorder)
                    }
                    if let lesson, !sending {
                        VStack(alignment:.leading,spacing:9) {
                            Text(manual ? "Мой вариант" : "Возможная правка").font(.caption).foregroundStyle(.secondary)
                            Text(lesson.correction).font(.title3.bold()).foregroundStyle(accentInk)
                            if !lesson.explanation.isEmpty { Text(lesson.explanation) }
                            Text("Повторение в разделе «Карточки»").font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding().background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
                        Button { apply(lesson) } label: {
                            Text(existing?.lesson == lesson ? "Сохранить задание" : "Подтвердить и добавить задание")
                                .frame(maxWidth:.infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                    } else if !sending {
                        Text(manual ? "Введи свой вариант, отличный от исходной фразы." : "Для этой фразы пока нет подсказки. Можно добавить свою правку.")
                            .foregroundStyle(.secondary)
                    }
                }
                Button {
                    if existing?.lesson != nil { removing = true } else { apply(nil) }
                } label: {
                    Text(speaker == .me ? "Сохранить без задания" : "Сохранить автора").frame(maxWidth:.infinity)
                }.buttonStyle(.bordered).disabled(speaker == .me && GrammarLesson.normalized(spoken).isEmpty)
            }.padding(20)
        }.background(paper).navigationTitle("Автор и текст")
        .onChange(of:spoken) { resetAI() }
        .onChange(of:speaker) { resetAI() }
        .onChange(of:manual) { resetAI() }
        .onDisappear { resetAI() }
        .confirmationDialog("Убрать задание и его прогресс?",isPresented:$removing,titleVisibility:.visible) {
            Button("Убрать задание",role:.destructive) { apply(nil) }
            Button("Отмена",role:.cancel) {}
        }
    }
}

struct GrammarLibrary: View {
    @EnvironmentObject var session:Session
    @Environment(\.dismiss) var dismiss
    @State var rules = false
    #if os(macOS)
    private func tab(_ title:String,showRules:Bool) -> some View {
        Button { rules = showRules } label: {
            Text(title).font(.headline).frame(maxWidth:.infinity,minHeight:30)
                .foregroundStyle(rules == showRules ? accentInk : readingInk)
                .background(rules == showRules ? paper : Color.clear,in:RoundedRectangle(cornerRadius:9))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(rules == showRules ? .isSelected : [])
    }
    #endif
    var body:some View {
        NavigationStack {
            let tasks = session.archive.personalTasks
            let groups = Dictionary(grouping:tasks) { session.archive.personalReview($0)?.lesson?.topic ?? "" }
            let topics = groups.keys.sorted { a,b in
                let left = groups[a]?.count ?? 0, right = groups[b]?.count ?? 0
                return left == right ? a < b : left > right
            }
            VStack(spacing:0) {
                #if os(macOS)
                HStack(spacing:4) {
                    tab("Задания",showRules:false)
                    tab("Правила",showRules:true)
                }.padding(4).background(.quaternary,in:RoundedRectangle(cornerRadius:12)).padding()
                #else
                Picker("Раздел",selection:$rules) {
                    Text("Задания").tag(false)
                    Text("Правила").tag(true)
                }.pickerStyle(.segmented).labelsHidden().padding()
                #endif
                List {
                    ForEach(topics,id:\.self) { topic in
                        Section(topic) {
                            ForEach(groups[topic] ?? []) { key in
                                if let item = session.archive.personalReview(key), let lesson = item.lesson {
                                    if rules {
                                        VStack(alignment:.leading,spacing:8) {
                                            Text(item.spoken ?? item.original).foregroundStyle(.secondary)
                                            Text(lesson.correction).font(.headline).foregroundStyle(accentInk)
                                            if !lesson.explanation.isEmpty { Text(lesson.explanation) }
                                        }.padding(.vertical,8)
                                    } else {
                                        NavigationLink {
                                            GrammarExercise(key:key,lesson:lesson)
                                        } label: {
                                            VStack(alignment:.leading,spacing:5) {
                                                Text(item.spoken ?? item.original).font(.body)
                                                if let due = item.due, due > Date() {
                                                    Text("Повторить " + due.formatted(date:.abbreviated,time:.shortened))
                                                        .font(.caption).foregroundStyle(.secondary)
                                                } else {
                                                    Text(item.due == nil ? "Новое задание" : "Пора повторить")
                                                        .font(.caption).foregroundStyle(accentInk)
                                                }
                                            }.padding(.vertical,4)
                                        }.disabled(session.readOnly)
                                    }
                                }
                            }
                        }
                    }
                }.overlay {
                    if tasks.isEmpty {
                        ContentUnavailableView("Заданий пока нет",systemImage:"text.book.closed",description:Text("Открой диалог в истории, нажми «Разобрать» и подтверди свою ошибку."))
                    }
                }
            }.background(paper).navigationTitle("Моя грамматика")
            .toolbar { Button("Готово") { dismiss() } }
        }
        #if os(macOS)
        .frame(minWidth:420,idealWidth:480,minHeight:490,idealHeight:590)
        #endif
    }
}

struct GrammarExercise: View {
    @EnvironmentObject var session:Session
    @Environment(\.dismiss) var dismiss
    let key:PersonalTask
    let lesson:GrammarLesson
    @State private var reply = ""
    @State private var second = false
    @State private var feedback:Bool?
    @State private var clean = true
    @State private var finished = false
    @State private var early = false
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text(lesson.topic).font(.headline).foregroundStyle(accentInk)
                Text(second ? "Новый пример" : lesson.transfer == nil ? "Исправь свою фразу" : "Вставь пропущенное слово")
                Text(second ? lesson.transfer ?? "" : lesson.prompt).font(.title2.weight(.medium))
                TextField("Ответ",text:$reply,axis:.vertical)
                    .textFieldStyle(.roundedBorder).autocorrectionDisabled().disabled(feedback != nil)
                if let feedback {
                    Label(feedback ? "Верно" : "Сравни с образцом",systemImage:feedback ? "checkmark.circle.fill" : "book")
                        .foregroundStyle(feedback ? Color.green : accentInk)
                    Text(second ? lesson.transferAnswer ?? "" : lesson.correction).font(.title3.bold())
                    if !lesson.explanation.isEmpty { Text(lesson.explanation) }
                    if finished {
                        Text(early ? "Досрочная тренировка. Срок повторения сохранён." : clean ? "Следующее повторение запланировано." : "Вернись к этой фразе через 10 минут.").foregroundStyle(.secondary)
                        Button("К заданиям") { dismiss() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Закрепить на новом примере") {
                            second = true
                            self.feedback = nil
                            reply = ""
                        }.buttonStyle(.borderedProminent)
                    }
                } else {
                    Button("Проверить") {
                        let correct = lesson.accepts(reply,second:second)
                        clean = clean && correct
                        feedback = correct
                        if second || lesson.transfer == nil {
                            finished = true
                            let now = Date()
                            early = (session.archive.personalReview(key)?.due ?? .distantPast) > now
                            session.archive.finish(key,lesson:lesson,success:clean,now:now)
                            session.save()
                        }
                    }.buttonStyle(.borderedProminent).disabled(GrammarLesson.normalized(reply).isEmpty)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
        }.background(paper).navigationTitle("Практика")
    }
}
