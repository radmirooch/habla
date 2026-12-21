import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

// Compact language switch next to the recognition button. It never opens the microphone.
struct DialectPicker: View {
    @EnvironmentObject var s: Session
    var body: some View {
        let choices = s.catalog.dialects(for:s.language)
        if !choices.isEmpty {
            Picker("Где говорят",selection:Binding(get:{ s.dialect(for:s.language) },set:s.chooseDialect)) {
                Text("Не важно").tag("")
                ForEach(choices,id:\.id) { Text($0.name ?? $0.id).tag($0.id) }
            }
        }
    }
}

struct LanguageMenu: View {
    @EnvironmentObject var s: Session
    var body: some View {
        Menu {
            Picker("Изучаемый язык",selection:Binding(get:{ s.language },set:{ s.select(language:$0) })) {
                ForEach(s.catalog.languages) { Text($0.title).tag($0.code) }
            }.pickerStyle(.inline)
            DialectPicker()
        } label: {
            Text(s.pack.name).font(.headline).frame(minHeight:30)
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        #endif
        .fixedSize()
        .help("Изучаемый язык · " + s.pack.name)
        .accessibilityLabel("Изучаемый язык · " + s.pack.name)
    }
}

private enum ImportKind { case model, dictionary }

struct Options: View {
    @EnvironmentObject var s: Session
    @EnvironmentObject var teacher: TeacherSession
    @EnvironmentObject var subtitles: Subtitles
    @Environment(\.dismiss) var dismiss
    @AppStorage("theme") private var theme = Theme.auto
    @State private var importing: ImportKind?
    @State private var busy = false
    @State private var note = ""
    @State private var pendingRetention: Retention?
    @State private var configuringAI = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        return [info?["CFBundleShortVersionString"] as? String, (info?["CFBundleVersion"] as? String).map { "(\($0))" }]
            .compactMap { $0 }.joined(separator:" ")
    }
    private func credit(_ d:PackManifest.Dictionary) -> String {
        let parts:[String] = ["Словарь \(d.from.uppercased()) → \(d.to.uppercased())", d.license ?? "", d.source ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator:" · ")
    }
    private func dictionaryLine(_ d:UserPacks.Dictionary) -> String {
        let parts:[String] = ["Словарь \(d.from.uppercased()) → \(d.to.uppercased())", "\(d.entries) записей", d.license ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator:" · ")
    }
    private func modelLine(_ m:UserPacks.Model) -> String {
        "Модель · " + m.languages.map { $0.uppercased() }.joined(separator:", ") + " · " + size(m.bytes)
    }
    private func size(_ bytes:Int) -> String { ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file) }
    private func chooseRetention(_ value:Retention) {
        if s.expiring(value) > 0 { pendingRetention = value } else { s.retention = value }
    }
    private func applyRetention(_ value:Retention, examples:Bool) {
        s.retention = value
        s.retentionExamples = examples
        if s.applyRetention(on:Date()) > 0 { s.save() }
        pendingRetention = nil
    }
    private func received(_ result:Result<URL,Error>) {
        guard let kind = importing, case .success(let url) = result else { importing = nil; return }
        importing = nil
        busy = true
        note = ""
        Task {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() }; busy = false }
            do {
                if kind == .model { try await s.importModel(url) } else { try await s.importDictionary(url) }
                note = kind == .model ? "Модель добавлена." : "Словарь добавлен."
            } catch { note = error.localizedDescription }
        }
    }

    @ViewBuilder private var languageSection: some View {
        Section("Изучаемый язык") {
            Picker("Язык",selection:Binding(get:{ s.language },set:{ s.select(language:$0) })) {
                ForEach(s.catalog.languages) { Text($0.title).tag($0.code) }
            }.disabled(s.phase != .idle)
            DialectPicker()
            if let d = s.dictionary {
                ForEach(s.catalog.user.dictionaries.filter { $0.from == s.language }) { item in
                    Text("Подключён словарь · " + item.name).font(.caption)
                }
                Text("Словарь \(d.from.uppercased()) → \(d.to.uppercased()) · \(d.items.count) записей" + (s.pack.customDictionary ? " · свой" : ""))
            } else {
                Text("Словаря для этого языка нет. Для перевода слов и фраз нужен доступный на устройстве пакет Apple.").foregroundStyle(.secondary)
            }
            if !s.pack.has(.grammar) {
                Text("Локальные подсказки по грамматике пока есть только для испанского.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
    @ViewBuilder private var themeSection: some View {
        Section("Вид") {
            Picker("Тема",selection:$theme) {
                ForEach(Theme.allCases,id:\.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
        }
    }
    @ViewBuilder private var timingSection: some View {
        Section("Показывать текст") { TimingPicker() }
    }
    @ViewBuilder private var recognitionSection: some View {
        Group {
            Text("Распознаёт речь").font(.headline)
            Picker("Модель",selection:$s.backend) {
                ForEach(Backend.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).disabled(s.loading || s.phase != .idle)
            if s.backend == .tiny {
                let models = s.catalog.user.models.filter { $0.languages.contains(s.language) }
                if !models.isEmpty {
                    Picker("Активная модель",selection:Binding(get:{ s.pack.customModel ? (s.pack.model?.lastPathComponent ?? "") : "" },set:s.chooseModel)) {
                        if s.catalog.manifest.languages.contains(where:{ $0.code == s.language }) {
                            Text("Встроенная").tag("")
                        }
                        ForEach(models) { Text($0.name).tag($0.file) }
                    }.disabled(busy || s.phase != .idle)
                }
                if let model = s.pack.model {
                    Label("TinyASR · работает без сети",systemImage:"checkmark.circle.fill").foregroundStyle(accentInk)
                    Text((s.pack.customModel ? "Своя модель · " : "Уже в приложении · ") + model.lastPathComponent)
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("Для этого языка нет модели TinyASR. Импортируй свою модель ниже или выбери Apple.").foregroundStyle(.secondary)
                }
            } else if !s.checked { ProgressView() }
            else if s.locales.isEmpty { Text("Apple Speech не поддерживает этот язык на устройстве.") }
            else {
                Picker("Вариант языка",selection:$s.locale) {
                    ForEach(s.locales,id:\.self) { Text(Locale(identifier:"ru").localizedString(forIdentifier:$0) ?? $0).tag($0) }
                }.disabled(s.loading)
                .onChange(of:s.locale) { Task { await s.refresh() } }
                if s.loading { ProgressView("Загрузка…") }
                else if s.ready { Label("Пакет установлен",systemImage:"checkmark.circle.fill").foregroundStyle(accentInk) }
                else {
                    Text("Для загрузки потребуется интернет. Размер пакета определяет система.")
                    Button("Скачать пакет Apple") { Task { await s.install() } }
                }
            }
        }
    }
    @ViewBuilder private var packsSection: some View {
        Section("Модели и словари") {
            recognitionSection
            Text("Свои файлы хранятся только на этом Mac. Модель до 300 МБ можно выбрать выше. Словари дополняют встроенный, при совпадении побеждает последняя добавленная запись.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(s.catalog.user.models) { m in
                HStack {
                    VStack(alignment:.leading) {
                        Text(m.name + (s.backend == .tiny && s.pack.customModel && s.pack.model?.lastPathComponent == m.file ? " · активна" : ""))
                        Text(modelLine(m))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role:.destructive) {
                        do { try s.removeModel(m.file); note = "Модель удалена." } catch { note = error.localizedDescription }
                    } label: { Text("Удалить") }.buttonStyle(.borderless).disabled(busy || s.phase != .idle)
                }
            }
            Button("Добавить модель .tzf") { importing = .model }.disabled(busy || s.phase != .idle)
            Text("Переводит слова").font(.headline)
            ForEach(s.catalog.manifest.dictionaries,id:\.id) { d in
                Text(LanguagePack.displayName(d.from) + " → русский · уже в приложении")
            }
            ForEach(s.catalog.user.dictionaries) { d in
                HStack {
                    VStack(alignment:.leading) {
                        Text(d.name)
                        Text(dictionaryLine(d))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role:.destructive) {
                        do { try s.removeDictionary(d.file); note = "Словарь удалён." } catch { note = error.localizedDescription }
                    } label: { Text("Удалить") }.buttonStyle(.borderless).disabled(busy || s.phase != .idle)
                }
            }
            HStack {
                Button("Добавить словарь JSON") { importing = .dictionary }
                if busy { ProgressView().controlSize(.small) }
            }.disabled(busy || s.phase != .idle)
            if !note.isEmpty { Text(note).font(.callout) }
            Text("Переводит фразы").font(.headline)
            if subtitles.bundled {
                Text(s.pack.name + " → русский · встроенный перевод без сети")
                Text("Пакет Apple можно установить дополнительно. Если он установлен, Habla сначала использует его.").font(.callout).foregroundStyle(.secondary)
            }
            Text(s.pack.name + " → русский · Apple")
            if subtitles.preparing || subtitles.status == nil { ProgressView() }
            else if subtitles.status == .installed { Text("Пакет установлен · работает без сети") }
            else if subtitles.status == .supported { Button("Скачать") { subtitles.download() } }
            else { Text("Перевод Apple недоступен на устройстве") }
            Text("Размером и удалением пакета управляет система.").foregroundStyle(.secondary)
            if !s.catalog.dialects(for:s.language).isEmpty {
                Text("Диалекты").font(.headline)
                DialectPicker()
                Text("Местные слова и выражения · уже в приложении").foregroundStyle(.secondary)
            }
            aiSection
        }
    }
    @ViewBuilder private var historySection: some View {
        Section("История") {
            ForEach(s.legacySources,id:\.self) { url in
                if s.legacyChanged(url) { Text("Старая история изменилась. Можно повторить импорт.") }
                Button("Импортировать историю из " + url.deletingLastPathComponent().lastPathComponent + (url.lastPathComponent == "History.v2.json" ? " (v2)" : "")) {
                    s.importHistory(url)
                }.disabled(s.readOnly || s.phase != .idle)
                Text("Исходный файл останется отдельно. Срок хранения и удаление в Habla на него не действуют.").font(.caption)
            }
            Picker("Хранить разговоры",selection:Binding(get:{ s.retention },set:chooseRetention)) {
                ForEach(Retention.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.disabled(s.readOnly)
            Toggle("Удалять примеры в словаре вместе с репликами",isOn:$s.retentionExamples)
            Text("Удаляются реплики и их разборы. Слова и избранное остаются. Учебные фразы и задания не удаляются по сроку.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var aiSection: some View {
        Group {
            Text("Объясняет ошибки").font(.headline)
            Text("ИИ-помощник")
            Toggle("Включить вкладку «С ИИ»",isOn:$teacher.enabled)
            if teacher.enabled {
                if let recipient = teacher.provider.recipient {
                    Label("Получатель · " + recipient,systemImage:"arrow.up.forward.app")
                } else {
                    Text("Подключи Ollama, LM Studio или свой сервер. Без подключения вкладка скрыта.").foregroundStyle(.secondary)
                }
                Button(teacher.api == nil ? "Подключить модель" : "Изменить подключение") { configuringAI = true }
            } else {
                Text("Выключен. Ничего не отправляется.").foregroundStyle(.secondary)
            }
        }
    }
    @ViewBuilder private var experimentsSection: some View {
        #if VOICE_ENGINE
        Section("Эксперименты") {
            Toggle("Определение своего голоса",isOn:Binding(get:{ s.voiceExperiment },set:{ on in
                s.voiceExperiment = on
                if !on { s.voiceMatching = false; s.voiceStudy = false }
            })).disabled(s.phase != .idle)
            Text("Показывает кнопку «Мой голос» в «Диалоге». Выключается после перезапуска. Профиль голоса хранится как числовой отпечаток, запись не сохраняется.")
                .font(.callout).foregroundStyle(.secondary)
        }
        #endif
    }
    @ViewBuilder private var aboutSection: some View {
        Section("О Habla") {
            if !version.isEmpty { Text("Версия " + version) }
            Text("Звук обрабатывается в памяти и не сохраняется. Текст остаётся в истории до удаления или окончания срока хранения. Другие участники должны знать о расшифровке.")
            ForEach(s.catalog.manifest.dictionaries, id:\.id) { d in
                Text(credit(d)).font(.callout)
            }
            Link("TinyASR · GPLv3+ · Silero VAD (MIT)",destination:URL(string:"https://github.com/dkaraush/tinyasr")!)
        }
    }

    var body: some View {
        VStack {
            HStack {
                Text("Настройки").font(.title2.bold())
                Spacer()
                Button("Готово") { dismiss() }.disabled(s.loading || busy)
            }.padding()
            Form {
                themeSection
                languageSection
                timingSection
                packsSection
                historySection
                experimentsSection
                aboutSection
            }.formStyle(.grouped).disabled(s.readOnly)
        }.interactiveDismissDisabled(s.loading || busy)
        #if os(macOS)
        .frame(width:500,height:600)
        #endif
        .fileImporter(isPresented:Binding(get:{ importing != nil },set:{ if !$0 { importing = nil } }),
                      allowedContentTypes:importing == .dictionary ? [.json] : [UTType(filenameExtension:"tzf") ?? .data, .data],
                      onCompletion:received)
        .confirmationDialog("Удалить старые разговоры?",isPresented:Binding(get:{ pendingRetention != nil },set:{ if !$0 { pendingRetention = nil } }),
                            titleVisibility:.visible,presenting:pendingRetention) { value in
            Button("Удалить вместе с примерами",role:.destructive) { applyRetention(value,examples:true) }
            Button("Удалить, сохранив примеры",role:.destructive) { applyRetention(value,examples:false) }
            Button("Отмена",role:.cancel) { pendingRetention = nil }
        } message: { value in
            Text("Срок «\(value.rawValue)» удалит разговоров · \(s.expiring(value)). Слова и избранное останутся в словаре.")
        }
        .sheet(isPresented:$configuringAI) { TeacherSettings().environmentObject(teacher) }
    }
}
