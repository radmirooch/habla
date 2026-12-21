#if os(macOS)
import SwiftUI
import WebKit
import UniformTypeIdentifiers

struct Books: NSViewRepresentable {
    @EnvironmentObject var session: Session
    @Environment(\.colorScheme) var theme

    func makeCoordinator() -> LibraryBridge { LibraryBridge(session, dark:theme == .dark) }
    func makeNSView(context:Context) -> WKWebView { context.coordinator.reader() }
    func updateNSView(_ view:WKWebView, context:Context) {
        let bridge = context.coordinator
        if bridge.dark != (theme == .dark) {
            bridge.dark = theme == .dark
            view.evaluateJavaScript("document.getElementById('library')?.classList.toggle('dark', \(bridge.dark))")
        }
    }
}

// Only the bundled reader runs inside WebKit. Its files are kept separately
// from History so changing a bookmark never rewrites a novel or the archive.
@MainActor final class LibraryBridge: NSObject, WKScriptMessageHandlerWithReply, WKUIDelegate {
    let session:Session
    let resources, folder:URL
    let language:String
    var dark:Bool
    init(_ session:Session, dark:Bool) {
        self.session=session
        self.dark=dark
        language=session.language
        resources=session.directory.appendingPathComponent("Books",isDirectory:true)
        folder=session.dataFolder.appendingPathComponent("Books",isDirectory:true)
    }
    func reader() -> WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.addScriptMessageHandler(self,contentWorld:.page,name:"library")
        let view=WKWebView(frame:.zero,configuration:config)
        view.uiDelegate=self
        view.loadFileURL(resources.appendingPathComponent("index.html"),allowingReadAccessTo:resources)
        return view
    }
    func webView(_ webView:WKWebView, runOpenPanelWith parameters:WKOpenPanelParameters,
                 initiatedByFrame frame:WKFrameInfo, completionHandler:@escaping ([URL]?) -> Void) {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.plainText,UTType(filenameExtension:"epub") ?? .data]
        guard let window=webView.window else { completionHandler(nil); return }
        panel.beginSheetModal(for:window) { result in completionHandler(result == .OK ? panel.urls : nil) }
    }

    func userContentController(_ userContentController:WKUserContentController, didReceive message:WKScriptMessage,
                               replyHandler:@escaping (Any?,String?) -> Void) {
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.isFileURL == true,
              let request=message.body as? [String:String], let op=request["op"],
              let key=request["key"], let value=request["value"] else { replyHandler(nil,"Недоступно"); return }
        if op=="fallback", !key.isEmpty, key.utf16.count<=120 {
            Task { @MainActor in replyHandler(await WordTranslation.lookup(key,from:language),nil) }
            return
        }
        do { replyHandler(try handle(op,key,value),nil) }
        catch { replyHandler(nil,error.localizedDescription) }
    }

    private func handle(_ op:String,_ key:String,_ value:String) throws -> Any {
        let fs=FileManager.default
        switch op {
        case "dark": return dark
        case "language": return language
        case "lookup":
            let saved=session.glossary.saved[key]
            let pair=session.dictionary?.wordPair(key)
            return ["meaning":session.glossary.phrase(key) ?? "",
                    "lemma":saved?.lemma ?? pair?.first ?? key,
                    "scheduled":saved?.readyForReview ?? false] as [String:Any]
        case "word":
            guard !session.readOnly, session.language==language, !key.isEmpty, key.count<=120,
                  !value.isEmpty, value.count<=600 else { throw CocoaError(.fileWriteNoPermission) }
            let entry=Entry(word:key,lemma:session.dictionary?.wordPair(key)?.first ?? key,meaning:value,
                            example:"",source:nil,hits:1,lang:language)
            var next=session.archive
            next.edit(entry) { if $0.definition.isEmpty { $0.customMeaning=value } }
            next.practice(entry) { $0.scheduled=true; $0.due=nil }
            try session.commitBookWord(next)
            return true
        case "story":
            guard ["sur","faro","limon"].contains(key) else { throw CocoaError(.fileReadUnknown) }
            return try String(contentsOf:resources.appendingPathComponent(key+".txt"),encoding:.utf8)
        case "list":
            guard fs.fileExists(atPath:folder.path) else { return [String]() }
            return try fs.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
                .filter { $0.lastPathComponent.hasPrefix("meta-") && $0.pathExtension=="json" }
                .map { try String(contentsOf:$0,encoding:.utf8) }
        default: break
        }
        guard key.range(of:#"\A(reader|size|(meta|text)-[a-zA-Z0-9-]{1,64})\z"#,options:.regularExpression) != nil else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        let file=folder.appendingPathComponent(key+".json")
        switch op {
        case "get": return fs.fileExists(atPath:file.path) ? try String(contentsOf:file,encoding:.utf8) : "null"
        case "put":
            try fs.createDirectory(at:folder,withIntermediateDirectories:true)
            try Data(value.utf8).write(to:file,options:.atomic)
        case "remove": if fs.fileExists(atPath:file.path) { try fs.removeItem(at:file) }
        default: throw CocoaError(.fileReadUnknown)
        }
        return true
    }
}
#endif
