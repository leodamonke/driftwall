import AppKit
import ExtensionFoundation

@main
final class WallpaperExtension: NSObject, AppExtension {
    override required init() {
        super.init()
        // stays open: its classes carry our replies
        if dlopen("/System/Library/PrivateFrameworks/WallpaperExtensionKit.framework/WallpaperExtensionKit", RTLD_LAZY) == nil {
            log.error("WallpaperExtensionKit did not load")
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { Provider.surfaces.values.forEach { $0.reload() } }
        }, Shared.changed, nil, .deliverImmediately)
        log.info("started")
    }
    var configuration: some AppExtensionConfiguration { Connections() }
}

struct Connections: AppExtensionConfiguration {
    func accept(connection: NSXPCConnection) -> Bool {
        let ours = NSXPCInterface(with: WallpaperProvider.self)
        let names = ["WallpaperIDXPC", "WallpaperCreationRequestXPC", "WallpaperUpdateRequestXPC", "WallpaperRemoteContextXPC", "WallpaperSnapshotXPC",
                     "WallpaperContentTypeSetXPC", "WallpaperChoiceIDXPC", "WallpaperChoiceIDsXPC", "WallpaperExtensionChoiceRequestXPC",
                     "WallpaperChoiceRequestAdditionResultXPC", "WallpaperDebugRequestXPC", "WallpaperDebugResponseXPC", "WallpaperMigrationVersionXPC",
                     "WallpaperSettingsViewModelsXPC", "AuditTokenXPC"]
        let set = NSMutableSet(array: [NSString.self, NSNumber.self, NSData.self, NSArray.self, NSDictionary.self, NSURL.self, NSError.self])
        for name in names { if let c = objc_getClass(name) { set.add(c) } else { log.error("missing \(name, privacy: .public)") } }
        let classes = set as! Set<AnyHashable>
        typealias P = WallpaperProvider
        // every argument and answer that is a wallpaper object, not a plain value
        let one: [Selector] = [#selector(P.update(withId:request:reply:)), #selector(P.invalidate(withId:reply:)), #selector(P.selectedChoicesDidChange(for:reply:)),
                               #selector(P.removeChoiceRequest(withChoiceRequest:reply:)), #selector(P.invokeContextMenuAction(withMenuItemID:groupItemID:reply:)),
                               #selector(P.isChoiceDownloaded(with:reply:)), #selector(P.download(withChoiceID:reply:)), #selector(P.pauseDownload(for:reply:)),
                               #selector(P.cancelDownload(for:reply:)), #selector(P.resumeDownload(for:reply:)), #selector(P.removeDownload(for:reply:)),
                               #selector(P.migrate(from:to:reply:)), #selector(P.skipShuffledContent(withId:reply:)), #selector(P.canSkipShuffledContent(withId:reply:)),
                               #selector(P.handleNotification(withNamed:reply:))]
        let answers: [Selector] = [#selector(P.acquire(withId:request:reply:)), #selector(P.snapshot(withId:reply:)), #selector(P.provideSettingsViewModels(withContentTypes:reply:)),
                                   #selector(P.addChoiceRequest(withChoiceRequest:onBehalfOfProcess:reply:)), #selector(P.migrateSelectedChoice(for:reply:)),
                                   #selector(P.handleDebugRequest(for:reply:))]
        for s in one + answers { ours.setClasses(classes, for: s, argumentIndex: 0, ofReply: false) }
        for s in answers { ours.setClasses(classes, for: s, argumentIndex: 0, ofReply: true) }
        for s in [answers[0], answers[3], one[0], one[4], one[11]] { ours.setClasses(classes, for: s, argumentIndex: 1, ofReply: false) }
        connection.exportedInterface = ours
        connection.remoteObjectInterface = NSXPCInterface(with: WallpaperHost.self)
        connection.exportedObject = Provider()
        connection.resume()
        return true
    }
}

final class Provider: NSObject, WallpaperProvider {
    /// Kept across connections: macOS drops and reopens them on every wallpaper change.
    static var surfaces: [UUID: Surface] = [:]
    private static var closing: [UUID: DispatchWorkItem] = [:]

    func acquire(withId id: Any?, request: Any?, reply: @escaping Answer) {
        DispatchQueue.main.async {
            let size = find("size", in: request) as? CGSize ?? CGSize(width: 2560, height: 1440)
            let scale = find("scaleFactor", in: request) as? CGFloat ?? 2
            let key = uuid(in: id) ?? UUID()
            Self.closing.removeValue(forKey: key)?.cancel()
            log.info("acquire \(key, privacy: .public) \(size.width)x\(size.height)")
            let surface: Surface
            if let old = Self.surfaces[key] {
                old.resize(size)
                surface = old
            } else {
                guard let new = Surface(display: find("directDisplayID", in: request) as? UInt32, size: size, scale: scale) else {
                    return reply(nil, CocoaError(.featureUnsupported))
                }
                Self.surfaces[key] = new
                surface = new
            }
            Self.apply(request, to: surface)
            CATransaction.flush()
            // macOS shows us the moment we answer, so give the first frame time to be on the layer
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { reply(remoteContext(surface.context.contextId), nil) }
        }
    }

    func update(withId id: Any?, request: Any?, reply: @escaping Done) {
        DispatchQueue.main.async {
            if let key = uuid(in: id), let surface = Self.surfaces[key] { Self.apply(request, to: surface) }
            reply(nil)
        }
    }

    private static func apply(_ request: Any?, to surface: Surface) {
        guard let mode = find("presentationMode", in: request).map(caseName) else { return }
        let activity = find("activityState", in: request).map(caseName) ?? "active"
        surface.set(Mode(rawValue: mode) ?? .desktop, awake: activity == "active")
    }

    func invalidate(withId id: Any?, reply: @escaping Done) {
        DispatchQueue.main.async {
            if let key = uuid(in: id) {
                let work = DispatchWorkItem { Self.surfaces.removeValue(forKey: key)?.stop(); Self.closing[key] = nil }
                Self.closing[key] = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)  // display sleep takes it straight back
            }
            reply(nil)
        }
    }

    func snapshot(withId id: Any?, reply: @escaping Answer) {
        DispatchQueue.main.async {
            guard let surface = uuid(in: id).flatMap({ Self.surfaces[$0] }) ?? Self.surfaces.values.first else { return reply(nil, nil) }
            Task { @MainActor in reply(await surface.still().flatMap(snapshotReply), nil) }
        }
    }

    func provideSettingsViewModels(withContentTypes types: Any?, reply: @escaping Answer) { reply(emptySettings(), nil) }

    // Nothing to do for these: scenes are chosen in the app.
    func addChoiceRequest(withChoiceRequest request: Any?, onBehalfOfProcess process: Any?, reply: @escaping Answer) { reply(nil, nil) }
    func removeChoiceRequest(withChoiceRequest request: Any?, reply: @escaping Done) { reply(nil) }
    func selectedChoicesDidChange(for id: Any?, reply: @escaping Done) { reply(nil) }
    func invokeContextMenuAction(withMenuItemID item: Any?, groupItemID: Any?, reply: @escaping Done) { reply(nil) }
    func isChoiceDownloaded(with id: Any?, reply: @escaping (NSNumber?, Error?) -> Void) { reply(true, nil) }
    func download(withChoiceID id: Any?, reply: @escaping Done) -> Any? { reply(nil); return nil }
    func pauseDownload(for id: Any?, reply: @escaping Done) { reply(nil) }
    func cancelDownload(for id: Any?, reply: @escaping Done) { reply(nil) }
    func resumeDownload(for id: Any?, reply: @escaping Done) { reply(nil) }
    func removeDownload(for id: Any?, reply: @escaping Done) { reply(nil) }
    func migrateSelectedChoice(for id: Any?, reply: @escaping Answer) { reply(nil, nil) }
    func migrate(from: Any?, to: Any?, reply: @escaping Done) { reply(nil) }
    func skipShuffledContent(withId id: Any?, reply: @escaping Done) { reply(nil) }
    func canSkipShuffledContent(withId id: Any?, reply: @escaping (Bool, Error?) -> Void) { reply(false, nil) }
    func handleDebugRequest(for request: Any?, reply: @escaping Answer) { reply(nil, nil) }
    func handleNotification(withNamed name: Any?, reply: @escaping Done) { reply(nil) }
}

// MARK: - Reading and building Apple's private objects (approach from Phosphene, MIT, see LICENSES.txt)

private func find(_ label: String, in value: Any?, depth: Int = 0) -> Any? {
    guard let value, depth < 6 else { return nil }
    for child in Mirror(reflecting: value).children {
        if child.label == label { return child.value }
        if let found = find(label, in: child.value, depth: depth + 1) { return found }
    }
    return nil
}

private func uuid(in value: Any?, depth: Int = 0) -> UUID? {
    guard let value, depth < 8 else { return nil }
    if let id = value as? UUID { return id }
    for child in Mirror(reflecting: value).children { if let id = uuid(in: child.value, depth: depth + 1) { return id } }
    return nil
}

private func caseName(_ value: Any) -> String {
    let m = Mirror(reflecting: value)
    return m.displayStyle == .enum ? m.children.first?.label ?? "\(value)" : "\(value)"
}

/// Makes an instance of a private class whose only field is `value`. Refuses if the class no longer has room for it.
private func wrap<T>(_ name: String, field: String, _ value: T) -> AnyObject? {
    guard let type = objc_getClass(name) as? AnyClass, let object = class_createInstance(type, 0) as AnyObject? else { return nil }
    let at = class_getInstanceVariable(type, field).map(ivar_getOffset) ?? 8
    guard at >= 8, at + MemoryLayout<T>.size <= class_getInstanceSize(type) else { log.error("\(name, privacy: .public) changed shape"); return nil }
    Unmanaged.passUnretained(object).toOpaque().advanced(by: at).storeBytes(of: value, as: T.self)
    return object
}
private func remoteContext(_ id: UInt32) -> AnyObject? { wrap("WallpaperRemoteContextXPC", field: "box", id) }
private func snapshotReply(_ s: IOSurface) -> AnyObject? { wrap("WallpaperSnapshotXPC", field: "rawValue", UnsafeRawPointer(Unmanaged.passRetained(s).toOpaque())) }

private struct Page: Codable { var groups: [String] = []; var refreshPolicy = ["default": [String: String]()]; var isModificationDisabled = false }
private struct Pages: Codable { var desktop: Page? = Page(); var screenSaver: Page? }

@objc(DriftwallPages) private final class PagesCoder: NSObject, NSCoding {
    override init() {}
    init?(coder: NSCoder) { nil }
    func encode(with coder: NSCoder) { try? (coder as? NSKeyedArchiver)?.encodeEncodable(Pages(), forKey: "WallpaperSettingsViewModels") }
}
private func emptySettings() -> Any? {
    guard let real = objc_getClass("WallpaperSettingsViewModelsXPC") as? AnyClass,
          let data = try? NSKeyedArchiver.archivedData(withRootObject: PagesCoder(), requiringSecureCoding: false),
          let reader = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
    reader.requiresSecureCoding = false  // our own bytes, made one line above
    reader.decodingFailurePolicy = .setErrorAndReturn
    reader.setClass(real, forClassName: "DriftwallPages")
    return reader.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
}
