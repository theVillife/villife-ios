import CryptoKit
import Foundation
import UIKit

enum AppFiles {
    static let downloads: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var directory = base.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return directory
    }()

    static let artwork: URL = {
        let directory = downloads.appendingPathComponent("Art", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    static let staging: URL = {
        let directory = downloads.appendingPathComponent(".partial", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum ArtworkStore {
    private static let memory = NSCache<NSString, UIImage>()

    static func fileURL(for url: URL) -> URL {
        AppFiles.artwork.appendingPathComponent(AppFiles.hash(url.absoluteString))
    }

    static func localImage(for url: URL) -> UIImage? {
        let key = url.absoluteString as NSString
        if let cached = memory.object(forKey: key) { return cached }
        guard let data = try? Data(contentsOf: fileURL(for: url)), let image = UIImage(data: data) else { return nil }
        memory.setObject(image, forKey: key)
        return image
    }

    static func save(_ data: Data, for url: URL) {
        try? data.write(to: fileURL(for: url), options: .atomic)
        memory.removeObject(forKey: url.absoluteString as NSString)
    }

    static func remove(for url: URL) {
        try? FileManager.default.removeItem(at: fileURL(for: url))
        memory.removeObject(forKey: url.absoluteString as NSString)
    }

    static func image(for url: URL) async -> UIImage? {
        if let local = localImage(for: url) { return local }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data) else { return nil }
        memory.setObject(image, forKey: url.absoluteString as NSString)
        return image
    }
}
