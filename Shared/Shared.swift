import Foundation

/// What the app hands to the wallpaper extension: a folder both can read, and a "changed" ping.
/// The extension is sandboxed; its entitlements name this folder (see build.sh).
enum Shared {
    static let appID = "app.grabbit.driftwall"
    static let extensionID = appID + ".wallpaper"
    static let changed = appID + ".changed" as CFString
    /// The real home: inside the sandbox the usual calls return the container.
    static let folder = URL(filePath: String(cString: getpwuid(getuid()).pointee.pw_dir))
        .appending(path: "Library/Application Support/\(appID)/shared")
    static let state = folder.appending(path: "state.json")

    struct State: Codable, Equatable { var video: String }

    static func read() -> State? { (try? Data(contentsOf: state)).flatMap { try? JSONDecoder().decode(State.self, from: $0) } }
    /// A widget as a picture. x and y are shares of the room left over beside it, from the bottom left.
    struct Bubble: Codable { var id: String, x: Double, y: Double, png: Data }
    static func bubbles(_ place: String) -> URL { folder.appending(path: "bubbles-\(place).plist") }
    static func ping() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(changed), nil, nil, true)
    }
}
