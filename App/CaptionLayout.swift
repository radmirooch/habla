import SwiftUI

// Dictionary marks («мед.», «устар.», «[1]») belong to the card, not to the
// hint. Same rule as plain() in Web/hints.js.
func plainGloss(_ gloss: String) -> String {
    let text = gloss.replacingOccurrences(of:#"\s*\[\d+\]"#,with:"",options:.regularExpression)
        .replacingOccurrences(of:#"^(?:[а-яё]{2,}\.,?\s+)+(?=\S{2})"#,with:"",options:.regularExpression)
        .trimmingCharacters(in:.whitespaces)
    return text.isEmpty ? gloss : text
}

// These rectangles are computed from Spanish words alone. Neither a change of
// translation nor a new grouping is allowed to reflow the source line.
struct CaptionGrid {
    let origins: [CGRect]
    let base: CGFloat
    let pitch: CGFloat
    let width: CGFloat

    init(width: CGFloat, sizes: [CGSize], sourceHeight: CGFloat, hintHeight: CGFloat, inline: Bool) {
        let width = max(1,width)
        self.width = width
        base = sourceHeight
        pitch = sourceHeight + (inline ? hintHeight * 2 + 6 : 4)
        var boxes = [CGRect]()
        var x:CGFloat = 0, y:CGFloat = 0
        for size in sizes {
            let w = min(width,size.width)
            if x > 0 && x + w > width { x = 0; y += pitch }
            boxes.append(CGRect(x:x,y:y,width:w,height:sourceHeight))
            x += w + 8
        }
        origins = boxes
    }

    func slot(for block: Gloss) -> CGRect? {
        let end = block.id + block.words.count
        guard block.id >= 0, block.id < end, end <= origins.count else { return nil }
        let frames = origins[block.id..<end]
        // If a phrase crosses a line break, anchor it to the widest visible part.
        let lines = Dictionary(grouping:frames,by: { $0.minY })
        let spans = lines.values.map { row in row.reduce(CGRect.null) { $0.union($1) } }
        guard let span = spans.sorted(by: { $0.width == $1.width ? $0.minY < $1.minY : $0.width > $1.width }).first else { return nil }
        let x = max(0,span.minX-3)
        let right = min(width,span.maxX+3)
        return CGRect(x:x,y:span.maxY+1,width:max(1,right-x),height:pitch-base-4)
    }
    // Give a long gloss the unused space around shorter neighbours. Keep each
    // source centre inside its gloss and never allocate the same space twice.
    func fittedSlots(_ slots:[CGRect], desired:[CGFloat]) -> [CGRect] {
        guard slots.count == desired.count else { return slots }
        var boxes = slots
        for i in slots.indices {
            let w = min(slots[i].width, max(1,desired[i]))
            boxes[i].origin.x = slots[i].midX-w/2
            boxes[i].size.width = w
        }
        let reserved = boxes
        for i in slots.indices where desired[i] > boxes[i].width {
            let here = reserved[i]
            var left:CGFloat = 0
            var right = width
            if i > 0 && reserved[i-1].minY == here.minY {
                let previous = reserved[i-1]
                left = desired[i-1] > previous.width ? (previous.maxX+here.minX)/2+1 : previous.maxX+2
            }
            if i+1 < slots.count && reserved[i+1].minY == here.minY {
                let next = reserved[i+1]
                right = desired[i+1] > next.width ? (here.maxX+next.minX)/2-1 : next.minX-2
            }
            let w = min(desired[i],max(1,right-left))
            boxes[i].origin.x = max(left,min(right-w,here.midX-w/2))
            boxes[i].size.width = w
        }
        return boxes
    }
    // The grid above determines horizontal anchors. Collapse unused tracks so
    // only lines with a real translated label get extra vertical space.
    func compact(_ labels:[CGRect]) -> (positions:[CGRect],height:CGFloat) {
        var used: [CGFloat:CGFloat] = [:]
        for label in labels {
            let row = (label.minY-base-1)/pitch
            let y = row.rounded()*pitch
            used[y] = max(used[y] ?? 0, label.height)
        }
        var shifts = [CGFloat:CGFloat]()
        var bottom: CGFloat = 0
        for word in origins where shifts[word.minY] == nil {
            let y = bottom == 0 ? 0 : bottom + 3
            shifts[word.minY] = y - word.minY
            bottom = y + base
            if let h = used[word.minY], h > 0 { bottom += h + 1 }
        }
        var frames = origins.map { $0.offsetBy(dx:0,dy:shifts[$0.minY] ?? 0) }
        for label in labels {
            let y = ((label.minY-base-1)/pitch).rounded()*pitch
            frames.append(label.offsetBy(dx:0,dy:shifts[y] ?? 0))
        }
        return (frames,bottom)
    }

}

// Articles, prepositions and pronouns: their one-word translations are noise.
// The same lists are in Web/hints.js, model-test.mjs compares them.
enum QuietWords {
    private static let lists:[String:String] = [
        "es":"a al ante con contra de del desde e el en entre hacia hasta la las le les lo los me mi mis ni no o os para pero por que se si sin sobre su sus te tu tus u un una unas unos y ya yo tú vos él ella nos es son ha he han hay muy más como sí",
        "en":"a an the and or but of to in on at by for from with as if so that this it its i you he she we they me him her us them my your his our their is are was were be been am do does did don't not no yes have has had will would can could i'm it's",
        "it":"a ad al allo alla ai agli alle da dal dalla di del dello della dei degli delle e ed il lo la i gli le in nel nella con su sul per tra fra un uno una che chi non no sì si mi ti ci vi ne o ma se io tu lui lei noi voi loro è sono ho hai ha hanno più come mio tuo suo",
        "pt":"a ao aos as à às com da das de do dos e é em na nas no nos num numa o os ou para pela pelo por que se sem seu sua te um uma uns umas me mi eu tu ele ela nós vocês você não sim já mais muito mas meu minha são está foi tem como"
    ]
    private static let sets = lists.mapValues { Set($0.split(separator:" ").map(String.init)) }
    static func contains(_ word:String, language:String) -> Bool {
        sets[language]?.contains(word.trimmingCharacters(in:.punctuationCharacters).lowercased()) == true
    }
}

// The full translation starts in the last reserved hint track. It may
// continue into spare space, but must never change Spanish word placement.
struct PhraseSpace {
    let top:CGFloat
    let height:CGFloat
    let lines:Int
    let font:CGFloat
    // Only a visual break. Prefer a nearby clause boundary and avoid
    // leaving short Russian prepositions at the end of the first line.
    static func balanced(_ text:String) -> String {
        let words = text.split(whereSeparator:\.isWhitespace)
        guard words.count >= 4, !text.contains("\n") else { return text }
        let total = words.reduce(words.count-1) { $0+$1.count }
        let joiners:Set<Substring> = ["в","к","у","с","о","и","а","на","не","ни","за","по","из","для","от","но","что"]
        var width = 0, best = Int.max, cut = 0
        for i in 1...words.count-2 {
            let word = words[i-1]
            width += word.count + (i == 1 ? 0 : 1)
            guard i > 1, width*3 >= total, width*3 <= total*2 else { continue }
            var score = abs(width*2-total)
            if let last = word.last, ",;:!?.".contains(last) { score -= total/4 }
            if joiners.contains(Substring(word.lowercased())) { score += total/3 }
            if score < best { best = score; cut = i }
        }
        guard cut > 0 else { return text }
        return words.prefix(cut).joined(separator:" ") + "\n" + words.dropFirst(cut).joined(separator:" ")
    }
    init(size:CGFloat,sourceHeight:CGFloat,viewport:CGFloat) {
        let reserved = ceil(size*0.88)
        top = max(0,sourceHeight-reserved)
        let free = max(reserved,viewport-top)
        let double = 2*ceil(size*0.98)+2
        lines = free >= double ? 2 : 1
        height = lines == 2 ? double : reserved
        font = size * (lines == 2 ? 0.78 : 0.70)
    }
}

struct CaptionLayout: Layout {
    let count: Int
    let glosses: [Gloss]
    let inline: Bool
    let hintHeight: CGFloat
    var fixedTrack = false

    struct Arrangement {
        var positions: [CGRect]
        var height: CGFloat
    }
    func arrange(_ width: CGFloat, _ views: Subviews) -> Arrangement {
        guard count > 0, views.count >= count else { return Arrangement(positions:[],height:0) }
        let sizes = views.prefix(count).map { $0.sizeThatFits(.unspecified) }
        let height = sizes.map(\.height).max() ?? 24
        let grid = CaptionGrid(width:width,sizes:sizes,sourceHeight:height,hintHeight:hintHeight,inline:inline)
        let slots = glosses.compactMap { grid.slot(for:$0) }
        let desired = views.dropFirst(count).map { ceil($0.sizeThatFits(.unspecified).width) + 1 }
        var labels = grid.fittedSlots(slots,desired:desired)
        for i in labels.indices where count+i < views.count {
            let ideal = views[count+i].sizeThatFits(ProposedViewSize(width:labels[i].width,height:nil))
            labels[i].size.height = min(labels[i].height,ideal.height)
        }
        if fixedTrack {
            // Reserve a single hint line under each source row even before a
            // translation is available. Do not move the next line on revision.
            let step = height + hintHeight + 4
            var positions = grid.origins.map { $0.offsetBy(dx:0,dy:($0.minY/grid.pitch).rounded()*(step-grid.pitch)) }
            for label in labels {
                let row = ((label.minY-height-1)/grid.pitch).rounded()
                positions.append(CGRect(x:label.minX,y:row*step+height+1,width:label.width,height:hintHeight))
            }
            return Arrangement(positions:positions,height:(grid.origins.last!.minY/grid.pitch+1).rounded()*step-3)
        }
        let compact = grid.compact(labels)
        return Arrangement(positions:compact.positions,height:compact.height)
    }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) -> CGSize {
        let w = max(1,proposal.width ?? 340)
        return CGSize(width:w,height:arrange(w,subviews).height)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        let result = arrange(max(1,bounds.width),subviews)
        for (view,frame) in zip(subviews,result.positions) {
            view.place(at:CGPoint(x:bounds.minX+frame.midX,y:bounds.minY+frame.minY),
                       anchor:.top,proposal:ProposedViewSize(frame.size))
        }
    }
}
