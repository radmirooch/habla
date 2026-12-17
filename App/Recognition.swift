import Foundation
import AVFoundation
import Speech

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Backend: String, CaseIterable, Codable {
    case tiny = "TinyASR", apple = "Apple"
}

struct TimedWord: Decodable {
    let text:String
    let start,end:Double
}

struct Update {
    let text: String
    let final: Bool
    var range: CMTimeRange? = nil
    var tinyWords:[TimedWord]? = nil
    #if VOICE_ENGINE
    var window:VoiceWindow? = nil
    #endif
    var appleRuns:[TimedWord] = []
}

final class Tiny {
    private let model: OpaquePointer
    private let session: OpaquePointer
    // The model file and its languages come from the pack manifest or a user import.
    init(directory: URL, language: String = "es", model: URL? = nil) throws {
        let catalog = PackCatalog(resources: directory)
        guard let modelURL = model ?? catalog.pack(language)?.model, let vadURL = catalog.vad else {
            throw Problem("Нет модели распознавания для языка " + language.uppercased())
        }
        try PackImport.checkSize(modelURL)
        let asr = try Data(contentsOf: modelURL, options: .mappedIfSafe)
        let vad = try Data(contentsOf: vadURL, options: .mappedIfSafe)
        var error = [CChar](repeating: 0, count: 512)
        let pointer = asr.withUnsafeBytes { a in
            vad.withUnsafeBytes { b in
                tinyasr_load(a.bindMemory(to: UInt8.self).baseAddress, a.count, b.bindMemory(to: UInt8.self).baseAddress, b.count, &error, 512)
            }
        }
        guard let p = pointer else { throw Problem("TinyASR · " + String(cString: error)) }
        let known = (0..<tinyasr_lang_count(p)).compactMap { tinyasr_lang(p, $0).map { String(cString: $0).lowercased() } }
        guard known.contains(language.lowercased()) else {
            tinyasr_free(p)
            throw Problem("Модель TinyASR не поддерживает язык " + language.uppercased())
        }
        tinyasr_set_threads(p, 2)
        guard let s = tinyasr_session_new(p, language, language, nil, 4, 0) else {
            tinyasr_free(p)
            throw Problem("Не удалось начать сеанс TinyASR")
        }
        self.model = p
        session = s
    }
    deinit { tinyasr_session_free(session); tinyasr_free(model) }

    struct Event: Decodable {
        let type: String
        let open, tail, words: [TimedWord]?
    }
    func process(_ pcm: AVAudioPCMBuffer?) throws -> [Update] {
        let json: UnsafePointer<CChar>?
        if let pcm {
            json = tinyasr_session_push(session, pcm.floatChannelData![0], Int(pcm.frameLength))
        } else { json = tinyasr_session_finish(session) }
        guard let json else { throw Problem("Ошибка обработки TinyASR") }
        return try JSONDecoder().decode([Event].self, from: Data(bytes: json, count: strlen(json))).compactMap { e in
            guard e.type == "partial" || e.type == "commit" else { return nil }
            let words = e.words ?? ((e.open ?? []) + (e.tail ?? []))
            return Update(text: words.map(\.text).joined(separator: " "), final: e.type == "commit",tinyWords:words)
        }
    }
}

final class Converter {
    let target: AVAudioFormat
    var converter: AVAudioConverter?
    init(_ format: AVAudioFormat) { target = format }
    func convert(_ input: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        if input.format == target { return input }
        if converter?.inputFormat != input.format {
            converter = AVAudioConverter(from: input.format, to: target)
            converter?.primeMethod = .none
        }
        let n = ceil(Double(input.frameLength) * target.sampleRate / input.format.sampleRate) + 64
        guard let converter, let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: UInt32(n)) else {
            throw Problem("Неподдерживаемый формат микрофона")
        }
        var error: NSError?
        var used = false
        let status = converter.convert(to: out, error: &error) { _, state in
            if used { state.pointee = .noDataNow; return nil }
            used = true
            state.pointee = .haveData
            return input
        }
        if let error { throw error }
        if status == .error { throw Problem("Ошибка преобразования звука") }
        return out
    }
}

typealias Audio = AsyncThrowingStream<AnalyzerInput, Error>
typealias Report = @Sendable (Update) async -> Void

func recognize(_ backend: Backend, locale: String, directory: URL, language: String = "es", model: URL? = nil, audio: Audio, voices:Bool = false, report: @escaping Report) async throws {
    if backend == .tiny {
        let tiny = try Tiny(directory: directory, language: language, model: model)
        let converter = Converter(AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!)
        #if VOICE_ENGINE
        var window=VoiceWindow()
        #endif
        func process(_ pcm:AVAudioPCMBuffer?) async throws {
            #if VOICE_ENGINE
            if voices,let pcm {window.push(pcm)}
            #endif
            for change in try tiny.process(pcm) {
                #if VOICE_ENGINE
                if voices && change.final {
                    var tagged=change;tagged.window=window
                    await report(tagged);continue
                }
                #endif
                await report(change)
            }
        }
        for try await frame in audio {
            try Task.checkCancellation()
            let pcm = try converter.convert(frame.buffer)
            if pcm.frameLength > 0 {
                try await process(pcm)
            }
        }
        try await process(nil)
        return
    }
    guard SpeechTranscriber.isAvailable else { throw Problem("Apple Speech недоступен на устройстве") }
    guard !locale.isEmpty else { throw Problem("Apple Speech не поддерживает выбранный язык на этом устройстве") }
    let transcriber = SpeechTranscriber(locale: Locale(identifier: locale), preset: .timeIndexedProgressiveTranscription)
    guard await AssetInventory.status(forModules: [transcriber]) == .installed else {
        throw Problem("Скачайте пакет Apple в настройках приложения")
    }
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
        throw Problem("Не найден аудиоформат Apple Speech")
    }
    let converter = Converter(format)
    let (stream, feeder) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(48))
    let reader = Task {
        for try await result in transcriber.results {
            let text = result.text
            let runs = text.runs.compactMap { run -> TimedWord? in
                guard let range = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] else { return nil }
                return TimedWord(text:String(text[run.range].characters),start:range.start.seconds,end:range.end.seconds)
            }
            await report(Update(text:String(text.characters),final:result.isFinal,range:result.range,appleRuns:runs))
        }
    }
    do {
        try await analyzer.start(inputSequence: stream)
        for try await frame in audio {
            try Task.checkCancellation()
            let pcm = try converter.convert(frame.buffer)
            if pcm.frameLength > 0 {
                if case .dropped = feeder.yield(AnalyzerInput(buffer: pcm)) { throw Problem("Apple Speech не успевает за звуком") }
            }
        }
        feeder.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reader.value
    } catch {
        feeder.finish()
        reader.cancel()
        await analyzer.cancelAndFinishNow()
        throw error
    }
}
