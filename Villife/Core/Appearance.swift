import Observation
import SwiftUI
import UIKit

@MainActor @Observable
final class Appearance {
    var image: UIImage?
    var dim: Double
    var blur: Double
    var panels: Double
    var userName: String

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let fileURL: URL

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("background.jpg")
        dim = defaults.object(forKey: "bgDim") as? Double ?? 40
        blur = defaults.object(forKey: "bgBlur") as? Double ?? 0
        panels = defaults.object(forKey: "bgPanels") as? Double ?? 92
        userName = defaults.string(forKey: "userName") ?? ""
        if let data = try? Data(contentsOf: fileURL) { image = UIImage(data: data) }
    }

    var hasImage: Bool { image != nil }

    var panelFill: Color {
        Color(.secondarySystemGroupedBackground).opacity(hasImage ? panels / 100 : 1)
    }

    func persist() {
        defaults.set(dim, forKey: "bgDim")
        defaults.set(blur, forKey: "bgBlur")
        defaults.set(panels, forKey: "bgPanels")
        defaults.set(userName.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "userName")
    }

    var displayName: String { userName.trimmingCharacters(in: .whitespacesAndNewlines) }

    @discardableResult
    func setImage(from data: Data) -> Bool {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { return false }
        let longest = max(source.size.width, source.size.height)
        let scale = min(1, 1920 / longest)
        let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.82) else { return false }
        do {
            try jpeg.write(to: fileURL, options: .atomic)
        } catch {
            return false
        }
        image = resized
        return true
    }

    func removeImage() {
        try? FileManager.default.removeItem(at: fileURL)
        image = nil
    }

    func reset() {
        dim = 40
        blur = 0
        panels = 92
        persist()
    }
}

struct AppBackgroundView: View {
    @Environment(Appearance.self) private var appearance
    @AppStorage("liquidDrop") private var liquidDrop = true

    var body: some View {
        Color(.systemBackground)
            .overlay {
                if liquidDrop {
                    LiquidDropBackground()
                } else if let image = appearance.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(1.06)
                        .blur(radius: appearance.blur)
                        .opacity(appearance.dim / 100)
                }
            }
            .clipped()
    }
}

struct AppScreen: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .background { AppBackgroundView().ignoresSafeArea() }
    }
}

struct PanelRow: ViewModifier {
    @Environment(Appearance.self) private var appearance

    func body(content: Content) -> some View {
        content.listRowBackground(appearance.hasImage ? appearance.panelFill : nil)
    }
}

extension View {
    func appScreen() -> some View { modifier(AppScreen()) }
    func panelRow() -> some View { modifier(PanelRow()) }
}
