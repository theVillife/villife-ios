import SwiftUI

@main
struct VillifeApp: App {
    @State private var player = Player()
    @State private var library = Library()
    @State private var appearance = Appearance()
    @State private var downloads = Downloads()
    @State private var connectivity = Connectivity()
    @State private var account = Account()
    @State private var cloud = CloudSync()
    @AppStorage("onboardingDone") private var onboardingDone = false
    @AppStorage("appLanguage") private var language = ""
    @AppStorage("accentIndex") private var accentIndex = 0

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingDone { RootView() } else { OnboardingView() }
            }
                .environment(player)
                .environment(library)
                .environment(appearance)
                .environment(downloads)
                .environment(connectivity)
                .environment(account)
                .environment(cloud)
                .environment(\.locale, language.isEmpty ? Locale.current : Locale(identifier: language))
                .tint(AccentChoice.color(accentIndex))
                .onAppear {
                    cloud.attach(account: account, library: library, connectivity: connectivity)
                    player.library = library
                    player.downloads = downloads
                    player.connectivity = connectivity
                }
                .task {
                    for _ in 0..<10 {
                        IslandBadge.install()
                        try? await Task.sleep(for: .milliseconds(400))
                    }
                }
                .task { await SearchAPI.warm() }
        }
    }
}
