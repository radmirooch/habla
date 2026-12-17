#if os(macOS)
import AppKit
import SwiftUI
import Translation

enum MovieTranslation:String,CaseIterable {
    case inline = "Контекст"
    case pages = "Блоки"
    case literal = "По словам"
    case sentence = "Целиком"
    case adaptive = "Незнакомые"
    case personal = "Из словаря"
}

private final class CaptionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class Cinema: NSObject, ObservableObject, NSWindowDelegate {
    @Published var movie = UserDefaults.standard.bool(forKey:"movie") {
        didSet { UserDefaults.standard.set(movie,forKey:"movie") }
    }
    @Published var visible = false
    @Published var unlocked = true
    @Published var recent: RecentPhrases?
    func inspect(_ text:String,index:Int,partial:Bool) {
        guard recent == nil else { reveal(); return }
        recent = RecentPhrases(chat:runningDemo ? nil : session?.chat,visible:text,index:index,partial:partial)
        reveal()
    }
    private(set) var wordPanel:NSPanel?
    func dismissWord() {
        guard let panel=wordPanel else {return}
        wordPanel=nil
        panel.orderOut(nil)
        panel.contentView=nil
        panel.close()
    }

    // Keep the exact visible sentence even if recognition advances during selection.
    func pickWord(_ line:String,word:Int,caption:Int,partial:Bool) {
        guard unlocked,let s=session,
              let context=RecentPhrases(chat:runningDemo ? nil : s.chat,visible:line,index:caption,partial:partial) else{return}
        let items=s.lookup(line,at:word,source:context.source)
        guard !items.isEmpty else{return}
        let point=NSEvent.mouseLocation
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(point)}) ?? NSScreen.main else{return}
        let host=panels.first(where:{$0.frame.contains(point)})?.frame ?? CGRect(origin:point,size:.zero)
        dismissWord()
        let card=MovieWordCard(entries:Array(items.reversed()),draft:partial,close:{[weak self] in self?.dismissWord()},review:{[weak self] in
            self?.dismissWord()
            self?.recent=context
            self?.reveal()
        }).environmentObject(s).environment(\.colorScheme,.dark)
        let view=NSHostingView(rootView:card)
        let area=screen.visibleFrame.insetBy(dx:8,dy:8)
        let size=view.fittingSize
        let above=host.maxY+8
        let y=above+size.height<=area.maxY ? above : host.minY-size.height-8
        let rect=CGRect(x:max(area.minX,min(area.maxX-size.width,point.x-size.width/2)),
                        y:max(area.minY,min(area.maxY-size.height,y)),width:size.width,height:size.height)
        let panel=CaptionPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        panel.backgroundColor = .clear
        panel.isOpaque=false
        panel.hidesOnDeactivate=false
        panel.level = .statusBar
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.canJoinAllApplications,.ignoresCycle]
        panel.title="Слово из фильма"
        panel.contentView=view
        wordPanel=panel
        panel.orderFrontRegardless()
    }
    @Published var sample: String?
    @Published var sampleIndex = 0
    @Published var sampleDraft = false
    private var applyingDrag = false
    private var chosenHeight:Int { get { UserDefaults.standard.integer(forKey:bilingual ? "overlayHeightRU" : "overlayHeight") } set { UserDefaults.standard.set(newValue,forKey:bilingual ? "overlayHeightRU" : "overlayHeight") } }
    @Published var runningDemo = false
    @Published var pausedDemo = false
    @Published var name = ""
    @Published var selected: Int32 = 0
    @Published var players: [NSRunningApplication] = []
    @Published var font = UserDefaults.standard.integer(forKey:"overlayFont").clamped(14...38, fallback:30) {
        didSet { UserDefaults.standard.set(font,forKey:"overlayFont"); resize() }
    }
    @Published var width = UserDefaults.standard.integer(forKey:"overlayWidth").clamped(400...8192,fallback:800) {
        didSet { UserDefaults.standard.set(width,forKey:"overlayWidth"); if !applyingDrag { resize() } }
    }
    @Published var opacity = (UserDefaults.standard.object(forKey:"overlayOpacity") as? Double) ?? 0.77 {
        didSet { UserDefaults.standard.set(opacity,forKey:"overlayOpacity") }
    }
    @Published var translation = MovieTranslation(rawValue:UserDefaults.standard.string(forKey:"movieTranslation") ?? "") ?? .pages {
        didSet { UserDefaults.standard.set(translation.rawValue,forKey:"movieTranslation") }
    }
    var translatesSentence:Bool { bilingual && (translation == .sentence || translation == .inline) }
    @Published var bilingual = (UserDefaults.standard.object(forKey:"overlayRU") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(bilingual,forKey:"overlayRU"); resize() }
    }
    @Published var mirror = UserDefaults.standard.bool(forKey:"overlayMirror") {
        didSet { UserDefaults.standard.set(mirror,forKey:"overlayMirror"); if visible { rebuild() } }
    }
    private weak var session: Session?
    private weak var main: NSWindow?
    private var panels: [NSPanel] = []
    private var tray: NSStatusItem?
    private var demoTask: Task<Void,Never>?
    private var selectedScreen: NSScreen?
    private var lastOrigin: CGPoint? {
        get {
            guard let pos = UserDefaults.standard.array(forKey:"overlayOrigin") as? [Double], pos.count == 2 else { return nil }
            return CGPoint(x:pos[0],y:pos[1])
        }
        set { UserDefaults.standard.set(newValue.map { [Double($0.x),Double($0.y)] },forKey:"overlayOrigin") }
    }
    var minimumHeight: Int { bilingual ? 116 : 92 }
    var standardHeight: Int {
        max(minimumHeight,56 + Int(ceil(Double(font) * (bilingual ? 4.4 : 2.5))))
    }
    var size: CGSize { CGSize(width:width,height:chosenHeight >= minimumHeight ? chosenHeight : standardHeight) }

    func dragCorner(_ panel:NSWindow, start:CGRect, delta:CGSize) {
        guard unlocked,let display = panel.screen else { return }
        let frame = OverlayPosition.dragged(start,delta:delta,bounds:display.visibleFrame,
                                             minimum:CGSize(width:400,height:minimumHeight))
        applyingDrag = true
        width = Int(frame.width.rounded())
        applyingDrag = false
        chosenHeight = Int(frame.height.rounded())
        panel.setFrame(frame,display:true)
        for other in panels where other !== panel {
            guard let screen = other.screen else { continue }
            other.setFrame(OverlayPosition.frame(in:screen.visibleFrame,size:size,origin:other.frame.origin),display:true)
        }
    }
    // The width and height caps can make a compact panel use a smaller font.
    // Base explicit adjustments on the size that is actually visible.
    func adjustFont(_ delta:Int) {
        let visibleSize = panels.first?.frame.size ?? size
        let scale = bilingual ? 4.4 : 2.5
        let actual = min(CGFloat(font),max(14,(visibleSize.width-36)/23),max(14,(visibleSize.height-55)/scale))
        let target = min(38,max(14,Int(actual.rounded())+delta))
        if delta > 0 {
            let requiredHeight = 56 + Int(ceil(Double(target)*scale))
            if chosenHeight > 0 && chosenHeight < requiredHeight { chosenHeight = requiredHeight }
            if width < 36 + 23*target { width = 36 + 23*target }
        }
        font = target
    }
    func defaultSize() {
        UserDefaults.standard.removeObject(forKey:"overlayHeightRU")
        UserDefaults.standard.removeObject(forKey:"overlayHeight")
        width = 800
        font = 30
    }
    func connect(_ s: Session) {
        session = s
        main = NSApp.windows.first { $0.identifier?.rawValue.contains("dialog") == true } ?? NSApp.mainWindow
    }
    func refreshPlayers() {
        players = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
        if !players.contains(where: { $0.processIdentifier == selected }) { selected = 0 }
    }
    func startPlayer() {
        guard let s = session, s.phase == .idle, s.ready, !runningDemo,
              let app = players.first(where: { $0.processIdentifier == selected && !$0.isTerminated }) else { return }
        name = app.localizedName ?? "Плеер"
        let pid = app.processIdentifier
        show()
        Task { if movie && visible && !runningDemo { await s.begin(videoPID:pid) } }
    }
    func demo() {
        guard session?.phase == .idle else { return }
        stopDemo()
        runningDemo = true
        sampleIndex = 0
        sampleDraft = true
        sample = DemoScript.phrases[0][0]
        show()
        demoTask = Task { [weak self] in
            var i = 0, step = 0
            while !Task.isCancelled {
                let phrase = DemoScript.phrases[i]
                do { try await Task.sleep(for:.milliseconds(step < phrase.count ? 520 : 1850)) } catch { return }
                guard let self, !self.pausedDemo else { continue }
                step += 1
                if step > phrase.count {
                    i = (i+1) % DemoScript.phrases.count
                    step = 0
                }
                let next = DemoScript.phrases[i]
                self.sampleIndex = i
                self.sampleDraft = step < next.count
                self.sample = next[min(next.count-1,step)]
            }
        }
    }
    func stopDemo() {
        dismissWord()
        demoTask?.cancel()
        demoTask = nil
        runningDemo = false
        pausedDemo = false
        sample = nil
    }
    @objc func pause() {
        if runningDemo { pausedDemo.toggle(); return }
        guard let s = session else { return }
        if s.phase == .paused {
            let chat = s.current
            Task {
                guard s.phase == .paused, s.current == chat else { return }
                await s.begin()
            }
        }
        else if s.phase == .live { s.end(pause:true) }
    }
    @objc func stop() {
        stopDemo()
        session?.end()
    }
    func show() {
        guard session != nil else { return }
        if visible { for p in panels { p.orderFrontRegardless() }; return }
        main = NSApp.windows.first { $0.identifier?.rawValue.contains("dialog") == true } ?? main
        visible = true
        rebuild()
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"captions.bubble.fill",accessibilityDescription:"Habla")
        item.button?.toolTip = "Habla · Субтитры"
        tray = item
        updateMenu()
    }
    private func updateMenu() {
        let menu = NSMenu()
        func add(_ text:String,_ selector:Selector) {
            let item = menu.addItem(withTitle:text,action:selector,keyEquivalent:"")
            item.target = self
        }
        add("Открыть Habla",#selector(reveal))
        add("Вернуть субтитры вниз",#selector(reset))
        add(unlocked ? "Пропускать клики" : "Разблокировать окно",#selector(toggleLock))
        menu.addItem(.separator())
        add("Пауза / Продолжить",#selector(pause))
        add("Остановить и закрыть",#selector(close))
        tray?.menu = menu
    }
    @objc func reveal() {
        NSApp.activate(ignoringOtherApps:true)
        main?.deminiaturize(nil)
        main?.makeKeyAndOrderFront(nil)
    }
    @objc func reset() {
        lastOrigin = nil
        selectedScreen = NSScreen.main
        if !unlocked { toggleLock() }
        rebuild()
    }
    func place(on screen:NSScreen) {
        selectedScreen = screen
        lastOrigin = nil
        if mirror { mirror = false } else { rebuild() }
    }
    @objc func toggleLock() {
        dismissWord()
        unlocked.toggle()
        for p in panels { p.ignoresMouseEvents = !unlocked }
        updateMenu()
    }
    @objc func close() {
        if visible { stop() }
        hide()
    }
    func hide() {
        stopDemo()
        visible = false
        unlocked = true
        discardPanels()
        if let tray { NSStatusBar.system.removeStatusItem(tray) }
        tray = nil
    }
    private func discardPanels() {
        dismissWord()
        for p in panels { p.delegate = nil; p.orderOut(nil); p.contentView = nil; p.close() }
        panels.removeAll()
    }
    func rebuild() {
        guard visible, let session else { return }
        discardPanels()
        let remembered = lastOrigin.flatMap { point in NSScreen.screens.first { $0.frame.contains(point) } }
        let screen = remembered ?? NSScreen.screens.first(where: { $0 == selectedScreen }) ?? main?.screen ?? NSScreen.main
        let targets = mirror ? NSScreen.screens : [screen].compactMap { $0 }
        for display in targets {
            let frame = OverlayPosition.frame(in:display.visibleFrame,size:size,origin:mirror ? nil : lastOrigin)
            let p = CaptionPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            p.isReleasedWhenClosed = false
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.hidesOnDeactivate = false
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.canJoinAllApplications,.ignoresCycle]
            p.isMovableByWindowBackground = true
            p.ignoresMouseEvents = !unlocked
            p.title = "Субтитры Habla"
            let hosted = NSHostingView(rootView:FloatingCaptions().environmentObject(self).environmentObject(session))
            hosted.sizingOptions = []
            p.contentView = hosted
            p.setFrame(frame,display:true)
            p.delegate = self
            panels.append(p)
            p.orderFrontRegardless()
        }
    }
    func windowDidMove(_ notification: Notification) {
        guard !mirror, let p = notification.object as? NSPanel else { return }
        lastOrigin = p.frame.origin
    }
    private func resize() {
        for p in panels {
            guard let display = p.screen ?? NSScreen.main else { continue }
            let origin = CGPoint(x:p.frame.midX-size.width/2,y:p.frame.maxY-size.height)
            p.setFrame(OverlayPosition.frame(in:display.visibleFrame,size:size,origin:origin),display:true)
        }
    }
}

extension Int {
    func clamped(_ range:ClosedRange<Int>,fallback:Int) -> Int { range.contains(self) ? self : fallback }
}
#endif
