import Foundation

// Microbenchmark independent of capture, SwiftUI rendering and translation.
@main struct PresentationCost {
    static func measure(_ name:String, samples:Int = 40, batch:Int = 25, _ work:(Int)->Int) {
        var checks = 0, times = [Double]()
        for pass in 0...samples {
            let start = ProcessInfo.processInfo.systemUptime
            for i in 0..<batch { checks &+= work(i+pass) }
            let elapsed = ProcessInfo.processInfo.systemUptime-start
            if pass > 0 { times.append(elapsed*1_000_000/Double(batch)) }
        }
        times.sort()
        print(name,"us/step p50",String(format:"%.1f",times[(samples-1)/2]),"p95",String(format:"%.1f",times[Int(ceil(Double(samples)*0.95))-1]),"checksum",checks)
    }
    static func main() throws {
        let phrases = ["Me di cuenta de que tenías razón.", "¿Podés hablar un poco más despacio?",
                       "No tengo hambre pero tengo mucha sed.", "Mañana vamos a tomar un café.",
                       "¿Vos tenés tiempo para tomar un café mañana?",
                       "¿Me podés ayudar a encontrar la estación de trenes?"]
        let glossary = Glossary(try DictionaryES(directory:URL(fileURLWithPath:"Data")),[])
        for length in [0,500,5000,20000] {
            let confirmed = (0..<length).map { phrases[$0 % phrases.count] }
            measure("rows=\(length)") { i in
                let rows = ReadingLine.rows(confirmed,phrases[i%phrases.count])
                return (rows.last?.id ?? 0) + rows.suffix(8).reduce(0) { $0 + $1.text.utf8.count }
            }
        }
        measure("local groups",batch:100) { i in
            glossary.blocks(phrases[i%phrases.count],adaptive:false).reduce(0) { $0 + $1.words.count + ($1.hint?.utf8.count ?? 0) }
        }
        measure("presentation",batch:100) { i in
            let phrase = phrases[i%phrases.count]
            let request = SubtitleRequest(text:phrase,partial:true,enabled:true)
            var buffer = TranslationBuffer()
            buffer.accept("Я понял, что ты был прав.",for:request)
            let result = glossary.presentation(request,output:buffer,inline:true,adaptive:false)
            return result.hints.count + (result.full?.utf8.count ?? 0)
        }
    }
}
