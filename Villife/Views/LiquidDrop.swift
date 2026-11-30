import MetalKit
import SwiftUI
import UIKit
import simd

enum DropShader {
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct DropU {
        float2 res;
        float phase;
        float pad;
        float4 p0;
        float4 p1;
        float4 p2;
        float4 p3;
        float4 p4;
    };

    struct DropOut {
        float4 position [[position]];
    };

    vertex DropOut dropVertex(uint vid [[vertex_id]]) {
        float2 pts[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
        DropOut o;
        o.position = float4(pts[vid], 0.0, 1.0);
        return o;
    }

    constant float kR = 0.29;
    constant float kHM = 0.17;

    float2 ctr(float ph) {
        return float2(0.055 * sin(ph) + 0.025 * sin(3.0 * ph + 1.0), 0.04 * cos(2.0 * ph) + 0.02 * cos(ph + 0.6));
    }

    float rad(float a, float ph) {
        return kR * (1.0
            + 0.070 * sin(2.0 * a + ph + 1.3)
            + 0.055 * sin(3.0 * a - 2.0 * ph + 0.4)
            + 0.035 * sin(5.0 * a + 3.0 * ph + 2.1)
            + 0.018 * sin(7.0 * a - ph + 0.9));
    }

    float qf(float2 p, float ph) {
        float2 d = p - ctr(ph);
        return length(d) / rad(atan2(d.y, d.x), ph);
    }

    float hf(float q) {
        if (q >= 1.0) { return 0.0; }
        return kHM * pow(max(1.0 - pow(q, 2.2), 0.0), 0.55);
    }

    float3 bgc(float2 p, float ph, constant DropU &u) {
        float3 c0 = u.p0.xyz;
        float3 c1 = u.p1.xyz;
        float3 c2 = u.p2.xyz;
        float3 c3 = u.p3.xyz;
        float3 c4 = u.p4.xyz;
        float3 c = mix(c0 * 0.8, c0 * 1.9, smoothstep(-0.6, 0.6, p.y * 0.9 - p.x * 0.5 + 0.1));
        float2 o1 = float2(-0.42, 0.22) + 0.07 * float2(sin(ph + 0.3), cos(ph));
        float2 o2 = float2(0.45, -0.2) + 0.07 * float2(cos(ph + 1.0), sin(2.0 * ph));
        float2 o3 = float2(0.05, 0.42) + 0.05 * float2(sin(2.0 * ph), cos(ph + 2.0));
        float2 o4 = float2(-0.1, -0.38) + 0.06 * float2(cos(ph), sin(ph + 0.5));
        c += c1 * exp(-dot(p - o1, p - o1) * 7.0) * 0.85;
        c += c2 * exp(-dot(p - o2, p - o2) * 8.0) * 0.8;
        c += c3 * exp(-dot(p - o3, p - o3) * 14.0) * 0.55;
        c += mix(c1, c2, 0.5) * exp(-dot(p - o4, p - o4) * 10.0) * 0.6;
        float l1 = pow(abs(sin((p.x * 0.8 + p.y * 0.55) * 11.0 + ph)), 48.0);
        float l2 = pow(abs(sin((p.x * -0.5 + p.y * 0.9) * 7.0 - ph + 1.0)), 64.0);
        c += mix(c4, c1, 0.5) * l1 * 0.16 + mix(c4, c3, 0.5) * l2 * 0.13;
        return c;
    }

    fragment float4 dropFragment(DropOut in [[stage_in]], constant DropU &u [[buffer(0)]]) {
        float2 res = u.res;
        float2 fc = float2(in.position.x, res.y - in.position.y);
        float un = sqrt(res.x * res.y);
        float2 p = (fc - 0.5 * res) / un;
        float ph = u.phase;
        float2 c0p = ctr(ph);
        float2 d = p - c0p;
        float q = qf(p, ph);

        float3 c1 = u.p1.xyz;
        float3 c2 = u.p2.xyz;
        float3 c3 = u.p3.xyz;
        float3 c4 = u.p4.xyz;

        float3 L = normalize(float3(0.62 * cos(ph + 0.8), 0.62 * sin(ph + 0.8) + 0.25, 0.75));
        float3 L2 = normalize(float3(-0.5 * cos(ph + 0.8) + 0.1, -0.5 * sin(ph + 0.8) - 0.2, 0.8));

        float qs = qf(p + float2(0.0, 0.035), ph);
        float shadow = exp(-max(qs - 1.0, 0.0) * 7.0) * 0.35;
        float2 dn = d / max(length(d), 1e-4);
        float3 colOut = bgc(p, ph, u) * (1.0 - shadow)
            + c2 * exp(-max(q - 1.0, 0.0) * 16.0) * clamp(dot(dn, -normalize(L.xy)), 0.0, 1.0) * 0.22;

        float aa = 1.6 / (kR * un);
        float m = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, q);
        float3 col = colOut;

        if (q < 1.05) {
            float h = hf(q);
            float e = 1.2 / un;
            float2 g = float2(
                hf(qf(p + float2(e, 0.0), ph)) - hf(qf(p - float2(e, 0.0), ph)),
                hf(qf(p + float2(0.0, e), ph)) - hf(qf(p - float2(0.0, e), ph))
            ) / (2.0 * e);
            g *= min(1.0, 2.6 / max(length(g), 1e-4));
            float3 n = normalize(float3(-g, 1.0));

            float3 rd = refract(float3(0.0, 0.0, -1.0), n, 1.0 / 1.5);
            float depth = 0.03 + h * 1.1;
            float2 off = rd.xy / max(-rd.z, 0.3) * depth * 1.5;
            float dome = max(1.0 - q * q, 0.0);
            float2 lens = (c0p - p) * 0.2 * dome;
            float ca = 0.07;
            float3 refr = float3(
                bgc(p + lens + off * (1.0 + ca), ph, u).r,
                bgc(p + lens + off, ph, u).g,
                bgc(p + lens + off * (1.0 - ca), ph, u).b
            );

            float th = h / kHM;
            float fl = 0.5 + 0.5 * sin(p.x * 4.0 + p.y * 3.0 + ph + 1.3 * sin(p.y * 5.0 - 2.0 * ph));
            float f2 = 0.5 + 0.5 * sin(p.x * 3.0 - p.y * 4.0 - 2.0 * ph + 0.7);
            float3 tint = mix(mix(c1, c2, fl), c3, 0.55 * f2);

            float3 ci = refr * mix(float3(1.0), tint * 1.7, 0.30 * (0.4 + 0.6 * th)) + tint * (0.05 + 0.08 * th);

            float fr = pow(max(1.0 - n.z, 0.0), 2.6);
            float3 V = float3(0.0, 0.0, 1.0);
            float nh = max(dot(n, normalize(L + V)), 0.0);
            float nh2 = max(dot(n, normalize(L2 + V)), 0.0);
            float sp = pow(nh, 110.0) * 1.4 + pow(nh, 16.0) * 0.12;
            float sp2 = pow(nh2, 70.0) * 0.8;

            float3 rf = reflect(-V, n);
            float2 ec = float2(0.55 * cos(ph + 2.0), 0.5 * sin(ph + 2.0));
            float env = exp(-dot(rf.xy - ec, rf.xy - ec) * 6.0) + pow(abs(sin(rf.x * 5.0 + rf.y * 3.0 + ph)), 24.0) * 0.35;
            float3 envCol = mix(c4, c2, 0.5 + 0.5 * sin(rf.x * 3.0 + ph)) * 1.1;

            ci += mix(c4, float3(1.0), 0.35) * fr * 0.5;
            ci += envCol * env * (0.12 + 0.88 * fr) * 0.55;
            ci += mix(float3(0.92), c4, 0.3) * sp + mix(float3(0.85), c3, 0.45) * sp2;
            ci += mix(c4, float3(1.0), 0.4) * exp(-(1.0 - q) * 55.0) * 0.35;
            ci *= mix(0.72, 1.0, smoothstep(0.0, 0.18, 1.0 - q));

            col = mix(colOut, ci, m);
        }

        col = 1.0 - exp(-col * 1.25);
        col += (fract(sin(dot(fc, float2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
        return float4(col, 1.0);
    }
    """#
}

struct DropUniforms {
    var res: SIMD2<Float>
    var phase: Float
    var pad: Float = 0
    var p0: SIMD4<Float>
    var p1: SIMD4<Float>
    var p2: SIMD4<Float>
    var p3: SIMD4<Float>
    var p4: SIMD4<Float>
}

final class DropGPU {
    static let shared: DropGPU? = DropGPU()

    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: DropShader.source, options: nil),
              let vertex = library.makeFunction(name: "dropVertex"),
              let fragment = library.makeFunction(name: "dropFragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }
}

final class DropMTKView: MTKView {
    var onWindowChange: ((Bool) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindowChange?(window != nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let longest = max(bounds.width, bounds.height, 1)
        let cap: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 1500 : 1100
        let factor = min(traitCollection.displayScale, cap / longest)
        let size = CGSize(
            width: max((bounds.width * factor).rounded(), 2),
            height: max((bounds.height * factor).rounded(), 2)
        )
        if drawableSize != size { drawableSize = size }
    }
}

final class DropRenderer: NSObject, MTKViewDelegate {
    private static let period: Double = 72
    private static let staticPhase: Float = 1.1

    private let gpu: DropGPU
    private weak var view: DropMTKView?
    private var tokens: [NSObjectProtocol] = []
    private var attached = false
    private var foreground: Bool

    init(gpu: DropGPU, view: DropMTKView) {
        self.gpu = gpu
        self.view = view
        foreground = UIApplication.shared.applicationState != .background
        super.init()
        view.device = gpu.device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.autoResizeDrawable = false
        view.isUserInteractionEnabled = false
        view.delegate = self
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        applyFrameRate()

        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.foreground = false
            self?.refreshMode()
        })
        tokens.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.foreground = true
            self?.refreshMode()
        })
        tokens.append(center.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshMode()
        })
        tokens.append(center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.applyFrameRate()
        })
        tokens.append(center.addObserver(forName: DropTheme.didChange, object: nil, queue: .main) { [weak self] _ in
            if UIAccessibility.isReduceMotionEnabled { self?.view?.setNeedsDisplay() }
        })
    }

    deinit {
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func setAttached(_ value: Bool) {
        attached = value
        refreshMode()
    }

    private func applyFrameRate() {
        view?.preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
    }

    private func refreshMode() {
        guard let view else { return }
        let shouldRun = attached && foreground
        if UIAccessibility.isReduceMotionEnabled {
            view.enableSetNeedsDisplay = true
            view.isPaused = true
            if shouldRun { view.setNeedsDisplay() }
        } else {
            view.enableSetNeedsDisplay = false
            view.isPaused = !shouldRun
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if UIAccessibility.isReduceMotionEnabled { view.setNeedsDisplay() }
    }

    func draw(in view: MTKView) {
        guard foreground,
              let drawable = view.currentDrawable,
              let pass = view.currentRenderPassDescriptor,
              let buffer = gpu.queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        let size = view.drawableSize
        let phase: Float = UIAccessibility.isReduceMotionEnabled
            ? Self.staticPhase
            : Float(now.truncatingRemainder(dividingBy: Self.period) / Self.period * 2 * .pi)
        let colors = DropTheme.shared.colors(at: now)
        var uniforms = DropUniforms(
            res: SIMD2(Float(size.width), Float(size.height)),
            phase: phase,
            p0: SIMD4(colors[0], 0),
            p1: SIMD4(colors[1], 0),
            p2: SIMD4(colors[2], 0),
            p3: SIMD4(colors[3], 0),
            p4: SIMD4(colors[4], 0)
        )
        encoder.setRenderPipelineState(gpu.pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<DropUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

struct DropMetalView: UIViewRepresentable {
    let gpu: DropGPU

    final class Coordinator {
        var renderer: DropRenderer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> DropMTKView {
        let view = DropMTKView(frame: .zero, device: gpu.device)
        let renderer = DropRenderer(gpu: gpu, view: view)
        context.coordinator.renderer = renderer
        view.onWindowChange = { [weak renderer] attached in renderer?.setAttached(attached) }
        return view
    }

    func updateUIView(_ uiView: DropMTKView, context: Context) {}
}

struct DropFallbackView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: UIAccessibility.isReduceMotionEnabled)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let colors = DropTheme.shared.colors(at: CACurrentMediaTime()).map {
                Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z))
            }
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                ZStack {
                    colors[0].opacity(1)
                    blob(colors[1], side * 0.9)
                        .offset(x: cos(t / 11) * side * 0.18, y: sin(t / 13) * side * 0.2)
                    blob(colors[2], side * 0.8)
                        .offset(x: sin(t / 9) * side * 0.22, y: cos(t / 12) * side * 0.18)
                    blob(colors[3], side * 0.6)
                        .offset(x: cos(t / 14 + 1) * side * 0.25, y: sin(t / 10 + 2) * side * 0.25)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
            }
        }
    }

    private func blob(_ color: Color, _ size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.85), color.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }
}

struct LiquidDropBackground: View {
    var body: some View {
        Group {
            if let gpu = DropGPU.shared {
                DropMetalView(gpu: gpu)
            } else {
                DropFallbackView()
            }
        }
        .overlay {
            ZStack {
                EllipticalGradient(
                    stops: [
                        .init(color: .clear, location: 0.45),
                        .init(color: Color(red: 0.016, green: 0.024, blue: 0.086).opacity(0.45), location: 1)
                    ],
                    center: .center
                )
                Color(red: 0.016, green: 0.024, blue: 0.086).opacity(0.16)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
