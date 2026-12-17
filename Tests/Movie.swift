#if os(macOS)
import Foundation
import AVFoundation

@main struct MovieChecks {
    static func main() throws {
        for display in [CGRect(x:0,y:24,width:1440,height:856), CGRect(x:-1920,y:-200,width:1920,height:1080), CGRect(x:610,y:50,width:480,height:240)] {
            for point in [nil,CGPoint(x:3450,y:2100),CGPoint(x:-1234,y:-432)] {
                let frame = OverlayPosition.frame(in:display,size:CGSize(width:800,height:194),origin:point)
                precondition(display.contains(frame))
            }
        }
        let start = CGRect(x:200,y:200,width:800,height:200)
        for d in [-1000, -20, 0, 40, 5000] {
            let bounds = CGRect(x:0,y:0,width:1440,height:900)
            let frame = OverlayPosition.dragged(start,delta:CGSize(width:d,height:-d),bounds:bounds,minimum:CGSize(width:400,height:120))
            precondition(frame.minX == start.minX && frame.maxY == start.maxY)
            precondition(bounds.contains(frame) && frame.width >= 400 && frame.height >= 120)
        }
        let id = UUID()
        let initial = MovieAnchor.resolve(previous:nil,chat:id,index:3,source:"Muchas",
                                          drafts:["Todo bien.","Muchas"],immediate:true)
        precondition(initial.text == "Muchas" && initial.anchor != nil)
        func merged(_ line:String,chat:UUID = id,index:Int = 2,live:Bool = true) -> String {
            MovieAnchor.resolve(previous:initial.anchor,chat:chat,index:index,source:line,
                                drafts:[],immediate:live).text
        }
        let combined = "Todo bien, muchas gracias."
        precondition(merged(combined) == "muchas gracias.")
        precondition(merged(combined,chat:UUID()) == combined)
        precondition(merged(combined,index:3) == combined)
        precondition(merged(combined,live:false) == combined)
        for line in ["Todo bien, no hay problema.", "Todo mal, muchas gracias.", "Todo bien muchas gracias.", "No, no quiero."] {
            precondition(merged(line) == line)
        }
        let repeatWord = MovieAnchor.resolve(previous:nil,chat:id,index:3,source:"No",
                                             drafts:["No.","No"],immediate:true)
        precondition(repeatWord.anchor == nil)
        print("PASS · retain reading position on a punctuation merge, keep real corrections and repeats")
        var cursor = CaptionCursor()
        cursor.update(chat:id,committed:0,drafts:4,finalOnly:true,now:0)
        cursor.update(chat:id,committed:3,drafts:2,finalOnly:true,now:10)
        precondition(cursor.index == 0 && cursor.delay(count:3,characters:32,now:10)! > 1)
        let remaining = cursor.delay(count:3,characters:32,now:10.3)!
        cursor.setPaused(true,now:10.3)
        cursor.setPaused(true,now:15)
        precondition(cursor.delay(count:3,characters:32,now:32) == nil)
        cursor.setPaused(false,now:80)
        precondition(abs(cursor.delay(count:3,characters:32,now:80)!-remaining)<0.001)
        cursor.index += 1
        cursor.update(chat:id,committed:4,drafts:0,finalOnly:true,now:11)
        precondition(cursor.index == 3)
        cursor.update(chat:id,committed:4,drafts:2,finalOnly:false,now:12)
        precondition(cursor.index == 5)
        cursor.update(chat:id,committed:6,drafts:0,finalOnly:false,now:13)
        precondition(cursor.index == 5 && cursor.delay(count:6,characters:42,now:14) == nil)
        cursor.update(chat:id,committed:20,drafts:0,finalOnly:false,now:15)
        precondition(cursor.index == 19)
        cursor.update(chat:id,committed:20,drafts:3,finalOnly:false,now:16)
        precondition(cursor.index == 22 && cursor.delay(count:23,characters:23,now:16) == nil)
        cursor.update(chat:id,committed:22,drafts:1,finalOnly:false,now:17)
        precondition(cursor.index == 22)
        print("PASS · resize anchor, batched captions, final-only, promotion and bounded catch-up")
        for channels in [1,2] {
            let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:AVAudioChannelCount(channels))!
            let buf = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:4800)!
            buf.frameLength = buf.frameCapacity
            for ch in 0..<channels {
                for i in 0..<Int(buf.frameLength) {
                    buf.floatChannelData![ch][i] = Float(0.25*sin(Double(i)*0.0576))
                }
            }
            var sample:CMSampleBuffer?
            var timing = CMSampleTimingInfo(duration:CMTime(value:1,timescale:48000),presentationTimeStamp:.zero,decodeTimeStamp:.invalid)
            var size = 4
            let status = CMSampleBufferCreate(allocator:kCFAllocatorDefault,dataBuffer:nil,dataReady:false,makeDataReadyCallback:nil,refcon:nil,formatDescription:format.formatDescription,sampleCount:Int(buf.frameLength),sampleTimingEntryCount:1,sampleTimingArray:&timing,sampleSizeEntryCount:1,sampleSizeArray:&size,sampleBufferOut:&sample)
            precondition(status == noErr)
            let copyStatus = CMSampleBufferSetDataBufferFromAudioBufferList(sample!,blockBufferAllocator:kCFAllocatorDefault,blockBufferMemoryAllocator:kCFAllocatorDefault,flags:0,bufferList:buf.audioBufferList)
            precondition(copyStatus == noErr)
            CMSampleBufferSetDataReady(sample!)
            let copy = try MovieAudio.copyPCM(sample!)
            precondition(copy.frameLength == buf.frameLength)
            precondition(copy.floatChannelData![0][71] == buf.floatChannelData![0][71])
            let converter = Converter(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!)
            // AVAudioConverter may keep a partial block between calls.
            var frames = 0
            for _ in 0..<100 {
                let result = try converter.convert(copy)
                precondition(result.format == converter.target)
                frames += Int(result.frameLength)
            }
            precondition((159488...160000).contains(frames), "10s at 16 kHz: \(frames)")
        }
        print("PASS · 3 display geometries, mono + stereo buffers at 48 kHz, conversion to 16 kHz")
    }
}
#endif
