import AppKit

/// Chooses our extension as the system wallpaper (which macOS also uses for the lock screen) and as the screensaver.
/// macOS has no public call for this, so we edit its settings file. A macOS update can change the format.
enum SystemWallpaper {
    enum Slot: String, CaseIterable { case lock = "Desktop", saver = "Idle" }  // names used in the file

    static let index = URL.applicationSupportDirectory.appending(path: "com.apple.wallpaper/Store/Index.plist")
    static let provider = Shared.extensionID

    struct Failure: LocalizedError { let errorDescription: String? }

    static func active() -> Set<Slot> {
        guard let all = (try? read(index))?["AllSpacesAndDisplays"] as? [String: Any] else { return [] }
        return Set(Slot.allCases.filter { isOurs(content(all, $0)) })
    }

    /// Puts us in the wanted slots and gives the others back what they had before.
    static func apply(_ slots: Set<Slot>) throws {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") || slots.isEmpty else {
            throw Failure(errorDescription: "Drag \(appName) into your Applications folder and open it from there. macOS only runs wallpapers from installed apps.")
        }
        var store = try read(index)
        try FileManager.default.createDirectory(at: Library.folder, withIntermediateDirectories: true)
        let now = active()
        for slot in Slot.allCases {
            let backup = Library.folder.appending(path: "original-\(slot.rawValue).plist")
            if !now.contains(slot) { try data(store).write(to: backup, options: .atomic) }
            store = edit(store, original: try? read(backup), slot: slot, on: slots.contains(slot)) as! [String: Any]
        }
        try data(store).write(to: index, options: .atomic)
        restartAgent()
    }

    /// Walks every display and Space. Off means "restore the original wherever we are set".
    static func edit(_ value: Any, original: Any?, slot: Slot, on: Bool) -> Any {
        guard var node = value as? [String: Any] else { return value }
        let old = original as? [String: Any]
        guard node["Type"] is String else {
            for (key, child) in node { node[key] = edit(child, original: old?[key], slot: slot, on: on) }
            return node
        }
        if let linked = node.removeValue(forKey: "Linked") {
            for s in Slot.allCases { node[s.rawValue] = linked }
            node["Type"] = "individual"
        }
        if on {
            node[slot.rawValue] = ["LastSet": Date.now, "LastUse": Date.now, "Content": [
                "Choices": [["Provider": provider, "Files": [Any](), "Configuration": Data(slot.rawValue.utf8)] as [String: Any]],
                "EncodedOptionValues": try! data(["values": [String: Any]()]), "Shuffle": "$null",
            ] as [String: Any]] as [String: Any]
        } else if isOurs(node[slot.rawValue] as? [String: Any]) {
            node[slot.rawValue] = old.flatMap { content($0, slot) }
        }
        return node
    }

    private static func content(_ node: [String: Any], _ slot: Slot) -> [String: Any]? { (node[slot.rawValue] ?? node["Linked"]) as? [String: Any] }
    private static func isOurs(_ content: [String: Any]?) -> Bool {
        ((content?["Content"] as? [String: Any])?["Choices"] as? [[String: Any]])?.first?["Provider"] as? String == provider
    }

    /// KILL, because on a normal quit the agent could save its old choice over ours. launchd restarts it.
    private static func restartAgent() {
        let p = Process()
        p.executableURL = URL(filePath: "/usr/bin/killall")
        p.arguments = ["-KILL", "WallpaperAgent"]
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }

    private static func read(_ url: URL) throws -> [String: Any] {
        guard let r = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        else { throw Failure(errorDescription: "macOS stores its wallpaper settings in a way this version doesn't know.") }
        return r
    }
    private static func data(_ o: Any) throws -> Data { try PropertyListSerialization.data(fromPropertyList: o, format: .binary, options: 0) }

    /// Switching on and off must leave the user's own wallpaper exactly as it was.
    static func selfTest() {
        func entry(_ s: String) -> [String: Any] { ["Content": ["Choices": [["Provider": s, "Files": [Any](), "Configuration": Data(s.utf8)] as [String: Any]]]] }
        func same(_ a: Any?, _ b: [String: Any]) -> Bool { NSDictionary(dictionary: a as! [String: Any]).isEqual(to: b) }
        let whole: [String: Any] = ["Type": "individual", "Desktop": entry("photo"), "Idle": entry("saver")]
        let before: [String: Any] = ["AllSpacesAndDisplays": whole, "Spaces": ["A": ["Default": ["Type": "linked", "Linked": entry("both")] as [String: Any]]]]
        func space(_ s: [String: Any]) -> [String: Any] { ((s["Spaces"] as! [String: Any])["A"] as! [String: Any])["Default"] as! [String: Any] }
        let on = edit(before, original: nil, slot: .lock, on: true) as! [String: Any]
        precondition(isOurs(space(on)["Desktop"] as? [String: Any]) && same(space(on)["Idle"], entry("both")))
        precondition(same((on["AllSpacesAndDisplays"] as! [String: Any])["Idle"], entry("saver")))
        let off = edit(on, original: before, slot: .lock, on: false) as! [String: Any]
        precondition(same(off["AllSpacesAndDisplays"], whole) && same(space(off)["Desktop"], entry("both")))
    }
}
