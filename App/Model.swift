import AppKit
import IOKit.ps
import Observation
import ServiceManagement
import SwiftUI

/// Everything the user can set, saved as one value.
struct Settings: Codable, Equatable {
    var scene = "aurora"
    var desktop = true
    var pauseOnBattery = false
    var followTime = true
    var schedule = Schedule()
    var mood = Mood.day  // used when followTime is off
    var city: City?
    var fahrenheit: Bool?  // nil follows the Mac's region; optional so older saved settings still load
    var inFahrenheit: Bool { get { fahrenheit ?? (Locale.current.measurementSystem == .us) } set { fahrenheit = newValue } }
    var weatherOn: Set<Place> = [.desktop, .saver]
    var ai = false
    var usageOn: Set<Place> = [.desktop, .lock, .saver]
    var spots: [String: Spot]?  // widgets the user has moved
    var removed: [String]?  // built-in backgrounds the user doesn't want, kept through updates
    var getAll: Bool?  // download every background; nil in settings saved before 1.2
}

@Observable final class Model {
    var settings: Settings { didSet { if settings != oldValue { save(); react(oldValue) } } }
    private(set) var scenes: [Scene] = []
    private(set) var slots: Set<SystemWallpaper.Slot> = []
    private(set) var mood = Mood.day
    private(set) var weather: Weather?
    private(set) var usage: [Assistant: Reading] = UserDefaults.standard.data(forKey: "usage").flatMap { try? JSONDecoder().decode([Assistant: Reading].self, from: $0) } ?? [:]
    private(set) var failing: Set<Assistant> = []
    private(set) var checking = false
    private(set) var checked: Date?
    private(set) var adding = 0
    private(set) var progress: [String: Double] = [:]  // scenes being downloaded, 0 to 1
    private(set) var waiting = false  // "download all" had no connection
    private(set) var findingCity = false
    private(set) var cityNote: String?
    var error: String?
    var paused = false { didSet { updatePower() } }
    @ObservationIgnored private let desktop = Desktop()
    @ObservationIgnored private let widgets = Widgets()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var awake: NSObjectProtocol?
    @ObservationIgnored private var askedCity: String?
    @ObservationIgnored private var picked: String?  // shown as soon as it is here
    @ObservationIgnored private var fetchingAll: Task<Void, Never>?
    @ObservationIgnored private var weatherAt = Date.distantPast
    @ObservationIgnored private var usageAt = Date.distantPast

    var scene: Scene { scenes.first { $0.id == settings.scene && $0.playable } ?? scenes[0] }

    init() {
        signal(SIGPIPE, SIG_IGN)  // a tool that quits early must not take us with it
        awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Keeps the bubbles up to date")  // no App Nap
        settings = UserDefaults.standard.data(forKey: "settings").flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings(getAll: false)
        if settings.getAll == nil {  // from 1.1 or older, where every background came with the app: bring them back
            settings.getAll = true
            save()
        }
        scenes = wanted()
        mood = currentMood()
        if let old = scenes.first(where: { $0.id == settings.scene }), !old.missing.isEmpty {
            Downloads.rescue(old)
            pick(old, quietly: true)
        }
        widgets.moved = { [weak self] in self?.settings.spots = $0 }
        sync()
        show()
        updatePower()
        tick()
        timer = .scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        let wake: (Notification) -> Void = { [weak self] _ in self?.sync(); self?.updatePower(); self?.tick() }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main, using: wake)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: wake)
        let me = Unmanaged.passUnretained(self).toOpaque()  // the model lives as long as the app
        let source = IOPSNotificationCreateRunLoopSource({ Unmanaged<Model>.fromOpaque($0!).takeUnretainedValue().updatePower() }, me).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    // MARK: Actions

    /// The system's own setting is the truth: if the user picked another wallpaper, our switch shows off.
    func sync() {
        slots = SystemWallpaper.active()
        if wanted() != scenes { scenes = wanted() }  // files added to the Private folder show up by themselves
        desktop.matchesLockScreen = slots.contains(.lock)
    }

    func set(_ slot: SystemWallpaper.Slot, _ on: Bool) {
        do {
            try Library.publish(scene, mood)
            try SystemWallpaper.apply(on ? slots.union([slot]) : slots.subtracting([slot]))
        } catch { self.error = error.localizedDescription }
        sync()
    }

    /// Shows a background, after downloading it if it isn't on this Mac yet.
    func pick(_ s: Scene, quietly: Bool = false) {
        if s.missing.isEmpty { picked = nil; settings.scene = s.id; return }
        picked = s.id
        guard progress[s.id] == nil else { return }
        Task { @MainActor in
            do { try await fetch(s, sparing: false) } catch {
                if !quietly, picked == s.id { self.error = "\(s.title) couldn't be downloaded. Check your internet connection and click it again." }
            }
        }
    }

    @MainActor private func fetch(_ s: Scene, sparing: Bool) async throws {
        let names = s.missing
        progress[s.id] = 0
        defer { progress[s.id] = nil }
        for (i, name) in names.enumerated() {
            try await Downloads.get(name, sparing: sparing) { [weak self] done in
                if self?.progress[s.id] != nil { self?.progress[s.id] = (Double(i) + done) / Double(names.count) }
            }
        }
        if settings.removed?.contains(s.id) == true { s.files.forEach { try? FileManager.default.removeItem(at: Downloads.folder.appending(path: $0)) }; return }
        if picked == s.id { picked = nil; if settings.scene == s.id { show() } else { settings.scene = s.id } }
    }

    var notHere: [Scene] { scenes.filter { !$0.missing.isEmpty } }

    /// Goes on after a restart or a lost connection, until everything is here or the user stops it.
    private func fetchAll() {
        guard settings.getAll == true, fetchingAll == nil else { return }
        fetchingAll = Task { @MainActor in
            defer { fetchingAll = nil }
            for s in notHere where progress[s.id] == nil && settings.removed?.contains(s.id) != true {
                do { try await fetch(s, sparing: true) } catch { waiting = !Task.isCancelled; return }  // tick() tries again
                waiting = false
            }
            waiting = false
            if notHere.isEmpty { settings.getAll = false }
        }
    }

    func add(_ urls: [URL]) {
        Task { @MainActor in
            adding += 1
            defer { adding -= 1 }
            for url in urls {
                do {
                    let new = try await Library.add(url)
                    scenes = wanted()
                    settings.scene = new.id
                } catch { self.error = error.localizedDescription }
            }
        }
    }

    func remove(_ old: Scene) {
        guard canRemove(old) else { return }
        if picked == old.id { picked = nil }
        if old == scene, let next = scenes.first(where: { $0 != old && $0.playable }) { settings.scene = next.id }
        if old.files.isEmpty {  // the user's own: only the Trash has another copy
            do { try FileManager.default.trashItem(at: old.url(), resultingItemURL: nil) } catch { self.error = error.localizedDescription; return }
            Library.custom.removeAll { $0.id == old.id }
        } else {
            for name in old.files { try? FileManager.default.removeItem(at: Downloads.folder.appending(path: name)) }
            settings.removed = (settings.removed ?? []) + [old.id]
        }
        scenes = wanted()
    }

    /// There must always be one left to show.
    func canRemove(_ s: Scene) -> Bool { scenes.contains { $0 != s && $0.playable } }

    var removed: [Scene] { Library.builtIn.filter { settings.removed?.contains($0.id) == true } }
    func bringBack(_ back: [Scene]) {
        settings.removed?.removeAll { id in back.contains { $0.id == id } }
        scenes = wanted()
    }

    private func wanted() -> [Scene] { Library.all.filter { settings.removed?.contains($0.id) != true } }

    func setCity(_ typed: String) {
        let text = typed.trimmingCharacters(in: .whitespaces)
        guard text != askedCity ?? settings.city?.name ?? "" else { return }
        askedCity = text
        cityNote = nil
        guard !text.isEmpty else { settings.city = nil; findingCity = false; return }
        findingCity = true
        Task { @MainActor in
            var city: City?, note: String?
            do { city = try await Forecast.find(text) } catch { note = error.localizedDescription }
            guard askedCity == text else { return }  // the user has typed something newer
            findingCity = false
            cityNote = note
            if let city { settings.city = city }
        }
    }

    /// Opens Terminal with the company's own sign-in command, which continues in the browser.
    func signIn(_ a: Assistant) {
        guard let tool = Usage.path(a) else { NSWorkspace.shared.open(a.install); return }
        let file = FileManager.default.temporaryDirectory.appending(path: "Sign in to \(a.title).command")
        do {
            try "#!/bin/zsh\n'\(tool)' \(a.signIn)\necho; echo 'Done. You can close this window and go back to \(appName).'\n".write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
        } catch { self.error = error.localizedDescription }
    }

    var openAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { do { try newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { self.error = error.localizedDescription } }
    }

    /// The bubbles would go stale without us, so they leave with us.
    func quit() { for p in Place.allCases { try? FileManager.default.removeItem(at: Shared.bubbles(p.rawValue)) }; Shared.ping() }

    func refreshUsage() { usageAt = .distantPast; tick() }

    // MARK: Keeping up

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: "settings") }

    private func react(_ old: Settings) {
        let new = currentMood()
        if new != mood { mood = new }
        if settings.scene != old.scene || settings.desktop != old.desktop || settings.schedule != old.schedule || settings.followTime != old.followTime || settings.mood != old.mood { show() }
        if settings.pauseOnBattery != old.pauseOnBattery { updatePower() }
        if settings.city != old.city { weather = nil; weatherAt = .distantPast }
        if settings.ai && !old.ai { usageAt = .distantPast }
        if settings.getAll != true { fetchingAll?.cancel(); waiting = false }
        tick()
    }

    private func currentMood() -> Mood {
        settings.followTime ? settings.schedule.mood(hour: Calendar.current.component(.hour, from: .now)) : settings.mood
    }

    private func show() {
        desktop.show(settings.desktop ? scene.url(mood) : nil)
        do { try Library.publish(scene, mood) } catch { self.error = error.localizedDescription }
    }

    private func updatePower() {
        let battery = IOPSGetProvidingPowerSourceType(nil).takeUnretainedValue() as String == kIOPSBatteryPowerValue
        desktop.paused = paused || ProcessInfo.processInfo.isLowPowerModeEnabled || (settings.pauseOnBattery && battery)
    }

    private func tick() {
        let now = currentMood()
        if now != mood { mood = now; if scene.moods { show() } }
        fetchAll()
        if let city = settings.city, !settings.weatherOn.isEmpty, weatherAt.timeIntervalSinceNow < -900 {
            weatherAt = .now
            Task { @MainActor in
                do { let w = try await Forecast.load(city); if settings.city == city { weather = w } } catch { weatherAt = .now - 600 }  // try again in 5 minutes
                drawBubbles()
            }
        }
        if weatherAt.timeIntervalSinceNow < -7200 { weather = nil }
        if settings.ai, !checking, usageAt.timeIntervalSinceNow < -110 {
            usageAt = .now
            checking = true
            Task { @MainActor in
                async let c = Usage.load(.claude), g = Usage.load(.chatgpt)
                let new = [Assistant.claude: await c, .chatgpt: await g]
                failing = Set(new.filter { $1 == nil && Usage.path($0) != nil }.keys)
                for (a, limits) in new { if let limits { usage[a] = Reading(limits: limits, at: .now) } }
                UserDefaults.standard.set(try? JSONEncoder().encode(usage), forKey: "usage")
                if !failing.isEmpty { usageAt = .now - 60 }  // try again in a minute
                checking = false
                checked = .now
                drawBubbles()
            }
        }
        drawBubbles()
    }

    private func widgets(on p: Place) -> [Widget] {
        let w = settings.weatherOn.contains(p) ? weather.map { [Widget.weather($0, fahrenheit: settings.inFahrenheit)] } : nil
        let u = settings.ai && settings.usageOn.contains(p) ? Assistant.allCases.filter { usage[$0] != nil || failing.contains($0) }.map { Widget.usage($0, usage[$0]) } : []
        return (w ?? []) + u
    }

    private func drawBubbles() {
        widgets.show(widgets(on: .desktop), settings.spots ?? [:])
        MainActor.assumeIsolated {
            for p in [Place.lock, .saver] {
                let pictures = widgets(on: p).compactMap { w -> (id: String, size: CGSize, png: Data)? in
                    let r = ImageRenderer(content: WidgetView(widget: w))
                    r.scale = 2
                    guard let image = r.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
                    return (w.id, CGSize(width: Double(image.width) / 2, height: Double(image.height) / 2), png)
                }
                // laid out on a screen like the user's, then stored as shares so every display can use them
                let room = CGRect(origin: .zero, size: NSScreen.main?.visibleFrame.size ?? CGSize(width: 1470, height: 890))
                var places = Layout.place(pictures.map { ($0.id, $0.size) }, spots: settings.spots ?? [:], in: room)
                if p == .lock { places = Layout.clearSignIn(places, in: room) }
                let file = Shared.bubbles(p.rawValue)
                if pictures.isEmpty { try? FileManager.default.removeItem(at: file); continue }
                let all = pictures.map { b in let s = Spot(places[b.id]!, in: room); return Shared.Bubble(id: b.id, x: s.x, y: s.y, png: b.png) }
                try? PropertyListEncoder().encode(all).write(to: file, options: .atomic)
            }
        }
        Shared.ping()
    }
}
