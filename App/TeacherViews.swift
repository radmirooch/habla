import SwiftUI

@MainActor final class TeacherSession:ObservableObject {
    @Published private(set) var provider = AssistantProvider.off
    var api:TeacherAPI? { provider.api }
    // Off by default. The tab is visible only when enabled and configured.
    @Published var enabled = UserDefaults.standard.bool(forKey:"teacherEnabled") {
        didSet {
            UserDefaults.standard.set(enabled,forKey:"teacherEnabled")
            if !enabled { configure(nil) }
        }
    }
    var visible:Bool { enabled && api != nil }
    @Published private(set) var messages:[TeacherAPI.Message] = []
    @Published private(set) var waiting = false
    @Published var draft = ""
    @Published var error = ""
    private var request:Task<Void,Never>?
    private var ticket = UUID()
    private var language:(code:String,name:String,regional:Bool,directory:URL)?

    // A recipient approved once is not asked again until the address or model changes.
    private var approvalKey:String? {
        guard let api else { return nil }
        let fields = [api.url.absoluteString, api.model, api.tutorPrompt, "user+10", api.hasToken ? "bearer" : "anonymous"]
        return (try? JSONEncoder().encode(fields))?.base64EncodedString()
    }
    var approved:Bool { approvalKey != nil && UserDefaults.standard.string(forKey:"teacherApproved") == approvalKey }
    func approve() { UserDefaults.standard.set(approvalKey,forKey:"teacherApproved") }

    func configure(_ new:TeacherAPI?) {
        clear()
        if let new, let l = language {
            provider = .openAICompatible(new.adapted(code:l.code,name:l.name,regional:l.regional,directory:l.directory))
        } else {
            provider = new.map { .openAICompatible($0) } ?? .off
        }
    }
    // Restores a keyless local endpoint after launch. Tokens are never stored.
    func restore() {
        guard enabled, api == nil,
              let address = UserDefaults.standard.string(forKey:"teacherEndpoint"),
              let model = UserDefaults.standard.string(forKey:"teacherModel"),
              let saved = try? TeacherAPI(address:address,model:model,token:"") else { return }
        configure(saved)
    }
    func adapt(_ pack:LanguagePack, directory:URL) {
        language = (pack.code,pack.lowercaseName,pack.has(.regions),directory)
        if let api {
            let next = api.adapted(code:pack.code,name:pack.lowercaseName,regional:pack.has(.regions),directory:directory)
            if next != api { configure(next) }
        }
    }
    func stop(){
        ticket = UUID()
        request?.cancel()
        request = nil
        waiting = false
    }
    func clear(){
        stop()
        messages = []
        draft = ""
        error = ""
    }
    func send(){
        let text = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !waiting,let api,!text.isEmpty else { return }
        stop()
        error = ""
        waiting = true
        let submitted = ticket
        let history = messages
        request = Task { [weak self] in
            do {
                let answer = try await api.ask(text,history:history)
                guard let self,submitted == self.ticket else { return }
                self.messages = Array((history + [.init(role:"user",content:text),.init(role:"assistant",content:answer)]).suffix(20))
                self.draft = ""
                self.stop()
            } catch {
                guard let self,submitted == self.ticket else { return }
                self.error = (error as? TeacherAPI.Failure)?.errorDescription ?? "Не удалось связаться с моделью. Проверь адрес и доступ к серверу."
                self.stop()
            }
        }
    }
}

struct TeacherSettings:View {
    @EnvironmentObject var teacher:TeacherSession
    @Environment(\.dismiss) private var dismiss
    // Only endpoint and model preferences persist. Credentials are session only.
    @AppStorage("teacherEndpoint") private var lastAddress = ""
    @AppStorage("teacherModel") private var lastModel = ""
    @State private var preset = AssistantPreset.ollama
    @State private var address = ""
    @State private var model = ""
    @State private var token = ""
    @State private var error = ""
    private var host:String { URLComponents(string:address.trimmingCharacters(in:.whitespacesAndNewlines))?.host ?? "—" }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("ИИ-помощник").font(.title2.bold())
                    Spacer()
                    Button("Закрыть") { dismiss() }
                }
                Text("Совместимый API Chat Completions. Модель на этом компьютере работает без интернета.").foregroundStyle(.secondary)
                Picker("Где работает модель",selection:$preset) {
                    ForEach(AssistantPreset.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.onChange(of:preset) { _,value in if let fixed = value.address { address = fixed } else if AssistantPreset.matching(address) != .custom { address = "" } }
                TextField("https://…/v1/chat/completions",text:$address).disabled(preset != .custom)
                TextField(preset == .ollama ? "Имя модели, например llama3.2" : "Имя модели",text:$model)
                if preset == .custom {
                    SecureField("Временный токен, если нужен",text:$token)
                }
                Label("Получатель · " + host,systemImage:"arrow.up.forward.app").font(.callout)
                Text("Отправляется только то, что ты сам отправишь в «С ИИ» или выберешь для разбора. История разговоров и звук остаются на устройстве. HTTP разрешён только для localhost. Адрес и модель сохраняются, токен действует до закрытия приложения.").font(.callout).foregroundStyle(.secondary)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                Button("Сохранить подключение") {
                    do {
                        let api = try TeacherAPI(address:address,model:model,token:preset == .custom ? token : "")
                        lastAddress = api.url.absoluteString
                        lastModel = api.model
                        teacher.configure(api)
                        token = ""
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.buttonStyle(.borderedProminent)
                if teacher.api != nil {
                    Button("Отключить модель",role:.destructive) {
                        teacher.configure(nil)
                        lastAddress = ""
                        lastModel = ""
                        token = ""
                        dismiss()
                    }
                }
            }.textFieldStyle(.roundedBorder).autocorrectionDisabled()
                .controlSize(.large).padding(22)
        }
        #if os(macOS)
        .frame(width:500,height:520)
        #endif
        .onAppear {
            address = lastAddress.isEmpty ? AssistantPreset.ollama.address! : lastAddress
            preset = AssistantPreset.matching(address)
            model = lastModel
        }
    }
}

struct TeacherView:View {
    @EnvironmentObject private var teacher:TeacherSession
    @EnvironmentObject private var session:Session
    @State private var configuring = false
    @State private var example:Conversation?
    @State private var confirmClear = false
    @State private var own = ""
    @State private var checking = false
    @State private var confirming = false
    private var topics:[String] {
        session.language == "es" && session.supports(.regions) ? ["Закажем кофе в Буэнос-Айресе","Собеседование на испанском","Потренируем формы с vos"]
            : ["Закажем кофе","Собеседование на работу","Расскажу, как прошёл день"]
    }
    private func submit() {
        if teacher.approved { teacher.send() } else { confirming = true }
    }
    var body:some View {
        VStack(spacing:12) {
            HStack {
                Text("Занятие с ИИ").font(.title.bold())
                Spacer()
                if !teacher.messages.isEmpty {
                    Button { confirmClear = true } label: { Image(systemName:"trash") }.accessibilityLabel("Очистить чат")
                }
                Button { configuring = true } label: { Image(systemName:"slider.horizontal.3") }.accessibilityLabel("Настроить ИИ")
            }
            if let api = teacher.api {
                Text(api.model+" · "+api.url.absoluteString).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth:.infinity,alignment:.leading)
            } else {
                Button("Подключить свою модель") { configuring = true }.buttonStyle(.borderedProminent)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:12) {
                        if teacher.messages.isEmpty {
                            Text("¿De qué hablamos hoy?").font(.title2.bold()).padding(.top,15)
                            Text("Выбери тему или напиши свой вопрос. Ответы появятся здесь.").foregroundStyle(.secondary)
                            ForEach(topics,id:\.self) { topic in
                                Button(topic) { teacher.draft = topic }.buttonStyle(.bordered).disabled(teacher.waiting)
                            }
                        }
                        ForEach(Array(teacher.messages.enumerated()),id:\.offset) { _,message in
                            let mine = message.role == "user"
                            VStack(alignment:.leading,spacing:8) {
                                Text(verbatim:message.content).textSelection(.enabled)
                                if mine {
                                    Button("Разобрать фразу") {
                                        own = message.content
                                        checking = true
                                    }.buttonStyle(.borderless).disabled(session.readOnly || session.phase != .idle || teacher.waiting)
                                }
                            }.padding(14).background(mine ? accentInk.opacity(0.14) : Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:16))
                                .frame(maxWidth:.infinity,alignment:mine ? .trailing : .leading)
                        }
                        Color.clear.frame(height:1).id("last")
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,2)
                }.onChange(of:teacher.messages) {
                    proxy.scrollTo("last",anchor:.bottom)
                }
            }
            if !teacher.error.isEmpty { Text(teacher.error).foregroundStyle(.red) }
            TextField("Напиши на изучаемом языке или по-русски",text:$teacher.draft,axis:.vertical)
                .lineLimit(2...5).textFieldStyle(.roundedBorder).autocorrectionDisabled().disabled(teacher.waiting)
            Text("Модель получит текст и до 10 предыдущих сообщений занятия. История разговоров и звук остаются на устройстве. Чат хранится в памяти.").font(.caption).foregroundStyle(.secondary)
            if teacher.waiting {
                HStack { ProgressView().controlSize(.small); Button("Отменить запрос") { teacher.stop() } }
            } else {
                Button(action:submit) {
                    Label("Отправить",systemImage:"paperplane").frame(maxWidth:.infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(teacher.api == nil || teacher.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }.padding(18).background(paper)
        .sheet(isPresented:$configuring) { TeacherSettings().environmentObject(teacher) }
        .alert("Отправить в ИИ?",isPresented:$confirming) {
            Button("Отправить") { teacher.approve(); teacher.send() }
            Button("Отмена",role:.cancel) {}
        } message: {
            Text(verbatim:"Получатель · " + (teacher.provider.recipient ?? "") + "\n\nМодель получит этот текст, инструкцию преподавателя и до 10 предыдущих сообщений занятия. История разговоров и звук не отправляются.")
        }
        .confirmationDialog("Удалить сообщения этого занятия?",isPresented:$confirmClear) {
            Button("Очистить",role:.destructive) { teacher.clear() }
        }
        .alert("Твоя фраза",isPresented:$checking) {
            TextField("Что ты сказал?",text:$own)
            Button("Сохранить и разобрать") {
                guard !session.readOnly else { return }
                let text = own.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !text.isEmpty, text.utf16.count <= 500, session.phase == .idle else {
                    teacher.error = "Нужна одна фраза до 500 символов после остановки разговора."
                    return
                }
                var chat = Conversation(studyPhrase:text,lang:session.language)
                chat.mark(0,speaker:.me,spoken:text,lesson:nil)
                session.archive.chats.insert(chat,at:0)
                session.save()
                own = ""
                example = chat
            }
            Button("Отмена",role:.cancel) { own = "" }
        } message: { Text("Оставь только свою реплику на изучаемом языке. Она сохранится в истории.") }
        .sheet(item:$example) { c in
            NavigationStack {
                SpeechEditor(chatID:c.id,index:0,original:c.captions[0],item:c.review(0))
                    .toolbar { Button("Закрыть") { example = nil } }
            }
            .environmentObject(session).environmentObject(teacher)
            #if os(macOS)
            .frame(width:460,height:600)
            #endif
        }
    }
}
