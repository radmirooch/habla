import Foundation
import Translation

// Runs without an application, microphone, history or downloads. The speech
// updates are fixed, only the locally installed translator is being timed.
@main struct LocalTranslation {
    static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    static func stats(_ sample:[Double]) -> String {
        let sorted = sample.sorted()
        guard !sorted.isEmpty else { return "n=0" }
        func ms(_ p:Double) -> Int { Int((1000*sorted[Int(ceil(p*Double(sorted.count)))-1]).rounded()) }
        return "n=\(sorted.count) p50=\(ms(0.5))ms p95=\(ms(0.95))ms"
    }
    @MainActor static func main() async throws {
        let es = Locale.Language(identifier:"es")
        let ru = Locale.Language(identifier:"ru")
        guard await LanguageAvailability().status(from:es,to:ru) == .installed else {
            throw Problem("Local ES → RU translation is unavailable")
        }
        let translator = TranslationSession(installedSource:es,target:ru)
        let glossary = Glossary(try DictionaryES(directory:URL(fileURLWithPath:"Data")),[])
        let repeats = Int(CommandLine.arguments.dropFirst().first ?? "1") ?? 1
        let phrases = [
            "¿Vos tenés tiempo para tomar un café mañana?",
            "Me di cuenta de que tenías razón.",
            "Nos encontramos en la estación de trenes.",
            "¿Podés hablar un poco más despacio?",
            "No estoy de acuerdo con lo que acabás de decir.",
            "No tengo hambre pero tengo mucha sed.",
            "¿Me podés ayudar a encontrar la estación de trenes?",
            "Tengo que salir de casa temprano mañana."
        ]
        _ = try await translator.translate("Hola.")
        for interval in [260,95] {
            var first = [Double](), drafts = [Double](), finals = [Double]()
            var calls = 0, updates = 0, blank = 0, missed = 0, stale = 0
            for n in 0..<(phrases.count*repeats) {
                let pump = TranslationPump()
                var buffer = TranslationBuffer()
                let words = phrases[n%phrases.count].split(separator:" ")
                var issued = [String:Double]()
                var gotDraft = false, done = false
                let start = now()
                for step in 1...words.count {
                    let line = words.prefix(step).joined(separator:" ")
                    let request = SubtitleRequest(text:line,partial:step<words.count,enabled:true)
                    let shown = glossary.presentation(request,output:buffer,inline:true,adaptive:false)
                    if !buffer.value.isEmpty && shown.full == nil && shown.hints.isEmpty { blank += 1 }
                    updates += 1
                    issued[line] = now()
                    pump.submit(request,scope:String(n),translate:{ input in
                        calls += 1
                        return try await translator.translate(input).targetText
                    }) { posted,answer in
                        guard let answer, !answer.isEmpty, let stamp = issued[posted.text] else { return }
                        if done { stale += 1 }
                        buffer.accept(answer,for:posted)
                        if posted.partial {
                            drafts.append(now()-stamp)
                            if !gotDraft { first.append(now()-start); gotDraft = true }
                        } else { done = true; finals.append(now()-stamp) }
                    }
                    if request.partial { try await Task.sleep(for:.milliseconds(interval)) }
                }
                for _ in 0..<200 where !done { try await Task.sleep(for:.milliseconds(10)) }
                if !gotDraft { missed += 1 }
                guard done,buffer.source == phrases[n%phrases.count] else { throw Problem("Missing final translation") }
                if n < phrases.count && interval == 260 {
                    let request = SubtitleRequest(text:buffer.source,partial:false,enabled:true)
                    let labels = glossary.presentation(request,output:buffer,inline:true,adaptive:false)
                    print(buffer.source,"→",labels.full ?? labels.hints.compactMap(\.hint).joined(separator:" | "))
                }
                pump.stop()
            }
            print("interval",interval,"events",updates,"calls",calls,"blank",blank,"missing first",missed,"after final",stale)
            print("first",stats(first),"draft",stats(drafts),"final",stats(finals))
            fflush(stdout)
        }
    }
}
