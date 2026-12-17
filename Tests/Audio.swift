import AVFoundation
import Speech
@main struct Check {
    static func main() async throws {
        // audio <tiny|apple> [file] [language]
        let args = CommandLine.arguments
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: args.count > 2 ? args[2] : ".build/sample.aiff"))
        let language = args.count > 3 ? args[3] : "es"
        let backend: Backend = CommandLine.arguments.contains("apple") ? .apple : .tiny
        let (audio, feed) = Audio.makeStream()
        Task {
            while file.framePosition < file.length {
                let frame = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048)!
                try file.read(into: frame)
                feed.yield(AnalyzerInput(buffer: frame))
                try await Task.sleep(for: .milliseconds(90))
            }
            feed.finish()
        }
        do {
            try await recognize(backend, locale: language == "en" ? "en_US" : "es_ES", directory: URL(fileURLWithPath:"Data"), language: language, audio: audio) { print($0.final, $0.text) }
        } catch { print(error); exit(1) }
    }
}
