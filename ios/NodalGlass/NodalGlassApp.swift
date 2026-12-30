import SwiftUI

@main
struct NodalGlassApp: App {
    @State private var conductor = Conductor()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(conductor)
                .preferredColorScheme(.dark)
                .tint(Theme.sand)
        }
    }
}
