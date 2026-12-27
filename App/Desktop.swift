import AVFoundation
import AppKit
import SwiftUI

/// The one video that is playing. The desktop and the app window both show this player, so they are always on the same frame.
enum Film {
    private static var url: URL?
    private static var player = AVQueuePlayer()
    private static var looper: AVPlayerLooper?
    private static var viewers = Set<ObjectIdentifier>()
    static var paused = false { didSet { update() } }

    static func player(for new: URL) -> AVQueuePlayer {
        guard new != url else { return player }
        url = new
        player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: new))
        update()
        return player
    }
    static func watch(_ view: LoopView, _ on: Bool) {
        if on { viewers.insert(ObjectIdentifier(view)) } else { viewers.remove(ObjectIdentifier(view)) }
        update()
    }
    private static func update() { !paused && !viewers.isEmpty ? player.play() : player.pause() }
}

/// Shows the film and crossfades when it changes. As `glass` it shows what the desktop behind it shows, wherever its window is.
final class LoopView: NSView {
    private let glass: Bool
    private var stages: [CALayer] = []  // one per display for glass, so a window across two displays matches both
    private var front: [AVPlayerLayer] = []
    private var ready: [NSKeyValueObservation] = []
    private var url: URL?
    private var observers: [Any] = []
    private var drag: (mouse: NSPoint, origin: NSPoint, link: CADisplayLink)?
    var playing = false { didSet { Film.watch(self, playing) } }

    init(frame: NSRect = .zero, glass: Bool = false) {
        self.glass = glass
        super.init(frame: frame)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layer?.backgroundColor = .black
        layer?.masksToBounds = true
        build()
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ new: URL) {
        guard new != url else { return }
        url = new
        let player = Film.player(for: new), old = front
        front = stages.map { stage in
            let next = AVPlayerLayer(player: player)
            next.videoGravity = .resizeAspectFill
            next.frame = stage.bounds
            next.opacity = 0
            stage.addSublayer(next)
            return next
        }
        ready = front.enumerated().map { i, layer in
            let before = i < old.count ? old[i] : nil
            return layer.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
                guard layer.isReadyForDisplay else { return }
                DispatchQueue.main.async {
                    guard layer.opacity == 0 else { return }
                    CATransaction.begin()
                    CATransaction.setAnimationDuration(before == nil ? 0 : 0.9)
                    CATransaction.setCompletionBlock { before?.player?.pause(); before?.removeFromSuperlayer() }
                    layer.opacity = 1
                    CATransaction.commit()
                }
            }
        }
    }

    // MARK: Lining up with the desktop

    private func build() {
        stages.forEach { $0.removeFromSuperlayer() }
        stages = (0..<(glass ? NSScreen.screens.count : 1)).map { _ in let s = CALayer(); s.masksToBounds = true; layer?.addSublayer(s); return s }
        front = []
        place()
        if let url { self.url = nil; show(url) }
    }

    private func place() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, stage) in stages.enumerated() {
            if glass, let window, i < NSScreen.screens.count { stage.frame = convert(window.convertFromScreen(NSScreen.screens[i].frame), from: nil) } else { stage.frame = bounds }
            stage.sublayers?.forEach { $0.frame = stage.bounds }
        }
        CATransaction.commit()
    }
    override func layout() { super.layout(); place() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        drag?.link.invalidate()
        drag = nil
        guard glass, let window else { return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: nil) { [weak self] _ in self?.place() },
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] n in
                self?.playing = (n.object as? NSWindow)?.occlusionState.contains(.visible) == true
            },
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.build() },
        ]
        place()
        playing = window.occlusionState.contains(.visible)
    }

    // The system moves a dragged window on its own and tells us late, so the picture would lag behind and wobble.
    // Moving the window ourselves at the start of a screen refresh puts both changes on the same frame.
    // shortcut: no tiling by dragging to a screen edge; the green button still tiles
    override func mouseDown(with event: NSEvent) { if glass { startDrag() } else { super.mouseDown(with: event) } }
    func startDrag() {
        guard let window, drag == nil, !window.styleMask.contains(.fullScreen) else { return }
        let link = displayLink(target: self, selector: #selector(step))
        drag = (NSEvent.mouseLocation, window.frame.origin, link)
        link.add(to: .main, forMode: .common)
    }
    @objc private func step() {
        guard let drag, let window else { return }
        let mouse = NSEvent.mouseLocation
        var to = NSPoint(x: drag.origin.x + mouse.x - drag.mouse.x, y: drag.origin.y + mouse.y - drag.mouse.y)
        if let room = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })?.visibleFrame { to.y = min(to.y, room.maxY - window.frame.height) }
        if to != window.frame.origin {
            window.setFrameOrigin(to)  // place() runs inside, through didMoveNotification
            CATransaction.flush()
        }
        if NSEvent.pressedMouseButtons & 1 == 0 { drag.link.invalidate(); self.drag = nil }
    }
}

/// One click-through window per display, above the system wallpaper and below the icons.
final class Desktop {
    private var windows: [NSWindow] = []
    private var url: URL?
    private var observers: [Any] = []
    private var locked = false
    var paused = false { didSet { refresh() } }
    /// True when the system wallpaper underneath is the same scene, so unlocking can melt into ours.
    var matchesLockScreen = false

    init() {
        let center = NotificationCenter.default, shared = DistributedNotificationCenter.default()
        observers = [
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.rebuild() },
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() },
            shared.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.lock(true) },
            shared.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.lock(false) },
        ]
    }

    func show(_ url: URL?) {
        let wasOff = self.url == nil
        self.url = url
        if url == nil || wasOff { rebuild() } else { views.forEach { $0.show(url!) } }
    }

    private var views: [LoopView] { windows.compactMap { $0.contentView as? LoopView } }

    private func rebuild() {
        views.forEach { $0.playing = false }  // stops watching the film
        windows.forEach { $0.orderOut(nil) }
        windows = []
        guard let url else { return }
        windows = NSScreen.screens.map { screen in
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .init(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.isOpaque = false
            w.backgroundColor = .clear
            w.setAccessibilityElement(false)
            let view = LoopView(frame: screen.frame)
            view.layer?.backgroundColor = .clear  // the user's wallpaper shows until the first frame is ready
            w.contentView = view
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
            view.show(url)
            return w
        }
        refresh()
    }

    /// Hidden desktops (full screen apps, lock screen, display off) cost nothing.
    private func refresh() {
        for w in windows { (w.contentView as? LoopView)?.playing = w.occlusionState.contains(.visible) }
        Film.paused = paused || locked
    }

    /// Unlocking: the scene arrives slightly closer and out of focus over the lock screen's picture, then settles.
    private func lock(_ on: Bool) {
        locked = on
        refresh()
        for w in windows {
            guard let layer = w.contentView?.layer else { continue }
            if on { if matchesLockScreen { w.alphaValue = 0 }; continue }
            let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            NSAnimationContext.runAnimationGroup { $0.duration = calm ? 0.6 : 0.9; w.animator().alphaValue = 1 }
            guard !calm, let blur = CIFilter(name: "CIGaussianBlur") else { continue }
            blur.name = "unlock"
            blur.setValue(0, forKey: kCIInputRadiusKey)
            layer.sublayers?.forEach { video in
                video.filters = [blur]
                let focus = CABasicAnimation(keyPath: "filters.unlock.inputRadius")
                focus.fromValue = 38
                focus.toValue = 0
                let zoom = CABasicAnimation(keyPath: "transform.scale")
                zoom.fromValue = 1.22
                zoom.toValue = 1
                let both = CAAnimationGroup()
                both.animations = [focus, zoom]
                both.duration = 2.0
                both.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                CATransaction.begin()
                CATransaction.setCompletionBlock { video.filters = nil }  // a filter costs power even at zero
                video.add(both, forKey: "unlock")
                CATransaction.commit()
            }
        }
    }
}
