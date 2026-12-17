import Foundation
struct OverlayPosition {
    static func frame(in bounds:CGRect, size:CGSize, origin:CGPoint?) -> CGRect {
        let w = min(size.width,bounds.width), h = min(size.height,bounds.height)
        let anchor = origin ?? CGPoint(x:bounds.midX-w/2,y:bounds.minY+bounds.height*0.08)
        return CGRect(x:max(bounds.minX,min(bounds.maxX-w,anchor.x)),
                      y:max(bounds.minY,min(bounds.maxY-h,anchor.y)),width:w,height:h)
    }
}


extension OverlayPosition {
    // AppKit uses the lower-left origin. Pin the opposite corner throughout a drag.
    static func dragged(_ start:CGRect, delta:CGSize, bounds:CGRect, minimum:CGSize) -> CGRect {
        let start = frame(in:bounds,size:start.size,origin:start.origin)
        let w = min(bounds.maxX-start.minX, max(minimum.width,start.width+delta.width))
        let h = min(start.maxY-bounds.minY, max(minimum.height,start.height-delta.height))
        return CGRect(x:start.minX,y:start.maxY-h,width:w,height:h)
    }
}

// Ordinals survive the promotion of a hypothesis into the confirmed transcript.
// Pace batched results without blocking the recognizer or queuing stale hypotheses.
struct CaptionCursor {
    var index = 0
    var started: TimeInterval = 0
    var session: UUID?
    var confirmedOnly = false
    var empty = true
    private var lastCount = 0
    private var pausedAt:TimeInterval?
    mutating func setPaused(_ flag:Bool, now:TimeInterval) {
        if flag {
            if pausedAt == nil { pausedAt = now }
        } else if let frozen = pausedAt {
            started += max(0,now-frozen)
            pausedAt = nil
        }
    }

    mutating func update(chat:UUID?, committed:Int, drafts:Int, finalOnly:Bool, now:TimeInterval, opening:Bool = false) {
        let count = committed + (finalOnly ? 0 : drafts)
        if empty && count > 0 { started = now }
        if finalOnly && chat == session && lastCount > 0 && count > lastCount && index < lastCount-1 {
            index = lastCount
            started = now
        }
        lastCount = count
        empty = count == 0
        if opening || session != chat || confirmedOnly != finalOnly {
            session = chat
            index = opening || finalOnly != confirmedOnly ? max(0,count-1) : 0
            confirmedOnly = finalOnly
            started = now
        }
        // Live drafts follow speech immediately. Pace only a single final-only
        // batch, dropping its unread tail once newer speech is committed.
        let bounded = finalOnly ? min(max(0,count-1),max(index,count-6)) : max(0,count-1)
        if bounded != index || count == 0 { index = bounded; started = now }
    }

    func delay(count:Int, characters:Int, now:TimeInterval) -> TimeInterval? {
        guard confirmedOnly, pausedAt == nil, index+1 < count else { return nil }
        let duration = min(2.2,max(0.85,Double(characters)*0.045))
        return max(0, duration / (count-index > 3 ? 1.75 : 1) - (now-started))
    }
}

// A recognizer can change "Todo bien. Muchas" to "Todo bien, muchas gracias."
// Keep the reader on the second part only when the old boundary is still a
// comma and both sides match. The book and the archive keep the complete line.
struct MovieAnchor: Equatable {
    private let chat: UUID
    private let index: Int
    private let prefix: [String]
    private let first: String

    private static func key(_ word:Substring) -> String {
        word.trimmingCharacters(in:.punctuationCharacters).lowercased()
    }
    static func resolve(previous:Self?, chat:UUID?, index:Int, source:String,
                        drafts:[String], immediate:Bool) -> (text:String, anchor:Self?) {
        guard immediate, let chat, !source.isEmpty else { return (source,nil) }
        let words = source.split(whereSeparator:\.isWhitespace)
        if let old = previous, old.chat == chat, old.index == index {
            let cut = old.prefix.count
            if words.count > cut, words[cut-1].last == ",",
               words.prefix(cut).map(key) == old.prefix, key(words[cut]) == old.first {
                return (words.dropFirst(cut).joined(separator:" "),old)
            }
        }
        guard drafts.count > 1, let start = words.first else { return (source,nil) }
        let lead = drafts[drafts.count-2].split(whereSeparator:\.isWhitespace).map(key)
        let first = key(start)
        guard lead.count >= 2, !first.isEmpty, lead.last != first else { return (source,nil) }
        return (source,Self(chat:chat,index:index-1,prefix:lead,first:first))
    }
}
