import CryptoKit
import Foundation

/// Backgrounds that don't come with the app. They are files of one GitHub release, checked against the list inside the app.
enum Downloads {
    struct Entry: Decodable { let size: Int, sha256: String }
    static let folder = Library.folder.appending(path: "Backgrounds")
    static let source = URL(string: "https://github.com/leodamonke/driftwall/releases/download/backgrounds-1/")!
    static let list: [String: Entry] = Bundle.main.url(forResource: "list", withExtension: "json", subdirectory: "Backgrounds")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]

    static func matches(_ file: URL, _ entry: Entry) -> Bool {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe), data.count == entry.size else { return false }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == entry.sha256
    }

    /// `sparing` waits for a connection that isn't a phone's or marked Low Data.
    static func get(_ name: String, sparing: Bool, progress: @escaping @MainActor (Double) -> Void) async throws {
        guard let entry = list[name] else { throw CocoaError(.fileNoSuchFile) }
        var request = URLRequest(url: source.appending(path: name))
        request.allowsExpensiveNetworkAccess = !sparing
        request.allowsConstrainedNetworkAccess = !sparing
        let (file, response) = try await URLSession.shared.download(for: request, delegate: Watcher(progress))
        defer { try? FileManager.default.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200, matches(file, entry) else { throw URLError(.cannotDecodeContentData) }
        try keep(file, as: name)
    }

    static func keep(_ file: URL, as name: String) throws {
        let fm = FileManager.default, target = folder.appending(path: name), part = folder.appending(path: name + ".part")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? fm.removeItem(at: part)
        try fm.copyItem(at: file, to: part)
        _ = try fm.replaceItemAt(target, withItemAt: part)  // never half a file under the real name
    }

    /// Versions up to 1.1 had every video inside the app. The one on screen also has a copy in the shared folder.
    static func rescue(_ scene: Scene) {
        for name in scene.missing {
            let copy = Shared.folder.appending(path: "\(scene.id)-\(name)")
            if let entry = list[name], matches(copy, entry) { try? keep(copy, as: name) }
        }
    }

    private final class Watcher: NSObject, URLSessionTaskDelegate {
        private let report: @MainActor (Double) -> Void
        private var watch: NSKeyValueObservation?
        init(_ report: @escaping @MainActor (Double) -> Void) { self.report = report }
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            watch = task.progress.observe(\.fractionCompleted) { [report] p, _ in let done = p.fractionCompleted; Task { @MainActor in report(done) } }
        }
    }

    static func selfTest() {
        for s in Library.builtIn {
            precondition(s.files.allSatisfy { list[$0] != nil }, "\(s.id) is not in the list")
            precondition(s.moods ? Mood.allCases.allSatisfy { s.poster($0) != nil } : s.poster(.day) != nil, "\(s.id) has no picture")
        }
        precondition(Library.builtIn[0].bundled, "the first background must come with the app")
    }
}
