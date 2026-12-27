import AVFoundation
import AppKit
import SwiftUI

/// Plays a muted loop and crossfades when the video changes. Used on the desktop and in the app window.
final class LoopView: NSView {
    private(set) var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var front: AVPlayerLayer?
    private var ready: NSKeyValueObservation?
    private var url: URL?
    var playing = true { didSet { playing ? player?.play() : player?.pause() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layer?.backgroundColor = .black
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ new: URL) {
        guard new != url else { return }
        url = new
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: new))
        let next = AVPlayerLayer(player: player)
        next.videoGravity = .resizeAspectFill
        next.frame = bounds
        next.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        next.opacity = 0
        layer?.addSublayer(next)
        let old = front, oldPlayer = self.player
        front = next
        self.player = player
        if playing { player.play() } else { player.preroll(atRate: 1) }
        ready = next.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async {
                guard layer.opacity == 0 else { return }
                CATransaction.begin()
                CATransaction.setAnimationDuration(0.9)
                CATransaction.setCompletionBlock { oldPlayer?.pause(); old?.removeFromSuperlayer() }
                layer.opacity = 1
                CATransaction.commit()
            }
        }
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
        for w in windows { (w.contentView as? LoopView)?.playing = !paused && !locked && w.occlusionState.contains(.visible) }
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
            layer.sublayers?.filter { $0 is AVPlayerLayer }.forEach { video in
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
