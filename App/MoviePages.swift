#if os(macOS)
import SwiftUI
import AppKit

// Each source block and its short gloss occupy the same column. A page is
// anchored to a source position, so the addition of a row cannot scroll it.
struct PagePosition:Comparable,Hashable {
    let caption:Int
    let word:Int
    static func < (a:Self,b:Self)->Bool { (a.caption,a.word)<(b.caption,b.word) }
}
struct PageCell {
    let word:Int
    let source:String
    let hint:String
    let width:CGFloat
}
struct PageLine:Identifiable {
    let id:PagePosition
    var cells=[PageCell]()
    var used:CGFloat=0
}
struct PageMeasure {
    let width:CGFloat
    let font:CGFloat
    let bilingual:Bool
    var gap:CGFloat{ceil(font*0.47)}
    var hint:CGFloat{round(font*2/3)}
    var pitch:CGFloat{ceil(font*1.28)+(bilingual ? ceil(hint*1.28)+3 : 0)+7}
    func capacity(_ height:CGFloat)->Int {max(1,Int((height+7)/pitch))}
    func wrap(_ blocks:[Gloss],caption:Int)->[PageLine]{
        var result=[PageLine]()
        let sourceFont=NSFont.systemFont(ofSize:font,weight:.semibold)
        let hintFont=NSFont.systemFont(ofSize:hint,weight:.medium)
        for block in blocks {
            let es=block.words.joined(separator:" ")
            let ru=bilingual ? (block.hint ?? "").components(separatedBy:", ")[0] : ""
            let a=(es as NSString).size(withAttributes:[.font:sourceFont]).width
            let b=(ru as NSString).size(withAttributes:[.font:hintFont]).width
            let w=min(width,ceil(max(a,b))+3)
            if result.isEmpty || result.last!.used+gap+w>width {
                result.append(PageLine(id:PagePosition(caption:caption,word:block.id)))
            }
            let i=result.count-1
            result[i].used += (result[i].cells.isEmpty ? 0 : gap)+w
            result[i].cells.append(PageCell(word:block.id,source:es,hint:ru,width:w))
        }
        return result
    }
}
struct MoviePages:View {
    let sources:[String]
    let first:Int
    let glossary:Glossary
    let measure:PageMeasure
    let height:CGFloat
    let single:Bool
    let paused:Bool
    var pick:(String,Int,Int)->Void = {_,_,_ in}
    @State private var anchor:PagePosition?
    @State private var entered=ProcessInfo.processInfo.systemUptime
    var body:some View {
        let lines=sources.enumerated().flatMap{ i,text in
            measure.wrap(glossary.blocks(text,adaptive:false,single:single || !measure.bilingual),caption:first+i)
        }
        let rows=measure.capacity(height)
        let start=anchor.flatMap{a in lines.lastIndex(where:{$0.id<=a})} ?? 0
        let visible=Array(lines.dropFirst(start).prefix(rows))
        let pending=lines.indices.contains(start+rows) && !paused ? lines[start+rows].id : nil
        VStack(alignment:.leading,spacing:0){
            ForEach(visible){ line in
                HStack(alignment:.top,spacing:measure.gap){
                    ForEach(line.cells.indices,id:\.self){ i in
                        let cell=line.cells[i]
                        VStack(spacing:2){
                            let words=cell.source.split(separator:" ").map(String.init)
                            let caption=line.id.caption
                            let sentence=sources[caption-first]
                            HStack(spacing:0){
                                ForEach(words.indices,id:\.self){ j in
                                    Text(verbatim:words[j]+(j+1<words.count ? " " : ""))
                                        .overlay { MovieWordHit {pick(sentence,caption,cell.word+j)} }
                                        .accessibilityAddTraits(.isButton)
                                        .accessibilityAction {pick(sentence,caption,cell.word+j)}
                                }
                            }.font(.system(size:measure.font,weight:.semibold)).foregroundStyle(.white)
                            if measure.bilingual {
                                Text(verbatim:cell.hint.isEmpty ? " " : cell.hint).font(.system(size:measure.hint,weight:.medium)).foregroundStyle(Color(red:0.65,green:0.84,blue:1))
                            }
                        }.lineLimit(1).minimumScaleFactor(0.6).frame(width:cell.width)
                    }
                }.frame(height:measure.pitch,alignment:.top)
            }
        }.frame(width:measure.width,height:height,alignment:.topLeading).clipped()
        .transaction{$0.animation=nil}
        .task(id:pending){
            guard let pending else{return}
            let delay=max(0,1.2-(ProcessInfo.processInfo.systemUptime-entered))
            do{try await Task.sleep(for:.seconds(delay))}catch{return}
            guard !Task.isCancelled else{return}
            entered=ProcessInfo.processInfo.systemUptime
            anchor=pending
        }
    }
}
#endif
