import SwiftUI

if CommandLine.arguments.contains("--self-test") {
    SystemWallpaper.selfTest(); Schedule.selfTest(); Usage.selfTest(); Layout.selfTest(); Downloads.selfTest()
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = Model()
    private var window: NSWindow!
    private var status: NSStatusItem!

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: appName)
        status.menu = NSMenu()
        status.menu?.delegate = self

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("main")
        window.isMovable = false  // LoopView moves it, so the glass stays lined up
        NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in self?.titleBar(e) == true ? nil : e }
        // at login, start quietly in the menu bar
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue != keyAELaunchedAsLogInItem { openWindow() }
    }

    func applicationWillTerminate(_ note: Notification) { model.quit() }
    func application(_ app: NSApplication, open urls: [URL]) { model.add(urls); openWindow() }
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { openWindow(); return true }
    func applicationDidBecomeActive(_ note: Notification) { model.sync() }

    /// The view is built on open and dropped on close, so a closed window plays nothing.
    @objc func openWindow() {
        if !window.isVisible {
            window.contentView = NSHostingView(rootView: ContentView(model: model))
            if !window.setFrameUsingName("main") { window.center() }
            NotificationCenter.default.addObserver(self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: window)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
    @objc private func closed() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
        window.contentView = nil
    }

    /// True when the click was on the empty title bar, which drags the window or, twice, zooms it.
    private func titleBar(_ e: NSEvent) -> Bool {
        guard e.window === window, let content = window.contentView, e.locationInWindow.y > window.contentLayoutRect.maxY,
              !(content.superview?.hitTest(e.locationInWindow) is NSControl), let glass = find(LoopView.self, in: content) else { return false }
        if e.clickCount == 2 { window.performZoom(nil) } else { glass.startDrag() }
        return true
    }
    private func find<V: NSView>(_ kind: V.Type, in view: NSView) -> V? { view as? V ?? view.subviews.lazy.compactMap { self.find(kind, in: $0) }.first }

    // MARK: Menu bar item

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.sync()
        menu.removeAllItems()
        func item(_ title: String, _ on: Bool = false, _ action: @escaping () -> Void) -> NSMenuItem {
            let i = BlockItem(title: title, block: action)
            i.state = on ? .on : .off
            return i
        }
        let m = model
        menu.addItem(item("Open \(appName)") { [weak self] in self?.openWindow() })
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Show on"))
        menu.addItem(item("Desktop", m.settings.desktop) { m.settings.desktop.toggle() })
        menu.addItem(item("Lock Screen", m.slots.contains(.lock)) { m.set(.lock, !m.slots.contains(.lock)) })
        menu.addItem(item("Screensaver", m.slots.contains(.saver)) { m.set(.saver, !m.slots.contains(.saver)) })
        menu.addItem(.separator())
        let scenes = NSMenuItem(title: "Background", action: nil, keyEquivalent: "")
        scenes.submenu = NSMenu()
        for kind in Kind.allCases {
            let group = m.scenes.filter { $0.kind == kind }
            if group.isEmpty { continue }
            scenes.submenu?.addItem(.sectionHeader(title: kind.rawValue))
            for s in group { scenes.submenu?.addItem(item(s.missing.isEmpty ? s.title : "\(s.title) (download)", s == m.scene) { m.pick(s) }) }
        }
        scenes.submenu?.addItem(.separator())
        scenes.submenu?.addItem(item("Add video or picture…") { [weak self] in self?.openWindow(); pickFiles(m) })
        menu.addItem(scenes)
        if m.settings.ai {
            for a in Assistant.allCases {
                let r = m.usage[a], text = r.map { ($0.current.map { "\($0.name) \($0.usedText)" } + [$0.age?.lowercased()].compactMap { $0 }).joined(separator: ", ") }
                let i = NSMenuItem(title: "\(a.title): \(text ?? "not connected")", action: nil, keyEquivalent: "")
                menu.addItem(i)
            }
            menu.addItem(.separator())
        }
        if m.settings.spots != nil { menu.addItem(item("Put widgets back") { m.settings.spots = nil }) }
        menu.addItem(item("Start screensaver now") {
            NSWorkspace.shared.open(URL(filePath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
        })
        menu.addItem(.separator())
        menu.addItem(item("Pause desktop", m.paused) { m.paused.toggle() })
        menu.addItem(item("Pause on battery", m.settings.pauseOnBattery) { m.settings.pauseOnBattery.toggle() })
        menu.addItem(item("Show AI usage", m.settings.ai) { m.settings.ai.toggle() })
        menu.addItem(item("Open at login", m.openAtLogin) { m.openAtLogin.toggle() })
        menu.addItem(.separator())
        menu.addItem(item("Quit \(appName)") { NSApp.terminate(nil) })
    }

    private func buildMainMenu() {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let top = NSMenuItem(); top.submenu = NSMenu(title: title); items.forEach { top.submenu?.addItem($0) }; bar.addItem(top)
        }
        add(appName, [NSMenuItem(title: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""), .separator(),
                      NSMenuItem(title: "Hide \(appName)", action: #selector(NSApplication.hide), keyEquivalent: "h"),
                      NSMenuItem(title: "Quit \(appName)", action: #selector(NSApplication.terminate), keyEquivalent: "q")])
        let model = model
        let addVideo = BlockItem(title: "Add video or picture…", key: "o") { pickFiles(model) }
        add("File", [addVideo, NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose), keyEquivalent: "w")])
        add("Window", [NSMenuItem(title: appName, action: #selector(openWindow), keyEquivalent: "0"),
                       NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")])
        NSApp.mainMenu = bar
    }
}

final class BlockItem: NSMenuItem {
    private let block: () -> Void
    init(title: String, key: String = "", block: @escaping () -> Void) {
        self.block = block
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { block() }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.regular)
NSApp.run()
