import Foundation
import AVFoundation
import Speech

protocol SoundInput: AnyObject {
    var channel: (stream:Audio, continuation:Audio.Continuation) { get }
    func stop()
}

#if os(macOS)
import ScreenCaptureKit

final class MovieAudio: NSObject, SoundInput, SCStreamOutput, SCStreamDelegate {
    let channel = Audio.makeStream(bufferingPolicy:.bufferingOldest(128))
    private let queue = DispatchQueue(label:"habla.movie.pcm",qos:.userInitiated)
    private var stream: SCStream?
    @MainActor private var stopped = false

    @MainActor func start(pid:pid_t) async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
        } catch {
            throw Problem("Нет доступа к звуку приложения. Проверь «Системные настройки → Конфиденциальность и безопасность → Запись экрана и системного звука». " + error.localizedDescription)
        }
        guard !stopped else { throw CancellationError() }
        guard let app = content.applications.first(where:{ $0.processID == pid }),
              let display = content.displays.first else {
            throw Problem("Окно плеера недоступно. Открой видео и выбери приложение заново.")
        }
        let filter = SCContentFilter(display:display,including:[app],exceptingWindows:[])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.captureMicrophone = false
        config.channelCount = 1
        config.sampleRate = 48000
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value:1,timescale:1)
        config.showsCursor = false
        let source = SCStream(filter:filter,configuration:config,delegate:self)
        try source.addStreamOutput(self,type:.audio,sampleHandlerQueue:queue)
        stream = source
        try await source.startCapture()
        if stopped {
            try? await source.stopCapture()
            throw CancellationError()
        }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        channel.continuation.finish(throwing:Problem("Захват остановлен. " + error.localizedDescription))
    }
    static func copyPCM(_ sample: CMSampleBuffer) throws -> AVAudioPCMBuffer {
        guard sample.isValid, sample.dataReadiness == .ready, sample.numSamples > 0,
              let desc = sample.formatDescription, var asbd = desc.audioStreamBasicDescription,
              let format = AVAudioFormat(streamDescription:&asbd),
              let pcm = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(sample.numSamples)) else {
            throw Problem("Не удалось прочитать звук плеера.")
        }
        pcm.frameLength = pcm.frameCapacity
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(sample,at:0,frameCount:Int32(sample.numSamples),into:pcm.mutableAudioBufferList)
        guard status == noErr else { throw Problem("Ошибка копирования звука плеера (\(status)).") }
        return pcm
    }
    func stream(_ stream:SCStream,didOutputSampleBuffer sample:CMSampleBuffer,of type:SCStreamOutputType) {
        guard type == .audio, sample.isValid, sample.numSamples > 0 else { return }
        do {
            let pcm = try Self.copyPCM(sample)
            if case .dropped = channel.continuation.yield(AnalyzerInput(buffer:pcm)) {
                channel.continuation.finish(throwing:Problem("Распознавание отстаёт от видео. Перезапусти субтитры."))
            }
        } catch { channel.continuation.finish(throwing:error) }
    }
    func stop() {
        channel.continuation.finish()
        Task { @MainActor in
            self.stopped = true
            let source = self.stream
            self.stream = nil
            try? await source?.stopCapture()
        }
    }
}
#endif
