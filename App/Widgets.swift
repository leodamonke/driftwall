import AppKit
import SwiftUI

/// What a bubble shows. Each one is its own small window on the desktop, so it can be dragged.
enum Widget: Equatable, Identifiable {
    case weather(Weather, fahrenheit: Bool)
    case usage(Assistant, Reading?)
    var id: String { switch self { case .weather: "weather"; case .usage(let a, _): a.rawValue } }
}

/// Where a widget sits: a share of the room left over beside it, so it keeps its place on any screen.
struct Spot: Codable, Equatable {
    var x: Double, y: Double
    init(x: Double, y: Double) { (self.x, self.y) = (x, y) }
    init(_ r: CGRect, in room: CGRect) {
        x = room.width > r.width ? (r.minX - room.minX) / (room.width - r.width) : 0
        y = room.height > r.height ? (r.minY - room.minY) / (room.height - r.height) : 0
    }
    func rect(_ size: CGSize, in room: CGRect) -> CGRect {
        CGRect(x: room.minX + x * (room.width - size.width), y: room.minY + y * (room.height - size.height), width: size.width, height: size.height)
    }
}

enum Layout {
    static let margin = 24.0, gap = 14.0

    /// The nearest free place: a five by five grid over the screen, plus every place that lines up beside another widget.
    static func snap(_ r: CGRect, in room: CGRect, others: [CGRect]) -> CGRect {
        let area = room.insetBy(dx: margin, dy: margin)
        let steps = [0, 0.25, 0.5, 0.75, 1.0]
        var xs = steps.map { area.minX + $0 * (area.width - r.width) }, ys = steps.map { area.minY + $0 * (area.height - r.height) }
        for o in others {
            xs += [o.minX, o.maxX - r.width, o.maxX + gap, o.minX - gap - r.width]
            ys += [o.minY, o.maxY - r.height, o.maxY + gap, o.minY - gap - r.height]
        }
        var best = r, distance = Double.infinity
        for x in xs { for y in ys {
            let c = CGRect(x: x, y: y, width: r.width, height: r.height), d = hypot(x - r.minX, y - r.minY)
            if d < distance, area.insetBy(dx: -1, dy: -1).contains(c), !others.contains(where: { $0.insetBy(dx: 1 - gap, dy: 1 - gap).intersects(c) }) { (best, distance) = (c, d) }
        } }
        return best
    }

    /// Places every widget. Those never moved form a row from the bottom left, around the ones that were.
    static func place(_ widgets: [(id: String, size: CGSize)], spots: [String: Spot], in room: CGRect) -> [String: CGRect] {
        var placed: [String: CGRect] = [:]
        for w in widgets { if let s = spots[w.id] { placed[w.id] = s.rect(w.size, in: room) } }
        for w in widgets where spots[w.id] == nil {
            var c = CGRect(origin: CGPoint(x: room.minX + margin, y: room.minY + margin), size: w.size)
            while let o = placed.values.first(where: { $0.insetBy(dx: 1 - gap, dy: 1 - gap).intersects(c) }), c.maxY < room.maxY {
                c.origin.x = o.maxX + gap
                if c.maxX > room.maxX - margin { c.origin = CGPoint(x: room.minX + margin, y: c.minY + w.size.height + gap) }  // next row
            }
            placed[w.id] = c
        }
        return placed
    }

    /// macOS shows the picture and password at the bottom middle of the lock screen. A row that would sit behind them moves up as one.
    static func clearSignIn(_ placed: [String: CGRect], in room: CGRect) -> [String: CGRect] {
        // shortcut: the size of that area is an estimate, macOS doesn't say; measure it again if Apple changes the lock screen
        let area = CGRect(x: room.midX - 160, y: room.minY, width: 320, height: 210)
        guard placed.values.contains(where: { $0.intersects(area) }) else { return placed }
        let low = placed.filter { $0.value.minY < area.maxY }, up = area.maxY + gap - low.values.map(\.minY).min()!
        let moved = placed.mapValues { $0.minY < area.maxY ? $0.offsetBy(dx: 0, dy: up) : $0 }
        let clash = moved.contains { a in moved.contains { $0.key != a.key && $0.value.intersects(a.value) } || a.value.maxY > room.maxY }
        return clash ? placed : moved
    }

    static func selfTest() {
        let room = CGRect(x: 0, y: 40, width: 1400, height: 860), a = CGSize(width: 244, height: 100)
        let corner = snap(CGRect(x: 1100, y: 700, width: 244, height: 100), in: room, others: [])
        precondition(corner.maxX == 1376 && corner.maxY == 876)
        let row = place([("a", a), ("b", a), ("c", a)], spots: [:], in: room)
        precondition(row["a"]!.origin == CGPoint(x: 24, y: 64) && row["c"]!.origin == CGPoint(x: 540, y: 64))
        for (i, r) in row { for (j, s) in row where i != j { precondition(!r.intersects(s)) } }
        let up = clearSignIn(row, in: room), side = ["a": CGRect(x: 24, y: 64, width: 244, height: 100)]
        precondition(up["a"]!.origin == CGPoint(x: 24, y: 264) && up["c"]!.origin == CGPoint(x: 540, y: 264) && clearSignIn(side, in: room) == side)
        let free = CGRect(x: 333, y: 444, width: 244, height: 100), back = Spot(free, in: room).rect(a, in: room)
        precondition(abs(back.minX - 333) < 0.01 && abs(back.minY - 444) < 0.01)
    }
}

/// The widget windows: above the desktop icons, below every app.
final class Widgets {
    private var panels: [String: WidgetPanel] = [:]
    private var widgets: [Widget] = [], spots: [String: Spot] = [:]
    private var observer: Any?
    private let outline = WidgetPanel()
    /// Every widget's place after a drag. All of them, so the ones left alone stay where they are.
    var moved: ([String: Spot]) -> Void = { _ in }

    init() {
        let line = NSHostingView(rootView: RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.12))
            .strokeBorder(.white.opacity(0.75), style: .init(lineWidth: 2, dash: [7, 5])))
        outline.contentView = line
        outline.ignoresMouseEvents = true
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            show(widgets, spots)
        }
    }

    func show(_ widgets: [Widget], _ spots: [String: Spot]) {
        (self.widgets, self.spots) = (widgets, spots)
        if panels.values.contains(where: \.dragging) { return }  // drawn again when it is dropped
        var used = Set<String>()
        for (n, screen) in NSScreen.screens.enumerated() {
            for w in widgets {
                let key = "\(n) \(w.id)"
                used.insert(key)
                let p = panels[key] ?? WidgetPanel()
                panels[key] = p
                p.set(w)
                p.dragged = { [weak self] free in self?.drag(key, screen, free) }
                p.dropped = { [weak self] free in self?.drop(key, w.id, screen, free) }
            }
            let places = Layout.place(widgets.map { ($0.id, panels["\(n) \($0.id)"]!.size) }, spots: spots, in: screen.visibleFrame)
            for w in widgets {
                let p = panels["\(n) \(w.id)"]!
                p.setFrame(places[w.id]!, display: true)
                if !p.isVisible { p.orderFrontRegardless() }
            }
        }
        for (key, p) in panels where !used.contains(key) { p.orderOut(nil); panels[key] = nil }
    }

    private func target(_ key: String, _ screen: NSScreen, _ free: Bool) -> CGRect {
        let room = screen.visibleFrame, n = key.prefix { $0 != " " }
        var r = panels[key]!.frame
        if free {
            r.origin.x = min(max(r.minX, room.minX), room.maxX - r.width)
            r.origin.y = min(max(r.minY, room.minY), room.maxY - r.height)
            return r
        }
        return Layout.snap(r, in: room, others: panels.filter { $0.key != key && $0.key.hasPrefix("\(n) ") }.map(\.value.frame))
    }

    private func drag(_ key: String, _ screen: NSScreen, _ free: Bool) {
        if free { outline.orderOut(nil); return }
        outline.setFrame(target(key, screen, false), display: true)
        outline.order(.below, relativeTo: panels[key]!.windowNumber)
    }

    private func drop(_ key: String, _ id: String, _ screen: NSScreen, _ free: Bool) {
        outline.orderOut(nil)
        let end = target(key, screen, free)
        NSAnimationContext.runAnimationGroup {
            $0.duration = free || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.28
            $0.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.2, 0.35, 1)
            panels[key]!.animator().setFrame(end, display: true)
        } completionHandler: { [weak self] in
            guard let self else { return }
            let n = key.prefix { $0 != " " }
            var all = spots
            for w in widgets { if let p = panels["\(n) \(w.id)"] { all[w.id] = Spot(w.id == id ? end : p.frame, in: screen.visibleFrame) } }
            moved(all)
        }
    }
}

final class WidgetPanel: NSPanel {
    private var host: WidgetHost?
    private(set) var size = CGSize.zero
    private(set) var dragging = false
    private var grip = CGPoint.zero
    var dragged: (Bool) -> Void = { _ in }, dropped: (Bool) -> Void = { _ in }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .init(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
    }

    /// Always redrawn: what it says also depends on the time ("As of 7:30").
    func set(_ widget: Widget) {
        if let host { host.rootView = WidgetView(widget: widget) } else {
            host = WidgetHost(rootView: WidgetView(widget: widget))
            host!.toolTip = "Drag to move. Hold Shift to place it exactly."
            contentView = host
        }
        size = host!.fittingSize
    }

    // Every event lands here: the views inside are only a picture.
    override func sendEvent(_ e: NSEvent) {
        let mouse = NSEvent.mouseLocation
        switch e.type {
        case .leftMouseDown: grip = CGPoint(x: mouse.x - frame.minX, y: mouse.y - frame.minY)
        case .leftMouseDragged:
            if !dragging { dragging = true; NSCursor.closedHand.push(); orderFrontRegardless() }
            setFrameOrigin(CGPoint(x: mouse.x - grip.x, y: mouse.y - grip.y))
            dragged(e.modifierFlags.contains(.shift))
        case .leftMouseUp:
            guard dragging else { return }
            dragging = false
            NSCursor.pop()
            dropped(e.modifierFlags.contains(.shift))
        default: super.sendEvent(e)
        }
    }
}

private final class WidgetHost: NSHostingView<WidgetView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}
