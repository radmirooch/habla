import Foundation

// Reproducible input timing and simulated translation work. This measures
// scheduling under load, not Apple's model or the delay to a rendered frame.
@main struct Pacing {
    static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
    static func summary(_ items:[Double]) -> String {
        let sorted = items.sorted()
        guard !sorted.isEmpty else { return "n=0" }
        func ms(_ quantile:Double) -> Int {
            Int((1000*sorted[Int(ceil(quantile*Double(sorted.count)))-1]).rounded())
        }
        return "n=\(sorted.count) p50=\(ms(0.5))ms p95=\(ms(0.95))ms"
    }

    @MainActor static func main() async throws {
        let repeats = Int(CommandLine.arguments.dropFirst().first ?? "2") ?? 2
        let dict = try DictionaryES(directory:URL(fileURLWithPath:"Data"))
        let glossary = Glossary(dict,[])
        let phrases = ["¿Vos tenés tiempo para tomar un café mañana?",
                       "Nos encontramos en la estación de trenes esta mañana.",
                       "Me di cuenta de que tenías razón.",
                       "No estoy de acuerdo con lo que acabás de decir."]
        for (interval,work) in [(210,45),(85,160),(140,275)] {
            var waits = [Double](), first = [Double](), final = [Double]()
            var calls = 0, sent = 0, missing = 0, lost = 0, drafts = 0
            for turn in 0..<(phrases.count*repeats) {
                let pump = TranslationPump()
                let words = phrases[turn%phrases.count].split(separator:" ")
                var timestamps = [String:Double]()
                var buffer = TranslationBuffer()
                var received = false
                var finished = false
                let start = now()
                for i in 1...words.count {
                    let text = words.prefix(i).joined(separator:" ")
                    let request = SubtitleRequest(text:text,partial:i < words.count,enabled:true)
                    let before = glossary.presentation(request,output:buffer,inline:true,adaptive:false)
                    if !buffer.value.isEmpty && before.full == nil && before.hints.isEmpty { lost += 1 }
                    timestamps[text] = now()
                    sent += 1
                    pump.submit(request,scope:String(turn),translate:{ _ in
                        calls += 1
                        try await Task.sleep(for:.milliseconds(work))
                        // No matching anchor. The caption must use the full sentence track.
                        return "Тестовый перевод"
                    }) { posted,value in
                        guard let value, let issued = timestamps[posted.text] else { return }
                        buffer.accept(value,for:posted)
                        if posted.partial {
                            drafts += 1
                            waits.append(now()-issued)
                            if !received { first.append(now()-start); received = true }
                        } else {
                            finished = true
                            final.append(now()-issued)
                        }
                    }
                    if request.partial { try await Task.sleep(for:.milliseconds(interval)) }
                }
                try await Task.sleep(for:.milliseconds(work+110))
                if !received { missing += 1 }
                precondition(finished && buffer.source == phrases[turn%phrases.count])
                pump.stop()
            }
            print("interval",interval,"cost",work,"events",sent,"calls",calls,"drafts",drafts,"no draft",missing,"empty after answer",lost)
            print("first",summary(first),"published drafts",summary(waits),"final",summary(final))
            fflush(stdout)
        }
    }
}
