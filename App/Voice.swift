#if VOICE_ENGINE
import Foundation
import Voices
import AVFoundation

final class VoiceEncoder {
    let pointer:OpaquePointer
    init(_ url:URL) throws {
        guard FileManager.default.fileExists(atPath:url.path) else {throw Problem("Нет модели голоса")}
        let result=url.path.withCString { path in
            "cpu".withCString { cpu in
                var config=SherpaOnnxSpeakerEmbeddingExtractorConfig(model:path,num_threads:1,debug:0,provider:cpu)
                return SherpaOnnxCreateSpeakerEmbeddingExtractor(&config)
            }
        }
        guard let result else { throw Problem("Модель голоса не загрузилась") }
        pointer=result
    }
    deinit { SherpaOnnxDestroySpeakerEmbeddingExtractor(pointer) }
    func encode(_ pcm:[Float])->[Float]? {
        guard pcm.count>=12800, let stream=SherpaOnnxSpeakerEmbeddingExtractorCreateStream(pointer) else {return nil}
        defer {SherpaOnnxDestroyOnlineStream(stream)}
        pcm.withUnsafeBufferPointer { SherpaOnnxOnlineStreamAcceptWaveform(stream,16000,$0.baseAddress,Int32($0.count)) }
        SherpaOnnxOnlineStreamInputFinished(stream)
        guard SherpaOnnxSpeakerEmbeddingExtractorIsReady(pointer,stream) != 0,
              let p=SherpaOnnxSpeakerEmbeddingExtractorComputeEmbedding(pointer,stream) else {return nil}
        defer {SherpaOnnxSpeakerEmbeddingExtractorDestroyEmbedding(p)}
        return unit(Array(UnsafeBufferPointer(start:p,count:Int(SherpaOnnxSpeakerEmbeddingExtractorDim(pointer)))))
    }
}
func unit(_ v:[Float])->[Float]? {
    let n=sqrt(v.reduce(Float(0)){$0+$1*$1})
    guard n.isFinite,n>0 else {return nil}
    return v.map{$0/n}
}
func dot(_ a:[Float],_ b:[Float])->Float {zip(a,b).reduce(0){$0+$1.0*$1.1}}
#endif

#if VOICE_ENGINE
// Speech is transient. Only a normalized owner vector can be saved to disk.
struct VoiceWindow {
    var chunks=[(Int,[Float])]()
    var total=0
    mutating func push(_ pcm:AVAudioPCMBuffer) {
        let n=Int(pcm.frameLength)
        chunks.append((total,Array(UnsafeBufferPointer(start:pcm.floatChannelData![0],count:n))))
        total+=n
        while let c=chunks.first,c.0+c.1.count<=total-16000*10 {chunks.removeFirst()}
    }
    func slice(_ start:Double,_ end:Double)->[Float] {
        guard start.isFinite,end.isFinite,start>=0,end>start,end<=Double(total)/16000+0.35 else{return []}
        let a=max(0,Int(start*16000)-480),b=min(total,Int(end*16000)+640)
        guard a >= (chunks.first?.0 ?? total), b-a>=12800,b-a<=96000 else{return []}
        var out=[Float]()
        for (i,c) in chunks where i<b && i+c.count>a {out.append(contentsOf:c[max(0,a-i)..<min(b-i,c.count)])}
        return out
    }
}
struct VoiceClusters {
    var owner:[Float]
    var guests=[[Float]]()
    mutating func identify(_ v:[Float])->Int {
        let mine=dot(owner,v)
        let scores=guests.map{dot($0,v)}
        let top=scores.max() ?? -1
        if mine>=0.54 && mine>top+0.09{return 0}
        if top>=0.49,top>mine+0.09,let i=scores.firstIndex(of:top),
           scores.filter({$0>top-0.08}).count==1{return i+1}
        guard mine<0.36,top<0.35,guests.count<5 else{return -1}
        guests.append(v)
        return guests.count
    }
}
struct VoiceWork:Sendable {
    let chat:UUID
    let index:Int
    let samples:[Float]
}
final class VoiceQueue {
    let pipe=AsyncStream<VoiceWork>.makeStream(bufferingPolicy:.bufferingOldest(3))
    private var worker:Task<Void,Never>?
    func drain()async{finish();await worker?.value}
    init(owner:[Float],url:URL,report:@escaping @MainActor @Sendable(VoiceWork,Int)->Void) {
        let stream=pipe.stream
        worker=Task.detached(priority:.utility) {
            let encoder=try? VoiceEncoder(url)
            var clusters=VoiceClusters(owner:owner)
            for await job in stream {
                guard !Task.isCancelled else {break}
                var role = -1
                if let encoder,let v=encoder.encode(job.samples) {
                    let n=job.samples.count
                    // Reject an obvious change of voice within a single long turn.
                    if n>=40000 {
                        let part=min(30000,n/2)
                        if let a=encoder.encode(Array(job.samples.prefix(part))),
                           let b=encoder.encode(Array(job.samples.suffix(part))), dot(a,b)>0.35 { role=clusters.identify(v) }
                    }else{role=clusters.identify(v)}
                }
                if !Task.isCancelled {await report(job,role)}
            }
        }
    }
    func finish(){pipe.continuation.finish()}
    func cancel(){finish();worker?.cancel()}
}

enum Enrollment {
    // plan:start
    static let prompts = [
    "Hola, buenos días. Hoy quiero practicar mi español. Tengo unos minutos libres y me gustaría hablar de mi día.",
    "¿Tenés tiempo para tomar un café? ¿Dónde nos encontramos? ¿Te parece bien a las seis o preferís un poco más tarde?",
    "¡Qué buena noticia! No lo puedo creer. Hace mucho que quería ir a ese concierto con todos mis amigos.",
    "Ayer salí temprano de casa, crucé la plaza y tomé el colectivo. Cuando llegué al trabajo todavía no había nadie.",
    "Расскажи по-испански, что ты обычно делаешь утром. Говори в своём темпе все десять секунд.",
    "Расскажи по-испански что видно из окна. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «о любимом блюде». Говори естественно десять секунд.",
    "Расскажи по-испански как прошёл вчерашний день. Говори естественно десять секунд.",
    "Расскажи по-испански о планах на выходные. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как пройти до метро». Говори естественно десять секунд.",
    "Расскажи по-испански о любимом месте в городе. Говори естественно десять секунд.",
    "Расскажи по-испански каким был последний отпуск. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «о фильме, который понравился». Говори естественно десять секунд.",
    "Расскажи по-испански что купишь в магазине. Говори естественно десять секунд.",
    "Расскажи по-испански чем займёшься вечером. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как готовишь завтрак». Говори естественно десять секунд.",
    "Расскажи по-испански какую музыку любишь. Говори естественно десять секунд.",
    "Расскажи по-испански что сейчас на столе. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «какая сегодня погода». Говори естественно десять секунд.",
    "Расскажи по-испански о своём увлечении. Говори естественно десять секунд.",
    "Расскажи по-испански как ты учишь испанский. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «что обычно заказываешь в кафе». Говори естественно десять секунд.",
    "Расскажи по-испански о поездке мечты. Говори естественно десять секунд.",
    "Расскажи по-испански о смешном случае. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как прошла неделя». Говори естественно десять секунд.",
    "Расскажи по-испански что возьмёшь в дорогу. Говори естественно десять секунд.",
    "Расскажи по-испански о любимой книге. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «каким будет твой идеальный день». Говори естественно десять секунд.",
    "Расскажи по-испански что хочешь попробовать впервые. Говори естественно десять секунд."
]
    static let control = "Esta tarde voy a caminar por la costa. Si hace buen tiempo, me quedo a ver el atardecer y vuelvo a casa en bicicleta."
    static let rounds = [
    6,
    30
]
    // plan:end
    static func validated(_ samples:[Float],url:URL) throws -> [[Float]] {
        guard samples.count>=160000 else {throw Problem("Звук прервался. Повтори шаг.")}
        return try [0,80000].map{try vector(Array(samples[$0..<$0+80000]),url:url)}
    }
    static func vector(_ samples:[Float],url:URL) throws ->[Float] {
        guard samples.allSatisfy({$0.isFinite}),samples.filter({abs($0)>=0.995}).count<samples.count/100 else {throw Problem("Звук искажён. Отодвинь микрофон.")}
        var speech=0
        for a in stride(from:0,to:samples.count-319,by:320){
            if samples[a..<a+320].reduce(Float(0),{$0+$1*$1})>0.008 {speech+=1}
        }
        guard speech>=65,let v=try VoiceEncoder(url).encode(samples) else {throw Problem("Мало слышимой речи. Повтори фразу ближе к микрофону.")}
        return v
    }
    static func center(_ vs:[[Float]]) throws -> [Float] {
        guard let first=vs.first,vs.allSatisfy({$0.count==256 && abs(dot($0,$0)-1)<0.001}),
              let center=unit(vs.reduce([Float](repeating:0,count:256)){zip($0,$1).map(+)}),
              vs.allSatisfy({dot(center,$0)>=0.48 && dot(first,$0)>0.38})
        else {throw Problem("Образцы отличаются. Убедись, что говоришь только ты. Повтори шаг.")}
        return center
    }
    static func combine(_ vs:[[Float]],check:[[Float]])throws->[Float] {
        guard rounds.contains(vs.count/2+1),vs.count%2==0,check.count==2 else{throw Problem("Пройди знакомство целиком.")}
        let profile=try center(vs)
        guard check.allSatisfy({$0.count==256 && abs(dot($0,$0)-1)<0.001 && dot(profile,$0)>=0.54})
        else {throw Problem("Голос не совпал в обеих половинах проверки. Повтори контрольную фразу. Профиль не изменён.")}
        return profile
    }
}
extension Session {
    var modelURL:URL {
        #if TEST_VOICE
        return URL(fileURLWithPath:".build/voices/voice.onnx")
        #else
        return directory.appendingPathComponent("voice.onnx")
        #endif
    }
    var voiceFile:URL {historyURL.deletingLastPathComponent().appendingPathComponent("owner-v1.json")}
    func loadOwner(){
        guard FileManager.default.fileExists(atPath:voiceFile.path) else{return}
        guard let data=try? Data(contentsOf:voiceFile),let v=try? JSONDecoder().decode([Float].self,from:data),
              v.count==256,let u=unit(v) else {message="Не удалось открыть голосовой профиль";return}
        owner=u
    }
    func installOwner(_ vs:[[Float]],check:[[Float]])throws {
        let v=try Enrollment.combine(vs,check:check)
        let data=try JSONEncoder().encode(v)
        try data.write(to:voiceFile,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:voiceFile.path)
        owner=v;voiceStudy=true;voiceMatching=true
    }
    func eraseOwner() throws {
        voiceQueue?.cancel();voiceQueue=nil
        if FileManager.default.fileExists(atPath:voiceFile.path){try FileManager.default.removeItem(at:voiceFile)}
        owner=nil;voiceMatching=false;voiceStudy=false
    }
    func startVoices() {
        voiceQueue?.finish();voiceQueue=nil
        guard voiceStudy,voiceMatching,backend == .tiny,!fromPlayer,let owner else{return}
        voiceQueue=VoiceQueue(owner:owner,url:modelURL){[weak self] work,role in
            guard let self, self.owner != nil,let i=self.archive.chats.firstIndex(where:{$0.id==work.chat}),
                  self.archive.chats[i].review(work.index)==nil,
                  self.archive.chats[i].attribution?[work.index] == -2 else{return}
            self.archive.chats[i].attribution?[work.index]=role
            self.save()
        }
    }
    func tagRows(_ i:Int,from start:Int,event:Update){
        guard let voiceQueue,let words=event.tinyWords,let window=event.window else{return}
        let id=archive.chats[i].id
        var cursor=words.count
        var jobs=[VoiceWork]()
        for j in (start..<archive.chats[i].captions.count).reversed(){
            let n=archive.chats[i].captions[j].split(whereSeparator:{$0.isWhitespace}).count
            let hi=cursor;cursor-=n
            var result = -1
            if cursor>=0,hi>cursor {
                let audio=window.slice(words[cursor].start,words[hi-1].end)
                if !audio.isEmpty {jobs.append(VoiceWork(chat:id,index:j,samples:audio));result = -2}
            }
            if archive.chats[i].attribution==nil {archive.chats[i].attribution=[:]}
            archive.chats[i].attribution?[j]=result
        }
        for job in jobs.reversed(){
            if case .enqueued = voiceQueue.pipe.continuation.yield(job) {continue}
            archive.chats[i].attribution?[job.index] = -1
        }
    }
}
#endif
