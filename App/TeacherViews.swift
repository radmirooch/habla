import SwiftUI

@MainActor final class TeacherSession:ObservableObject {
    @Published private(set) var api:TeacherAPI?
    @Published private(set) var messages:[TeacherAPI.Message] = []
    @Published private(set) var waiting = false
    @Published var draft = ""
    @Published var error = ""
    private var request:Task<Void,Never>?
    private var ticket = UUID()

    func configure(_ new:TeacherAPI?) {
        clear()
        api = new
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
    @State private var address = ""
    @State private var model = ""
    @State private var token = ""
    @State private var error = ""
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("Подключение ИИ").font(.title2.bold())
                    Spacer()
                    Button("Закрыть") { dismiss() }
                }
                Text("Введи адрес API Chat Completions и точное имя модели.").foregroundStyle(.secondary)
                TextField("https://…/v1/chat/completions",text:$address)
                TextField("Имя модели",text:$model)
                SecureField("Временный токен, если нужен",text:$token)
                Text("Адрес и модель сохраняются на устройстве. Токен действует до закрытия приложения. Лучше использовать свой прокси или ограниченный токен. Изменение подключения очищает чат и черновик.").font(.callout).foregroundStyle(.secondary)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                Button("Сохранить подключение") {
                    do {
                        let api = try TeacherAPI(address:address,model:model,token:token)
                        lastAddress = api.url.absoluteString
                        lastModel = api.model
                        teacher.configure(api)
                        token = ""
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.buttonStyle(.borderedProminent)
                if teacher.api != nil {
                    Button("Отключить ИИ",role:.destructive) {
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
        .frame(width:500,height:490)
        #endif
        .onAppear { address = lastAddress; model = lastModel }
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
                Text(api.model+" · "+(api.url.host ?? "")).font(.caption).foregroundStyle(.secondary)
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
                            ForEach(["Закажем кофе в Буэнос-Айресе","Собеседование на испанском","Потренируем формы с vos"],id:\.self) { topic in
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
                                    }.buttonStyle(.borderless).disabled(session.phase != .idle || teacher.waiting)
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
            TextField("Напиши по-испански или по-русски",text:$teacher.draft,axis:.vertical)
                .lineLimit(2...5).textFieldStyle(.roundedBorder).autocorrectionDisabled().disabled(teacher.waiting)
            Text("Модель получит текст и до 10 предыдущих сообщений занятия. История разговоров и звук остаются на устройстве. Чат хранится в памяти.").font(.caption).foregroundStyle(.secondary)
            if teacher.waiting {
                HStack { ProgressView().controlSize(.small); Button("Отменить запрос") { teacher.stop() } }
            } else {
                Button { teacher.send() } label: {
                    Label("Отправить",systemImage:"paperplane").frame(maxWidth:.infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(teacher.api == nil || teacher.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }.padding(18).background(paper)
        .sheet(isPresented:$configuring) { TeacherSettings().environmentObject(teacher) }
        .confirmationDialog("Удалить сообщения этого занятия?",isPresented:$confirmClear) {
            Button("Очистить",role:.destructive) { teacher.clear() }
        }
        .alert("Твоя фраза",isPresented:$checking) {
            TextField("Что ты сказал?",text:$own)
            Button("Сохранить и разобрать") {
                let text = own.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !text.isEmpty, text.utf16.count <= 500, session.phase == .idle else {
                    teacher.error = "Нужна одна фраза до 500 символов после остановки разговора."
                    return
                }
                var chat = Conversation(studyPhrase:text)
                chat.mark(0,speaker:.me,spoken:text,lesson:nil)
                session.archive.chats.insert(chat,at:0)
                session.save()
                own = ""
                example = chat
            }
            Button("Отмена",role:.cancel) { own = "" }
        } message: { Text("Оставь только свою испанскую реплику. Она сохранится в истории.") }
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
