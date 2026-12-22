import AVFoundation
import Speech
import Foundation
@main enum VoiceCheck {
    @MainActor static func main() async throws {
        let out = URL(fileURLWithPath:ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r")
        let folder = out.appendingPathComponent("voice-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let s=Session(history:folder.appendingPathComponent("History.v2.json"))
        let model=try VoiceEncoder(s.modelURL)
        func sample(_ i:Int)throws->[Float]{
            let f=try AVAudioFile(forReading:URL(fileURLWithPath:".build/reading/\(i).wav"))
            let b=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:AVAudioFrameCount(f.length))!
            try f.read(into:b)
            let x=try Converter(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!).convert(b)
            let a=Array(UnsafeBufferPointer(start:x.floatChannelData![0],count:Int(x.frameLength)))
            try a.withUnsafeBytes{try Data($0).write(to:out.appendingPathComponent("\(i).pcm"))}
            return a
        }
        let vectors=try (0..<14).map{try model.encode(sample($0))!}
        let trainingIDs=[1,4,5], controlIDs=[8,11], rejectionIDs=[0,2]
        let reserved=trainingIDs+controlIDs+rejectionIDs
        precondition(Set(reserved).count==reserved.count)
        let probes=vectors.indices.filter{!reserved.contains($0)}
        precondition(probes==[3,6,7,9,10,12,13])
        let enrollment=try trainingIDs.map{i in
            let a=try sample(i)
            return try Enrollment.vector(a+a,url:s.modelURL)
        }
        precondition((try? Enrollment.center([vectors[0],vectors[1],vectors[2]]))==nil)
        precondition((try? Enrollment.vector(Array(repeating:0,count:80000),url:s.modelURL))==nil)
        let training=(0..<10).map{enrollment[$0%3]}
        let controls=controlIDs.map{vectors[$0]}
        precondition((try? Enrollment.combine(training,check:[vectors[rejectionIDs[0]],controls[1]]))==nil)
        precondition((try? Enrollment.combine(training,check:[]))==nil)
        precondition((try? Enrollment.combine((0..<58).map{enrollment[$0%3]},check:controls)) != nil)
        try s.installOwner(training,check:controls)
        let before=s.owner
        do {try s.installOwner(training,check:rejectionIDs.map{vectors[$0]});fatalError()} catch {}
        precondition(s.owner==before)
        print("PASS 1/5 min, independent controls, failed replacement keeps profile")
        let saved=s.owner!
        s.owner=nil;s.loadOwner();precondition(dot(saved,s.owner!)>0.999)
        var clusters=VoiceClusters(owner:s.owner!)
        // Tools/reading/build.py speakers 2 and 0 appear in that order. Speaker 1 owns the profile.
        let expected=[1,2,1,2,1,0,1]
        let tags=probes.map{clusters.identify(vectors[$0])}
        let falseOwners=zip(expected,tags).filter{$0.0 != 0 && $0.1 == 0}.count
        print("Held-out IDs",probes,"labels",tags,"false owner",falseOwners,"of 6 guest utterances")
        // Keep ground truth separate from the two known abstentions. Never allow a wrong speaker.
        let missed=probes.indices.filter{tags[$0] != expected[$0]}
        print("Unresolved IDs",missed.map{probes[$0]},"correct",tags.count-missed.count,"of",tags.count)
        precondition(missed.allSatisfy{tags[$0] == -1 && [6,9].contains(probes[$0])})
        precondition(model.encode([0])==nil)

        // No sample: voices are split first, one tap names the owner.
        var fresh=VoiceClusters(owner:nil)
        let first=probes.map{fresh.label(vectors[$0])}
        precondition(!first.contains(0) && Set(first.filter{$0>0}).count>=2 && !fresh.claim(5))
        let guest=first[0]
        precondition(fresh.claim(guest) && !fresh.claim(guest))
        let again=probes.map{fresh.label(vectors[$0])}
        for (a,b) in zip(first,again) where a>0 && b>=0 {precondition(b==(a==guest ? 0 : a))}
        precondition(again.contains(0) && again.contains{$0>0})
        print("PASS voices without a sample",first,"after one tap",again)

        // Consent and corrections: a voice is numbers, no model needed.
        func axis(_ i:Int)->[Float]{(0..<256).map{$0==i ? 1 : 0}}
        var pair=VoiceClusters(owner:nil)
        for i in 0..<3 {precondition(pair.label(axis(0),row:i)==1 && pair.label(axis(1),row:10+i)==2)}
        precondition(pair.claim(1) && pair.said==3 && pair.claim(2) && pair.said==3 && dot(pair.owner!,axis(1))>0.99 && !pair.claim(6))
        pair.deny(10);precondition(pair.said==2 && pair.owner != nil)
        pair.deny(11);pair.deny(12);precondition(pair.owner==nil)
        let mix=zip(axis(0),axis(1)).map{0.6*$0+0.8*$1}
        var clean=VoiceClusters(owner:nil);_ = clean.label(axis(1),row:0);for i in 1...3 {_ = clean.label(mix,row:i)}
        clean.deny(0);precondition(clean.claim(1) && abs(clean.owner![0]-0.6)<0.001)
        func at(_ x:Float,_ i:Int)->[Float]{var v=axis(0).map{$0*x};v[i]=sqrt(1-x*x);return v}
        precondition(!pair.oneVoice((axis(0),axis(1))) && pair.oneVoice(nil))
        precondition(!clean.oneVoice((at(0.1,7),axis(3))) && VoiceClusters(owner:axis(0)).oneVoice((at(0.5,5),at(0.35,6))))
        var kept=VoiceClusters(owner:axis(0));_ = kept.label(axis(0),row:1);kept.deny(1);precondition(kept.owner==axis(0))
        var talk=Conversation(backend:.tiny,locale:"es",lines:["Hola.","Buenas.","Gracias."])
        talk.attribution=[0:1,1:1,2:-1]
        s.archive.chats=[talk];s.backend = .tiny;s.owner=nil;s.voiceMatching=true;s.startVoices()
        let live=s.voiceQueue!
        _ = live.book.label(VoiceSample(v:axis(0)),row:0)
        live.chat=UUID()
        precondition(!s.nameVoice(talk.id,0..<1,mine:true) && live.book.mine==nil,"another conversation keeps its own numbers")
        live.chat=talk.id;s.archive.chats[0].attribution=[0:1,1:1,2:-1];s.archive.chats[0].named=[]
        _ = s.nameVoice(talk.id,2..<3,mine:false)
        _ = s.nameVoice(talk.id,0..<1,mine:false)
        precondition(s.nameVoice(talk.id,1..<2,mine:true) && s.archive.chats[0].attribution==[0:1,1:0,2:6])
        live.remember=true;live.book.deny(0)
        s.voiceQueue?.cancel();s.voiceQueue=nil;s.owner=saved
        print("PASS consent for one voice, corrections, numbers of another conversation")

        // Hold the main actor until the two queued results race a manual correction.
        var pending=Conversation(backend:.tiny,locale:"es",lines:["Hola.","Buenas.","Gracias."])
        pending.attribution=[0:0,1:-2,2:-2]
        s.current=pending.id;s.backend = .tiny;s.archive.chats=[pending];s.voiceMatching=true;s.startVoices()
        let queue=s.voiceQueue!
        let delayed=try sample(12)
        for i in [1,2] {
            let job=VoiceWork(chat:pending.id,index:i,samples:delayed)
            guard case .enqueued = queue.pipe.continuation.yield(job) else{fatalError("Queue unavailable")}
        }
        for i in [0,1] {
            s.archive.chats[0].mark(i,speaker:.unknown,spoken:"",lesson:nil)
            precondition(s.archive.chats[0].attribution?[i] == -1)
        }
        await queue.drain()
        let corrected=s.archive.chats[0]
        precondition(corrected.attribution == [0:-1,1:-1,2:0])
        precondition(corrected.review(0)==nil && corrected.review(1)==nil)
        print("PASS explicit unknown overrides old owner and late voice result")
        // three.wav reuses training clips 1 and 4. Only check pipeline behavior here.
        let chat=Conversation(backend:.tiny,locale:"es")
        s.current=chat.id;s.backend = .tiny;s.archive.chats=[chat];s.startVoices()
        let input=Audio.makeStream()
        let f=try AVAudioFile(forReading:out.appendingPathComponent("mix/.build/voices/three.wav"))
        while f.framePosition<f.length{
            let b=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:640)!
            try f.read(into:b)
            input.continuation.yield(AnalyzerInput(buffer:b))
        }
        input.continuation.finish()
        try await recognize(.tiny,locale:"es",directory:URL(fileURLWithPath:"Data"),audio:input.stream,voices:true){ event in
            await MainActor.run{
                guard let confirmed=s.transcript.accept(event) else{return}
                let n=s.archive.chats[0].captions.count
                s.archive.chats[0].append(confirmed)
                s.tagRows(0,from:n,event:event)
            }
        }
        await s.voiceQueue?.drain()
        let c=s.archive.chats[0],guess=c.attribution ?? [:]
        print("Integration with repeated clips, excluded from held-out count",c.captions.count,guess.sorted{$0.key<$1.key})
        precondition((0..<4).map{guess[$0] ?? -1} == [0,1,2,2] && c.reviews==nil)
        let bytes=try JSONEncoder().encode(c)
        let history=try JSONDecoder().decode(Conversation.self,from:bytes)
        precondition(history.attribution==guess && history.reviews==nil)
        try s.eraseOwner()
        precondition(s.owner==nil && !FileManager.default.fileExists(atPath:s.voiceFile.path))
        if ProcessInfo.processInfo.environment["HABLA_STRICT_VOICE"]=="1" {precondition(tags==expected)}
        print("PASS TinyASR → voice queue → labels, no auto-grading, profile deleted")
    }
}
