import SwiftUI

@main
struct VillifeApp: App {
    @State private var player = Player()
    @State private var library = Library()
    @State private var appearance = Appearance()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(library)
                .environment(appearance)
                .onAppear { player.library = library }
                .task { await SearchAPI.warm() }
        }
    }
}
