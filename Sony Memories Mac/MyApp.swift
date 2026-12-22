import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup("Sony Memories Mac") {
            ContentView()
                .frame(minWidth: 640, minHeight: 500)
        }
        .windowResizability(.contentMinSize)
    }
}
