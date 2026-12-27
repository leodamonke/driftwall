import AVFoundation
import AppKit
import IOSurface
import os

let log = Logger(subsystem: Shared.appID, category: "wallpaper")

enum Mode: String { case desktop = "default", locked, idle }

/// One picture macOS is showing: the desktop of a display, its lock screen, or the screensaver.
/// All calls happen on the main queue. Only IOSurface-backed content reaches the screen from here,
/// so video goes through AVSampleBufferDisplayLayer and the bubbles are drawn into IOSurfaces.
final class Surface {
    let context: CAContext
    private let root = CALayer(), bubble = CALayer(), video = AVSampleBufferDisplayLayer()
    private let clock: CMTimebase
    private let scale: CGFloat
    private var url: URL?
    private var asset: AVURLAsset?
    private var output: AVAssetReaderTrackOutput?
    private var reader: AVAssetReader?
    private var offset = CMTime.zero, end = CMTime.zero
    private var slowdown: Timer?
    private(set) var mode = Mode.desktop

    init?(display: UInt32?, size: CGSize, scale: CGFloat) {
        guard let context = CAContext.remoteContext(options: display.map { ["displayId": $0] }), context.contextId != 0 else { return nil }
        self.context = context
        self.scale = scale
        var made: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &made)
        clock = made!
        video.controlTimebase = clock
        video.videoGravity = .resizeAspectFill
        video.preventsDisplaySleepDuringVideoPlayback = false
        bubble.opacity = 0
        for layer in [root, video, bubble] { layer.contentsScale = scale }
        root.addSublayer(video)
        root.addSublayer(bubble)
        resize(size)
        context.layer = root
        reload()
    }

    func resize(_ size: CGSize) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.frame = CGRect(origin: .zero, size: size)
        video.frame = root.bounds
        bubble.frame = root.bounds
        CATransaction.commit()
        CATransaction.flush()
    }

    // MARK: Video

    /// Picks up the scene the app chose. Keeps the old one when the new file can't be opened.
    func reload() {
        guard let name = Shared.read()?.video else { log.error("no scene chosen"); return }
        let new = Shared.folder.appending(path: name)
        if new != url, FileManager.default.isReadableFile(atPath: new.path) {
            url = new
            asset = AVURLAsset(url: new)
            restart()
        }
        drawBubble()
    }

    private func restart() {
        let renderer = video.sampleBufferRenderer
        renderer.stopRequestingMediaData()
        renderer.flush()
        reader?.cancelReading()
        CMTimebaseSetTime(clock, time: .zero)
        offset = .zero
        end = .zero
        guard openReader() else { return }
        renderer.requestMediaDataWhenReady(on: .main) { [weak self] in self?.feed() }
        feed()
    }

    private func openReader() -> Bool {
        // synchronous on purpose: these are small local files and macOS is waiting for a picture
        guard let asset, let track = asset.tracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: asset) else {
            log.error("cannot open the video")
            return false
        }
        let o = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        o.alwaysCopiesSampleData = false
        r.add(o)
        guard r.startReading() else { log.error("cannot read: \(String(describing: r.error))"); return false }
        (reader, output) = (r, o)
        return true
    }

    private func feed() {
        let renderer = video.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { restart(); return }
        var opened = 0
        while renderer.isReadyForMoreMediaData {
            guard let sample = output?.copyNextSampleBuffer() else {
                offset = end  // next loop continues on the same clock, so there is no gap
                opened += 1
                guard opened < 2, openReader() else { renderer.stopRequestingMediaData(); return }
                continue
            }
            guard CMSampleBufferGetNumSamples(sample) > 0, let timed = shift(sample) else { continue }
            end = max(end, timed.presentationTimeStamp + (timed.duration.isNumeric ? timed.duration : .zero))
            renderer.enqueue(timed)
        }
    }

    private func shift(_ sample: CMSampleBuffer) -> CMSampleBuffer? {
        guard var timing = try? sample.sampleTimingInfos() else { return nil }
        for i in timing.indices {
            timing[i].presentationTimeStamp = timing[i].presentationTimeStamp + offset
            if timing[i].decodeTimeStamp.isValid { timing[i].decodeTimeStamp = timing[i].decodeTimeStamp + offset }
        }
        return try? CMSampleBuffer(copying: sample, withNewTiming: timing)
    }

    // MARK: Mode

    func set(_ new: Mode, awake: Bool) {
        log.info("mode \(new.rawValue, privacy: .public) awake \(awake)")
        let changed = new != mode
        mode = new
        slowdown?.invalidate()
        if new != .desktop, awake {
            CMTimebaseSetRate(clock, rate: 1)
        } else if awake, CMTimebaseGetRate(clock) > 0 {
            // back on the desktop: glide to a stop instead of freezing
            var rate = CMTimebaseGetRate(clock)
            slowdown = .scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [clock] t in
                rate -= 1 / 60
                CMTimebaseSetRate(clock, rate: max(rate, 0))
                if rate <= 0 { t.invalidate() }
            }
        } else { CMTimebaseSetRate(clock, rate: 0) }
        if changed { drawBubble() }
    }

    private func drawBubble() {
        let file = Shared.bubbles(mode == .locked ? "lock" : "saver")
        let written = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        // the app redraws them every few minutes; old ones mean the app is not running and the numbers are stale
        guard mode != .desktop, let written, written.timeIntervalSinceNow > -3600,
              let all = (try? Data(contentsOf: file)).flatMap({ try? PropertyListDecoder().decode([Shared.Bubble].self, from: $0) })
        else { bubble.opacity = 0; CATransaction.flush(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubble.sublayers = all.compactMap { b in
            guard let source = CGImageSourceCreateWithData(b.png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let surface = surface(from: image) else { return nil }
            let layer = CALayer()
            let size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)  // the app draws at 2x
            layer.contentsScale = scale
            layer.contents = surface
            layer.frame = CGRect(origin: CGPoint(x: b.x * (root.bounds.width - size.width), y: b.y * (root.bounds.height - size.height)), size: size)
            return layer
        }
        CATransaction.commit()
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.8)
        bubble.opacity = 1
        CATransaction.commit()
        CATransaction.flush()
    }

    // MARK: Still, used by macOS while it switches between screens

    func still() async -> IOSurface? {
        guard let asset else { return nil }
        let length = asset.duration
        var now = CMTimebaseGetTime(clock)
        if length > .zero { while now >= length { now = now - length } }
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        return (try? await g.image(at: now)).flatMap { surface(from: $0.image) }
    }

    private func surface(from image: CGImage) -> IOSurface? {
        guard let s = IOSurface(properties: [.width: image.width, .height: image.height, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA]) else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        s.lock(options: [], seed: nil)
        defer { s.unlock(options: [], seed: nil) }
        guard let c = CGContext(data: s.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: s.bytesPerRow, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        if let p = space.copyPropertyList() { IOSurfaceSetValue(s, "IOSurfaceColorSpace" as CFString, p) }
        return s
    }

    func stop() {
        slowdown?.invalidate()
        video.sampleBufferRenderer.stopRequestingMediaData()
        reader?.cancelReading()
        context.layer = CALayer()
    }
}
