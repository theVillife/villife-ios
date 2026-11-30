import SwiftUI
import UIKit

private final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

struct IslandBadgeView: View {
    var topInset: CGFloat = 59
    @AppStorage("islandBadge") private var enabled = true

    var body: some View {
        VStack {
            if enabled {
                HStack(spacing: 5) {
                    VIcon("vl-flower-fill", size: 15)
                        .foregroundStyle(Color.accentColor)
                    Text("Villife")
                        .font(.custom("Montserrat-ExtraBold", size: 13))
                        .foregroundStyle(.white)
                }
                .padding(.top, topInset >= 51 ? 21 : max(topInset - 6, 4))
                .transition(.opacity)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .animation(.smooth, value: enabled)
    }
}

@MainActor
enum IslandBadge {
    private static var window: UIWindow?

    static func install() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              (scene.windows.first?.safeAreaInsets.top ?? 0) >= 20 else { return }
        let inset = scene.windows.first?.safeAreaInsets.top ?? 59
        let overlay = PassthroughWindow(windowScene: scene)
        overlay.windowLevel = UIWindow.Level.statusBar + 1
        let host = UIHostingController(rootView: IslandBadgeView(topInset: inset))
        host.view.backgroundColor = .clear
        overlay.rootViewController = host
        overlay.isHidden = false
        window = overlay
    }
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { NotificationCenter.default.post(name: .villifeShake, object: nil) }
    }
}

extension Notification.Name {
    static let villifeShake = Notification.Name("VillifeShake")
}
