#if TEST_VOICE
import AppKit
import SwiftUI
@main struct VoicePanel {
    @MainActor static func main() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let s=Session(history:nil,resources:URL(fileURLWithPath:"Data"))
        let sub=Subtitles()
        func show<V:View>(_ content:V,_ name:String,_ w:CGFloat,_ h:CGFloat) async throws {
            let root=NSHostingView(rootView:content.environmentObject(s).environmentObject(sub).frame(width:w,height:h).background(paper))
            let win=NSWindow(contentRect:NSRect(x:0,y:0,width:w,height:h),styleMask:.borderless,backing:.buffered,defer:false)
            win.contentView=root
            win.orderBack(nil)
            try await Task.sleep(for:.milliseconds(600))
            let rep=root.bitmapImageRepForCachingDisplay(in:root.bounds)!
            root.cacheDisplay(in:root.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:(ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r")+"/"+name+".png"))
            win.orderOut(nil)
        }
        var chat=Conversation(backend:.tiny,locale:"es",lines:["¿Vamos a tomar un café?","Sí, tengo un rato.","¿Dónde nos encontramos?","Aquí mismo."])
        chat.attribution=[0:1,1:0,2:2,3:-1]
        s.archive.chats=[chat]
        try await show(VoiceSetup(),"setup",520,420)
        try await show(Feed(chat:chat),"dialog",660,575)
        s.voiceMatching=true;s.current=chat.id;s.startVoices()
        try await show(Feed(chat:chat,live:true),"dialog-live",660,575)
        s.voiceQueue?.cancel();s.voiceQueue=nil
        let measure=PageMeasure(width:490,font:30,bilingual:true)
        let blocks=s.glossary.blocks(chat.lines.joined(separator:" "),adaptive:false,single:false)
        let lines=measure.wrap(blocks,caption:0)
        precondition(lines.count>1 && lines.allSatisfy{$0.used<=490} && measure.capacity(280)>measure.capacity(130))
        try await show(MoviePages(sources:chat.lines,first:0,glossary:s.glossary,measure:measure,height:310,single:false,paused:true).background(Color.black),"pages",490,310)
        let cinema=Cinema()
        cinema.connect(s)
        cinema.runningDemo=true
        cinema.sampleDraft=true
        cinema.sample="Me di cuenta de que tenías razón."
        cinema.pausedDemo=true
        cinema.font=30
        cinema.bilingual=true
        let overlay=NSHostingView(rootView:FloatingCaptions().environmentObject(cinema).environmentObject(s))
        let screen=NSWindow(contentRect:NSRect(x:40,y:40,width:750,height:195),styleMask:.borderless,backing:.buffered,defer:false)
        screen.contentView=overlay
        screen.orderBack(nil)
        func targets(_ v:NSView)->[MovieWordHit.Target] {
            if let target=v as? MovieWordHit.Target{return [target]}
            return v.subviews.flatMap{targets($0)}
        }
        func snap(_ v:NSView,_ name:String)throws -> Data {
            let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:rep)
            let data=rep.representation(using:.png,properties:[:])!
            try data.write(to:URL(fileURLWithPath:(ProcessInfo.processInfo.environment["HABLA_OUT"] ?? ".build/mac-r")+"/"+name+".png"))
            return data
        }
        var failures=0
        for mode in MovieTranslation.allCases {
            cinema.translation=mode
            try await Task.sleep(for:.milliseconds(350))
            let hits=targets(overlay)
            print(mode.rawValue,hits.count)
            precondition(hits.count==7)
            for target in hits {
                let point=target.convert(CGPoint(x:target.bounds.midX,y:target.bounds.midY),to:overlay.superview)
                if overlay.hitTest(point) !== target {
                    print("MISS",point,target.bounds,overlay.hitTest(point) as Any,overlay.isFlipped,overlay.superview?.isFlipped as Any)
                    failures+=1
                }
            }
            if mode == .pages {
                _ = try snap(overlay,"movie-live")
                let sorted=hits.sorted{ $0.convert(.zero as CGPoint,to:overlay).x < $1.convert(.zero as CGPoint,to:overlay).x }
                sorted[2].pick?()
                try await Task.sleep(for:.milliseconds(250))
                guard let card=cinema.wordPanel?.contentView else {fatalError("No word card")}
                let frozen=try snap(card,"movie-card")
                cinema.sample="Otra frase."
                try await Task.sleep(for:.milliseconds(250))
                let after=try snap(card,"movie-card-after")
                if frozen != after {print("Card changed");failures+=1}
                cinema.dismissWord()
                cinema.sample="Me di cuenta de que tenías razón."
            }
        }
        cinema.stopDemo()
        screen.orderOut(nil)
        precondition(failures==0,"Occluded or unstable cinema controls")
        print("PASS draft hit targets across all cinema modes, stable card")
        print("PASS voice panel, roles and page geometry")
    }
}
#endif
