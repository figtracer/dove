import SwiftUI

@main
enum DoveEntry {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            DoveSelfTest.run()
            return
        }

        DoveApplication.main()
    }
}

struct DoveApplication: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 520, minHeight: 340)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
