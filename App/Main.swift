import SwiftUI

// The only entry point. Tests compile every other file without it.
@main struct Habla: App {
    @StateObject private var session = Session()
    var body: some Scene {
        #if os(macOS)
        Window("Habla",id:"dialog") {
            Home().environmentObject(session).frame(minWidth:390,minHeight:540).modifier(Themed())
        }.defaultSize(width:520,height:710)
        #else
        WindowGroup { Home().environmentObject(session).modifier(Themed()) }
        #endif
    }
}

