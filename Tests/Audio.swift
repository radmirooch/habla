import AVFoundation
import Speech
@main struct Check {
    static func main() async throws {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/sample.aiff"))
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
            try await recognize(backend, locale: "es_ES", directory: URL(fileURLWithPath:"Data"), audio: audio) { print($0.final, $0.text) }
        } catch { print(error); exit(1) }
    }
}
