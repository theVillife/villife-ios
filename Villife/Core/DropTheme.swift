import Foundation
import QuartzCore
import UIKit
import simd

struct DropPalette {
    var colors: [SIMD3<Float>]

    static let fallback = DropPalette(colors: [
        SIMD3(0.020, 0.039, 0.141),
        SIMD3(0.051, 0.302, 0.949),
        SIMD3(0.549, 0.200, 1.000),
        SIMD3(0.102, 0.753, 1.000),
        SIMD3(0.702, 0.800, 1.000)
    ])
}

enum OKLab {
    private static func linear(_ v: Float) -> Float {
        v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4)
    }

    private static func gamma(_ v: Float) -> Float {
        let c = min(max(v, 0), 1)
        return c <= 0.0031308 ? c * 12.92 : 1.055 * powf(c, 1 / 2.4) - 0.055
    }

    static func fromRGB(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let r = linear(c.x)
        let g = linear(c.y)
        let b = linear(c.z)
        let l = cbrtf(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrtf(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrtf(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let x: Float = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let y: Float = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let z: Float = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        return SIMD3(x, y, z)
    }

    static func toRGB(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let l0 = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z
        let m0 = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z
        let s0 = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z
        let l = l0 * l0 * l0
        let m = m0 * m0 * m0
        let s = s0 * s0 * s0
        let r: Float = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let g: Float = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let b: Float = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        return SIMD3(gamma(r), gamma(g), gamma(b))
    }
}

enum PaletteExtractor {
    private struct Bin {
        var n = 0
        var s: Float = 0
        var v: Float = 0
        var hx: Float = 0
        var hy: Float = 0
    }

    private struct Pick {
        var h: Float
        var s: Float
        var v: Float
    }

    private static func clamp(_ x: Float, _ a: Float, _ b: Float) -> Float { min(b, max(a, x)) }

    private static func hueDistance(_ a: Float, _ b: Float) -> Float {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }

    private static func hsv(of r: Float, _ g: Float, _ b: Float) -> (Float, Float, Float) {
        let mx = max(r, g, b)
        let mn = min(r, g, b)
        let d = mx - mn
        var h: Float = 0
        if d > 0 {
            if mx == r {
                h = ((g - b) / d).truncatingRemainder(dividingBy: 6)
            } else if mx == g {
                h = (b - r) / d + 2
            } else {
                h = (r - g) / d + 4
            }
            h *= 60
            if h < 0 { h += 360 }
        }
        return (h, mx > 0 ? d / mx : 0, mx)
    }

    private static func rgb(h: Float, s: Float, v: Float) -> SIMD3<Float> {
        var hue = h.truncatingRemainder(dividingBy: 360)
        if hue < 0 { hue += 360 }
        let c = v * s
        let x = c * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        let t: (Float, Float, Float)
        switch Int(hue / 60) {
        case 0: t = (c, x, 0)
        case 1: t = (x, c, 0)
        case 2: t = (0, c, x)
        case 3: t = (0, x, c)
        case 4: t = (x, 0, c)
        default: t = (c, 0, x)
        }
        return SIMD3(t.0 + m, t.1 + m, t.2 + m)
    }

    private static func hueShift(_ h: Float) -> Float {
        if h < 15 || h >= 330 { return -24 }
        if h < 70 { return 22 }
        if h < 120 { return 26 }
        if h < 190 { return 28 }
        if h < 250 { return -24 }
        if h < 300 { return -20 }
        return 22
    }

    static func extract(from image: UIImage) -> DropPalette? {
        guard let cg = image.cgImage else { return nil }
        let size = 48
        var raw = [UInt8](repeating: 0, count: size * size * 4)
        let drawn = raw.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: size,
                height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return nil }

        var bins: [Int: Bin] = [:]
        var valid = 0
        for i in stride(from: 0, to: raw.count, by: 4) {
            let a = Float(raw[i + 3]) / 255
            if a < 0.5 { continue }
            let r = min(Float(raw[i]) / 255 / a, 1)
            let g = min(Float(raw[i + 1]) / 255 / a, 1)
            let b = min(Float(raw[i + 2]) / 255 / a, 1)
            let (h, s, v) = hsv(of: r, g, b)
            if v < 0.16 || s < 0.18 { continue }
            valid += 1
            let key = min(Int(h / 15), 23) * 3 + (s < 0.4 ? 0 : (s < 0.7 ? 1 : 2))
            var bin = bins[key] ?? Bin()
            bin.n += 1
            bin.s += s
            bin.v += v
            let angle = h * .pi / 180
            bin.hx += cosf(angle)
            bin.hy += sinf(angle)
            bins[key] = bin
        }

        let neutral = valid < Int(Float(size * size) * 0.03)
        var picks: [Pick] = []
        if !neutral {
            let minCount = max(3, Int(Float(valid) * 0.012))
            let ranked = bins.values.filter { $0.n >= minCount }.map { bin -> (pick: Pick, score: Float) in
                let n = Float(bin.n)
                let s = bin.s / n
                let v = bin.v / n
                var h = atan2f(bin.hy, bin.hx) * 180 / .pi
                if h < 0 { h += 360 }
                return (Pick(h: h, s: s, v: v), n * powf(0.3 + s, 1.5) * (0.5 + 0.5 * v))
            }.sorted { $0.score > $1.score }
            for item in ranked where picks.count < 3 {
                if picks.allSatisfy({ hueDistance($0.h, item.pick.h) >= 30 }) { picks.append(item.pick) }
            }
        }

        var vivid: [Pick]
        if picks.isEmpty {
            vivid = [Pick(h: 215, s: 0.28, v: 0.95), Pick(h: 238, s: 0.3, v: 0.92), Pick(h: 195, s: 0.25, v: 1)]
        } else {
            vivid = picks.map {
                Pick(h: $0.h, s: clamp($0.s * 1.1 + 0.08, 0.5, 1), v: clamp(0.62 + 0.45 * $0.v, 0.7, 1))
            }
            let base = vivid[0]
            let shift = hueShift(base.h)
            let lavender = base.h >= 250 && base.h < 300
            let candidates = [
                Pick(h: base.h + shift, s: lavender ? base.s * 0.6 : base.s * 0.95, v: 1),
                Pick(h: base.h - shift * 0.7, s: base.s, v: 0.95),
                Pick(h: base.h + shift * 1.6, s: base.s * 0.85, v: 0.9)
            ]
            for candidate in candidates where vivid.count < 3 {
                if vivid.allSatisfy({ hueDistance($0.h, candidate.h) >= 18 }) { vivid.append(candidate) }
            }
            while vivid.count < 3 {
                vivid.append(Pick(h: base.h, s: base.s * 0.7, v: 1))
            }
        }

        let anchor = vivid[0].h
        let dark = neutral ? rgb(h: 220, s: 0.5, v: 0.14) : rgb(h: anchor, s: 0.8, v: 0.14)
        let light = neutral ? rgb(h: 215, s: 0.12, v: 1) : rgb(h: anchor, s: 0.3, v: 1)
        let mid = vivid.prefix(3).map { rgb(h: $0.h, s: $0.s, v: $0.v) }
        return DropPalette(colors: [dark] + mid + [light])
    }
}

private struct PaletteCache {
    private struct Stored: Codable {
        var keys: [String] = []
        var values: [String: [Float]] = [:]
    }

    private var stored = Stored()
    private let fileURL: URL
    private let limit = 300

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("drop-palettes.json")
        if let data = try? Data(contentsOf: fileURL), let file = try? JSONDecoder().decode(Stored.self, from: data) {
            stored = file
        }
    }

    func palette(for key: String) -> DropPalette? {
        guard let flat = stored.values[key], flat.count == 15 else { return nil }
        let colors = (0..<5).map { SIMD3<Float>(flat[$0 * 3], flat[$0 * 3 + 1], flat[$0 * 3 + 2]) }
        return DropPalette(colors: colors)
    }

    mutating func store(_ palette: DropPalette, for key: String) {
        stored.keys.removeAll { $0 == key }
        stored.keys.append(key)
        stored.values[key] = palette.colors.flatMap { [$0.x, $0.y, $0.z] }
        while stored.keys.count > limit {
            stored.values[stored.keys.removeFirst()] = nil
        }
        if let data = try? JSONEncoder().encode(stored) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

final class DropTheme {
    static let shared = DropTheme()
    static let didChange = Notification.Name("VillifeDropThemeDidChange")

    private var from: [SIMD3<Float>]
    private var to: [SIMD3<Float>]
    private var start: CFTimeInterval = 0
    private let duration: CFTimeInterval = 1.2
    private var activeKey = ""
    private var cache = PaletteCache()

    private init() {
        let base = DropPalette.fallback.colors.map(OKLab.fromRGB)
        from = base
        to = base
    }

    private func progress(at now: CFTimeInterval) -> Float {
        let k = Float(min(max((now - start) / duration, 0), 1))
        if k < 0.5 { return 4 * k * k * k }
        let t = -2 * k + 2
        return 1 - t * t * t / 2
    }

    private func blended(at now: CFTimeInterval) -> [SIMD3<Float>] {
        let e = progress(at: now)
        return (0..<from.count).map { from[$0] + (to[$0] - from[$0]) * e }
    }

    func colors(at now: CFTimeInterval) -> [SIMD3<Float>] {
        blended(at: now).map(OKLab.toRGB)
    }

    @MainActor
    func update(for url: URL?) async {
        guard let url else {
            activeKey = ""
            apply(.fallback)
            return
        }
        let key = url.absoluteString
        activeKey = key
        if let cached = cache.palette(for: key) {
            apply(cached)
            return
        }
        guard let image = await ArtworkStore.image(for: url), activeKey == key,
              let palette = PaletteExtractor.extract(from: image) else { return }
        cache.store(palette, for: key)
        apply(palette)
    }

    @MainActor
    private func apply(_ palette: DropPalette) {
        let now = CACurrentMediaTime()
        from = blended(at: now)
        to = palette.colors.map(OKLab.fromRGB)
        start = UIAccessibility.isReduceMotionEnabled ? now - duration : now
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}
