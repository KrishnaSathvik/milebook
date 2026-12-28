import MapLibre
import SwiftUI

@main
struct MilebookApp: App {
    @State private var model = AppModel()

    init() {
        ReliefTileProtocol.connectToMaps()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(MB.Colors.accentText)
        }
    }
}
