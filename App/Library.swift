import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import AppKit

let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Driftwall"

/// The light a nature scene is shown in.
enum Mood: String, CaseIterable, Codable { case dawn, day, dusk, night
    var title: String { ["dawn": "Sunrise", "day": "Day", "dusk": "Sunset", "night": "Night"][rawValue]! }
    var icon: String { ["dawn": "sunrise.fill", "day": "sun.max.fill", "dusk": "sunset.fill", "night": "moon.stars.fill"][rawValue]! }
}

/// The hour each light begins. The user can change them.
struct Schedule: Codable, Equatable {
    var dawn = 6, day = 9, dusk = 18, night = 21
    /// The light whose start was passed last, going round midnight.
    func mood(hour: Int) -> Mood {
        let starts = [(dawn, Mood.dawn), (day, .day), (dusk, .dusk), (night, .night)].sorted { $0.0 < $1.0 }
        return (starts.last { $0.0 <= hour } ?? starts.last!).1
    }
    static func selfTest() {
        let s = Schedule()
        precondition([0, 5, 6, 9, 17, 18, 21, 23].map(s.mood) == [.night, .night, .dawn, .day, .day, .dusk, .night, .night])
        precondition(Schedule(dawn: 6, day: 9, dusk: 18, night: 0).mood(hour: 23) == .dusk)
    }
}

enum Kind: String, Codable, CaseIterable { case nature = "Nature", ocean = "Ocean", city = "City", space = "Space", style = "Style", claude = "Claude", ai = "AI", mine = "Mine" }

struct Scene: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    var kind = Kind.mine
    var moods = false

    /// `mood` only matters for scenes rendered in all four lights.
    func url(_ mood: Mood = .day) -> URL {
        if kind == .mine || id.hasPrefix("Private/") { return Library.folder.appending(path: "\(id).mov") }
        let wanted = file(mood)
        // a light that isn't here yet borrows another one
        return Self.find(wanted) ?? files.lazy.compactMap(Self.find).first ?? Downloads.folder.appending(path: wanted)
    }

    private func file(_ mood: Mood) -> String { "\(id)\(moods ? "-\(mood.rawValue)" : "").mov" }
    /// Empty for the user's own videos.
    var files: [String] { kind == .mine || id.hasPrefix("Private/") ? [] : moods ? Mood.allCases.map(file) : [file(.day)] }
    var missing: [String] { files.filter { Self.find($0) == nil } }
    var bundled: Bool { files.allSatisfy { FileManager.default.fileExists(atPath: Self.inside($0).path) } }
    /// Something to show, even if not in every light.
    var playable: Bool { files.isEmpty || missing.count < files.count }

    private static func inside(_ name: String) -> URL { Bundle.main.resourceURL!.appending(path: "Videos/\(name)") }
    private static func find(_ name: String) -> URL? {
        [inside(name), Downloads.folder.appending(path: name)].first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func poster(_ mood: Mood) -> CGImage? {
        guard !files.isEmpty, let source = CGImageSourceCreateWithURL(Bundle.main.resourceURL!.appending(path: "Backgrounds/\(file(mood).dropLast(4)).jpg") as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func thumbnail(_ mood: Mood) async -> CGImage? {
        if let picture = poster(mood) { return picture }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: url(mood)))
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 640, height: 640)
        return try? await g.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
    }
}

enum Library {
    static let folder = URL.applicationSupportDirectory.appending(path: Shared.appID)

    static let builtIn: [Scene] = [
        .init(id: "aurora", title: "Aurora", kind: .nature), .init(id: "ridgeline", title: "Ridgeline", kind: .nature, moods: true), .init(id: "cloudline", title: "Cloudline", kind: .nature, moods: true),
        .init(id: "snowfall", title: "Snowfall", kind: .nature, moods: true), .init(id: "fireflies", title: "Fireflies", kind: .nature), .init(id: "lanterns", title: "Lanterns", kind: .nature),
        .init(id: "canyon", title: "Canyon Flight", kind: .nature), .init(id: "village", title: "Block Village", kind: .nature), .init(id: "watermill", title: "Water Mill", kind: .nature),
        .init(id: "tide", title: "Tide", kind: .ocean, moods: true), .init(id: "abyss", title: "Abyss", kind: .ocean), .init(id: "koi", title: "Koi Pond", kind: .ocean),
        .init(id: "jellyfish", title: "Jellyfish", kind: .ocean), .init(id: "island", title: "Lighthouse Island", kind: .ocean), .init(id: "reef", title: "Paper Reef", kind: .ocean),
        .init(id: "sketch", title: "Sketchbook Whale", kind: .ocean), .init(id: "treasure", title: "Treasure Map", kind: .ocean),
        .init(id: "rain", title: "Rainy Window", kind: .city), .init(id: "neon", title: "Neon Drive", kind: .city), .init(id: "train", title: "Night Train", kind: .city),
        .init(id: "pixels", title: "Pixel City", kind: .city), .init(id: "toycity", title: "Toy City", kind: .city), .init(id: "cafe", title: "Corner Café", kind: .city),
        .init(id: "warp", title: "Warp", kind: .space), .init(id: "planet", title: "Ringed Planet", kind: .space), .init(id: "galaxy", title: "Galaxy", kind: .space), .init(id: "moonbase", title: "Moon Base", kind: .space),
        .init(id: "lava", title: "Lava", kind: .style), .init(id: "silk", title: "Silk", kind: .style), .init(id: "contour", title: "Contours", kind: .style),
        .init(id: "blocks", title: "Blocks", kind: .style), .init(id: "line", title: "Rising Line", kind: .style), .init(id: "lineart", title: "White Lines", kind: .style), .init(id: "stillness", title: "Stillness", kind: .style),
        .init(id: "harmonics", title: "Harmonics", kind: .style), .init(id: "shapes", title: "Turning Tiles", kind: .style), .init(id: "ribbonloop", title: "Endless Ribbon", kind: .style),
        .init(id: "equalizer", title: "City of Sound", kind: .style), .init(id: "watch", title: "Inside a Watch", kind: .style),
        .init(id: "ember", title: "Ember", kind: .claude), .init(id: "clay", title: "Clay", kind: .claude), .init(id: "nightshift", title: "Night Shift", kind: .claude),
        .init(id: "garden", title: "Paper Garden", kind: .claude),
        .init(id: "orb", title: "ChatGPT: Orb", kind: .ai), .init(id: "twins", title: "Gemini: Twins", kind: .ai), .init(id: "chat", title: "ChatGPT: Conversation", kind: .ai),
        .init(id: "ribbons", title: "Gemini: Ribbons", kind: .ai), .init(id: "network", title: "Neural Network", kind: .ai), .init(id: "robots", title: "Robot Workshop", kind: .ai),
    ]

    /// Backgrounds that live only on this Mac: any .mov in the Private folder joins the Claude set.
    static var personal: [Scene] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Private").path)) ?? []).filter { $0.hasSuffix(".mov") }.sorted()
            .map { Scene(id: "Private/\($0.dropLast(4))", title: String($0.dropLast(4)), kind: .claude) }
    }
    static var all: [Scene] { builtIn + personal + custom }

    static var custom: [Scene] {
        get { UserDefaults.standard.data(forKey: "custom").flatMap { try? JSONDecoder().decode([Scene].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "custom") }
    }

    /// Turns any video or picture into a .mov in our folder, so it keeps working when the original is moved or deleted.
    static func add(_ source: URL) async throws -> Scene {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let scene = Scene(id: UUID().uuidString, title: source.deletingPathExtension().lastPathComponent)
        do {
            if UTType(filenameExtension: source.pathExtension)?.conforms(to: .image) == true {
                try await Pictures.convert(source, to: scene.url())
            } else { try await video(source, to: scene.url()) }
        } catch {
            try? FileManager.default.removeItem(at: scene.url())
            throw error
        }
        custom.append(scene)
        return scene
    }

    private static func video(_ source: URL, to target: URL) async throws {
        let asset = AVURLAsset(url: source)
        if (try? await asset.load(.isPlayable)) == true, let track = try? await asset.loadTracks(withMediaType: .video).first {
            // as is when the lock screen can play it directly: H.264 or HEVC, not stored sideways like phone videos
            let codec = (try? await track.load(.formatDescriptions))?.first?.mediaSubType
            let upright = (try? await track.load(.preferredTransform))?.isIdentity == true
            if upright, codec == .h264 || codec == .hevc, let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough),
               (try? await export.export(to: target, as: .mov)) != nil, await plays(target) { return }
            try? FileManager.default.removeItem(at: target)
            if let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHEVCHighestQuality) {
                export.videoComposition = try? await AVVideoComposition.videoComposition(withPropertiesOf: asset)  // turns it upright
                if (try? await export.export(to: target, as: .mov)) != nil, await plays(target) { return }
                try? FileManager.default.removeItem(at: target)
            }
        }
        // shortcut: formats macOS can't read (many AVI, MKV and WebM files) need ffmpeg on this Mac; bundle a small LGPL build if people ask for it
        let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let ffmpeg else {
            throw SystemWallpaper.Failure(errorDescription: "macOS can't read the video inside \(source.lastPathComponent). Convert it to MP4 first (HandBrake is free), or install ffmpeg and add it again.")
        }
        let worked = await Task.detached {
            let p = Process()
            p.executableURL = URL(filePath: ffmpeg)
            p.arguments = ["-v", "error", "-nostdin", "-y", "-i", source.path, "-an", "-sn", "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2", "-c:v", "hevc_videotoolbox",
                           "-q:v", "65", "-pix_fmt", "yuv420p", "-tag:v", "hvc1", target.path]
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return false }
            p.waitUntilExit()
            return p.terminationStatus == 0
        }.value
        guard worked, await plays(target) else { throw SystemWallpaper.Failure(errorDescription: "\(source.lastPathComponent) couldn't be read. It may be damaged or not a video.") }
    }

    /// Some files copy without complaint and then show nothing.
    private static func plays(_ url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        guard let length = try? await asset.load(.duration), length > .zero else { return false }
        return (try? await AVAssetImageGenerator(asset: asset).image(at: CMTimeMultiplyByFloat64(length, multiplier: 0.5))) != nil
    }

    /// Gives the extension its own copy (a clone on APFS, so no extra space) and tells it to switch.
    static func publish(_ scene: Scene, _ mood: Mood) throws {
        let fm = FileManager.default, source = scene.url(mood), name = "\(scene.id)-\(source.lastPathComponent)".replacing("/", with: "-")
        try fm.createDirectory(at: Shared.folder, withIntermediateDirectories: true)
        let target = Shared.folder.appending(path: name)
        let size = { (u: URL) in (try? fm.attributesOfItem(atPath: u.path))?[.size] as? Int }
        if size(target) != size(source) {
            try? fm.removeItem(at: target)
            try fm.copyItem(at: source, to: target)
        }
        try JSONEncoder().encode(Shared.State(video: name)).write(to: Shared.state, options: .atomic)
        for old in try fm.contentsOfDirectory(atPath: Shared.folder.path) where old.hasSuffix(".mov") && old != name {
            try? fm.removeItem(at: Shared.folder.appending(path: old))
        }
        Shared.ping()
    }
}

/// Pictures become a clip, because the lock screen and screensaver play video.
enum Pictures {
    static func convert(_ source: URL, to target: URL) async throws {
        let bad = SystemWallpaper.Failure(errorDescription: "\(source.lastPathComponent) couldn't be read as a picture.")
        guard let file = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(file) > 0 else { throw bad }
        var delays = (0..<CGImageSourceGetCount(file)).compactMap { delay(file, $0) }
        // a still: one frame a second is enough and costs almost nothing to play
        let still = delays.count < 2 || delays.count != CGImageSourceGetCount(file)
        if still { delays = Array(repeating: 1, count: 10) }
        guard let first = frame(file, still ? CGImageSourceGetPrimaryImageIndex(file) : 0) else { throw bad }
        let width = max(first.width / 2 * 2, 2), height = max(first.height / 2 * 2, 2)

        let writer = try AVAssetWriter(outputURL: target, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.85],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? bad }
        writer.startSession(atSourceTime: .zero)
        var time = 0.0
        for (i, d) in delays.enumerated() {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let image = still ? first : frame(file, i), let pool = adaptor.pixelBufferPool, let buffer = draw(image, width, height, pool),
                  adaptor.append(buffer, withPresentationTime: CMTime(seconds: time, preferredTimescale: 600)) else { throw writer.error ?? bad }
            time += d
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: time, preferredTimescale: 600))
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? bad }
    }

    /// Turned the right way up and no larger than a 4K screen needs.
    private static func frame(_ file: CGImageSource, _ i: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(file, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                      kCGImageSourceThumbnailMaxPixelSize: 3840] as CFDictionary)
    }

    /// Seconds a frame of an animated GIF, PNG or WebP stays. Nil for ordinary pictures.
    private static func delay(_ file: CGImageSource, _ i: Int) -> Double? {
        guard let all = CGImageSourceCopyPropertiesAtIndex(file, i, nil) as? [CFString: Any] else { return nil }
        for (kind, exact) in [(kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime), (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime),
                              (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime)] {
            if let d = (all[kind] as? [CFString: Any])?[exact] as? Double { return d < 0.011 ? 0.1 : d }  // browsers do the same
        }
        return nil
    }

    private static func draw(_ image: CGImage, _ w: Int, _ h: Int, _ pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let made else { return nil }
        CVPixelBufferLockBaseAddress(made, [])
        defer { CVPixelBufferUnlockBaseAddress(made, []) }
        guard let c = CGContext(data: CVPixelBufferGetBaseAddress(made), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(made),
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        c.setFillColor(.black)  // behind see-through parts
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return made
    }
}
