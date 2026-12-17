import AVFoundation

// Offline regression fixture. Reuse a synthetic utterance with silence in one
// continuous TinyASR session. No access to the microphone or the user's store.
@main struct Endurance {
    static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    static func summary(_ samples:[Double]) -> String {
        let x = samples.sorted()
        guard !x.isEmpty else { return "n=0" }
        func percentile(_ p:Double) -> Int { Int((1000*x[Int(ceil(Double(x.count)*p))-1]).rounded()) }
        return "n=\(x.count) median=\(percentile(0.5))ms p95=\(percentile(0.95))ms"
    }
    static func main() throws {
        let count = Int(CommandLine.arguments.dropFirst().first ?? "5") ?? 5
        guard (1...600).contains(count) else { throw Problem("Expected 1...600 cycles") }
        let file = try AVAudioFile(forReading:URL(fileURLWithPath:".build/sample.aiff"))
        let raw = AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:AVAudioFrameCount(file.length))!
        try file.read(into:raw)
        let format = AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!
        let speech = try Converter(format).convert(raw)
        let total = 96000
        guard speech.frameLength < total - 16000 else { throw Problem("Use the short synthetic fixture") }
        let chunk = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:640)!
        chunk.frameLength = 640
        let engine = try Tiny(directory:URL(fileURLWithPath:"Data"))
        var transcript = Transcript()
        var first = [Double](), slow = [Double](), final = [Double]()
        var hits = 0, commits = 0, changes = 0, missed = 0
        let start = now()
        print("start",Date(),"cycles",count,"sample frames",speech.frameLength)
        fflush(stdout)
        for cycle in 0..<count {
            let origin = start + Double(cycle)*6
            var appeared = false, confirmed = false, late:Double = 0
            var previous = ""
            for offset in stride(from:0,to:total,by:640) {
                let due = origin + Double(offset+640)/16000
                let length = max(0,min(640,Int(speech.frameLength)-offset))
                let dest = chunk.floatChannelData![0]
                if length > 0 { dest.update(from:speech.floatChannelData![0]+offset,count:length) }
                if length < 640 { (dest+length).update(repeating:0,count:640-length) }
                let pause = due - now()
                if pause > 0 { Thread.sleep(forTimeInterval:pause) }
                for event in try engine.process(chunk) {
                    if let text = transcript.accept(event) {
                        commits += 1
                        if text.contains("tenías razón") { hits += 1 }
                        if !confirmed { final.append(now()-origin-Double(speech.frameLength)/16000); confirmed = true }
                    }
                    let visible = CaptionSplitter.live(transcript.preview).last ?? ""
                    if !visible.isEmpty && !appeared { first.append(now()-origin); appeared = true }
                    if !previous.isEmpty && !visible.isEmpty && !visible.hasPrefix(previous) { changes += 1 }
                    previous = visible
                }
                late = max(late,now()-due)
            }
            if !appeared || !confirmed { missed += 1 }
            slow.append(late)
            if cycle == 0 || (cycle+1).isMultiple(of:10) || cycle+1 == count {
                var info = rusage()
                getrusage(RUSAGE_SELF,&info)
                print("cycle",cycle+1,"elapsed",Int(now()-start),"commits",commits,"hits",hits,"missing cycles",missed,"non-prefix updates",changes,"peak MiB",info.ru_maxrss/1048576)
                print("first",summary(first),"first commit vs end",summary(final),"max processing lag per cycle",summary(slow))
                fflush(stdout)
            }
        }
        let tail = try engine.process(nil).filter { $0.final }
        print("finish",Date(),"trailing commits",tail.count)
        guard commits > 0 && hits > 0 && !first.isEmpty else { throw Problem("No recognized sample") }
    }
}
