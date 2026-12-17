// Local smoke test. Ephemeral web data, no OS permission requests or media capture.
import AppKit
import WebKit
import Foundation

@MainActor final class Check: NSObject, WKNavigationDelegate {
    let view: WKWebView
    override init(){
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        view = WKWebView(frame:NSRect(x:0,y:0,width:390,height:844),configuration:config)
        super.init()
        view.navigationDelegate = self
    }
    func run(){
        view.load(URLRequest(url:URL(string:"http://127.0.0.1:8765/")!))
        DispatchQueue.main.asyncAfter(deadline:.now()+90){print("WebKit timeout");exit(1)}
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!){
        Task{
            do {
                let file = try Data(contentsOf:URL(fileURLWithPath:".build/phone-test.wav"))
                let script = try String(contentsOfFile:"Tools/web/webkit-check.js",encoding:.utf8)
                let result = try await view.callAsyncJavaScript(script,arguments:["audio":file.base64EncodedString()],in:nil,contentWorld:.page)
                print(result ?? "no result")
                exit(0)
            }catch{
                print(error as NSError)
                exit(1)
            }
        }
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let check = Check()
check.run()
app.run()
