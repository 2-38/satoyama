import SwiftUI
import MetalKit

struct VillageFrame {
    let id: UUID
    let world: World
    let region: Region?
    let seed: UInt64
    let camera: Camera
    let framing: AnimalFraming?
    let visit: HouseVisit?
    let preview: F
    let sculptPreviewMode: Int
    let airborne: Bool
    let voyage: SpaceVoyage?
    let daylight: Bool
    let fraction: Float
    let timestamp: Double
}

/// One Metal owner and a one-place mailbox. When the GPU is busy, a newer
/// camera position supersedes the queued frame. No simulation ticks are lost.
private final class VillagePainter: @unchecked Sendable {
    private let gate = NSCondition()
    private let layer: CAMetalLayer
    private let device: MTLDevice
    private var queued: VillageFrame?
    private var stopped = false
    private var foreground = false
    private let aim: @MainActor @Sendable (Camera, AnimalFraming) -> Void
    private let notify: @MainActor @Sendable (UUID?, String?) -> Void

    init(_ layer: CAMetalLayer, device: MTLDevice,
         aim: @escaping @MainActor @Sendable (Camera, AnimalFraming) -> Void,
         notify: @escaping @MainActor @Sendable (UUID?, String?) -> Void) {
        self.layer = layer
        self.device = device
        self.aim = aim
        self.notify = notify
        ReplayWorker.run("mobile.paint", quality: .userInitiated) { [self] in
            do { try run() }
            catch {
                #if DEBUG || MOBILE_STUDY
                print("Metal", error)
                #endif
                DispatchQueue.main.async { [notify] in
                    notify(nil, "景色を描けませんでした。端末を再起動して、もう一度お試しください。")
                }
            }
        }
    }

    func setActive(_ value: Bool, stop: Bool = false) {
        gate.lock()
        foreground = value
        stopped = stopped || stop
        if !value { queued = nil }
        gate.signal()
        gate.unlock()
    }

    func offer(_ frame: VillageFrame) {
        gate.lock()
        if foreground && !stopped {
            queued = frame
            gate.signal()
        }
        gate.unlock()
    }

    private func next() -> VillageFrame? {
        gate.lock()
        defer { gate.unlock() }
        while !stopped && queued == nil { gate.wait() }
        defer { queued = nil }
        return stopped ? nil : queued
    }

    // Serialize the last foreground submission with resign-active. Metal may
    // complete it later, but it must have been scheduled before we suspend.
    private func present(_ buffer: MTLCommandBuffer, on drawable: CAMetalDrawable) -> Bool {
        gate.lock()
        defer { gate.unlock() }
        guard foreground && !stopped else { return false }
        buffer.present(drawable)
        buffer.commit()
        buffer.waitUntilScheduled()
        return true
    }

    private func run() throws {
        var painter: Renderer?
        var loaded: UUID?
        var lastTime = 0.0
        var entry: (AnimalFraming, Camera)?
        while let frame = next() {
            try autoreleasepool {
                if painter == nil {
                    painter = try Renderer(device)
                    painter?.depthOfField = false
                    painter?.showLandscape = true
                }
                guard let renderer = painter else { return }
                let changed = loaded != frame.id
                if changed {
                    renderer.region(frame.region, frame.seed)
                    lastTime = frame.timestamp
                }
                guard let drawable = layer.nextDrawable() else {
                    // A paused scene may have no later input to trigger a
                    // retry after resizing or temporarily losing the surface.
                    DispatchQueue.main.async { [notify] in notify(nil, nil) }
                    return
                }
                renderer.visiting = frame.visit
                renderer.preview = frame.preview
                renderer.sculptPreviewMode = frame.sculptPreviewMode
                renderer.airborne = frame.airborne
                renderer.voyage = frame.voyage
                renderer.steadyDaylight = frame.daylight
                renderer.camera = frame.camera
                if let request = frame.framing, let animal = frame.world.ecology.animals.first(where: { $0.id == request.id }) {
                    if entry?.0 != request {
                        let target = renderer.wildlifeLens(animal, frame.world, framing: request.scale)
                        entry = (request, target)
                        DispatchQueue.main.async { [aim] in aim(target, request) }
                    }
                    if let target = entry?.1 {
                        renderer.camera.yaw = target.yaw
                        renderer.camera.pitch = target.pitch
                    }
                }
                renderer.fraction = frame.fraction
                let elapsed = Float(max(0, min(0.25, frame.timestamp - lastTime)))
                let command = renderer.draw(frame.world, drawable.texture, weatherFadeStep: elapsed)
                guard present(command, on: drawable) else { return }
                command.waitUntilCompleted()
                if let error = command.error { throw error }
                lastTime = frame.timestamp
                loaded = frame.id
                #if MOBILE_STUDY && targetEnvironment(simulator)
                DispatchQueue.main.async { [stamp = frame.timestamp] in
                    VillageWalkthrough.frameCompleted(stamp)
                }
                #endif
                if changed {
                    DispatchQueue.main.async { [notify, id = frame.id] in notify(id, nil) }
                }
            }
        }
    }
}

struct VillageView: UIViewRepresentable {
    let game: MobileGame
    let active: Bool

    func makeUIView(context: Context) -> VillageCanvas { VillageCanvas(game) }
    func updateUIView(_ view: VillageCanvas, context: Context) { view.activate(active) }
    static func dismantleUIView(_ view: VillageCanvas, coordinator: ()) { view.stop() }
}

@MainActor
final class VillageCanvas: UIView, UIGestureRecognizerDelegate {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metal: CAMetalLayer { layer as! CAMetalLayer }
    private weak var game: MobileGame?
    private var painter: VillagePainter?
    private var link: CADisplayLink?
    private var active = false
    private let rotate = UIPanGestureRecognizer()
    private let move = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let select = UITapGestureRecognizer()

    init(_ game: MobileGame) {
        self.game = game
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.16, green: 0.29, blue: 0.31, alpha: 1)
        isMultipleTouchEnabled = true
        guard let device = MTLCreateSystemDefaultDevice() else {
            DispatchQueue.main.async { game.rendered(nil, error: "この端末ではMetalを利用できません。") }
            return
        }
        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        metal.framebufferOnly = true
        metal.maximumDrawableCount = 2
        metal.allowsNextDrawableTimeout = true
        painter = VillagePainter(metal, device: device, aim: { [weak game] angle, request in
            game?.accept(angle, for: request)
        }) { [weak game] id, error in
            game?.rendered(id, error: error)
        }
        rotate.maximumNumberOfTouches = 1
        move.minimumNumberOfTouches = 2
        move.maximumNumberOfTouches = 2
        for gesture in [rotate, move, pinch, select] as [UIGestureRecognizer] {
            gesture.addTarget(self, action: #selector(handle(_:)))
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(resign),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
                                               name: .NSProcessInfoPowerStateDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
                                               name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func resign() { activate(false) }

    func activate(_ value: Bool) {
        guard active != value else { return }
        active = value
        painter?.setActive(value)
        if value {
            let display = CADisplayLink(target: self, selector: #selector(drawFrame(_:)))
            link = display
            applyPowerState()
            display.add(to: .main, forMode: .common)
        } else {
            link?.invalidate()
            link = nil
        }
    }

    func stop() {
        activate(false)
        painter?.setActive(false, stop: true)
        painter = nil
        NotificationCenter.default.removeObserver(self)
    }

    private var savingPower: Bool {
        let process = ProcessInfo.processInfo
        return process.isLowPowerModeEnabled || process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    @objc nonisolated private func powerChanged() {
        Task { @MainActor [weak self] in self?.applyPowerState() }
    }

    private func applyPowerState() {
        link?.preferredFramesPerSecond = savingPower ? 15 : 30
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let budget: CGFloat = savingPower ? 650_000 : 1_500_000
        let scale = min(traitCollection.displayScale, sqrt(budget / (size.width * size.height)))
        let pixels = CGSize(width: max(2, (size.width * scale).rounded()),
                            height: max(2, (size.height * scale).rounded()))
        if metal.drawableSize != pixels {
            metal.drawableSize = pixels
            game?.invalidateSurface()
        }
    }

    var viewport: P { P(Float(bounds.width), Float(bounds.height)) }

    @objc private func drawFrame(_ sender: CADisplayLink) {
        guard active, window != nil, bounds.width > 1, bounds.height > 1,
              let frame = game?.frame(at: sender.timestamp, size: viewport) else { return }
        painter?.offer(frame)
    }

    func gestureRecognizer(_ a: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
        (a === move && b === pinch) || (a === pinch && b === move)
    }

    @objc private func handle(_ gesture: UIGestureRecognizer) {
        guard active, let game else { return }
        if gesture === select, gesture.state == .ended {
            let tap = select.location(in: self)
            let p = P(Float(tap.x), Float(tap.y))
            if game.sculptMode != nil {
                game.sculptStroke(at: p, began: true, ended: false)
                game.sculptStroke(at: p, began: false, ended: true)
            } else {
                game.tap(p)
            }
        } else if gesture === rotate, game.sculptMode != nil {
            let loc = rotate.location(in: self)
            let p = P(Float(loc.x), Float(loc.y))
            switch rotate.state {
            case .began: game.sculptStroke(at: p, began: true, ended: false)
            case .changed: game.sculptStroke(at: p, began: false, ended: false)
            case .ended, .cancelled, .failed: game.sculptStroke(at: p, began: false, ended: true)
            default: break
            }
        } else if gesture.state == .changed {
            if let pan = gesture as? UIPanGestureRecognizer {
                let delta = pan.translation(in: self)
                pan.setTranslation(.zero, in: self)
                game.drag(P(Float(delta.x), Float(delta.y)), move: pan === move)
            } else if gesture === pinch {
                game.zoom(Float(pinch.scale))
                pinch.scale = 1
            }
        }
    }
}
