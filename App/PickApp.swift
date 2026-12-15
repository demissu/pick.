import SwiftUI

@main
struct PickApp: App {
    @State private var state = AppState()

    var body: some Scene {
        Window("pick.", id: "main") {
            ContentView()
                .environment(state)
                .frame(minWidth: 800, minHeight: 520)
        }
        .defaultSize(width: 940, height: 600)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}

