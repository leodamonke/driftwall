import AppKit
import CoreLocation
import MapKit
import SwiftUI

enum Place: String, CaseIterable, Codable { case desktop, lock, saver
    var title: String { ["desktop": "Desktop", "lock": "Lock Screen", "saver": "Screensaver"][rawValue]! }
}

// MARK: - Weather

struct Weather: Equatable { var city: String, celsius: Double, symbol: String, text: String
    func degrees(_ f: Bool) -> String { "\(Int((f ? celsius * 9 / 5 + 32 : celsius).rounded()))°\(f ? "F" : "C")" }
}

struct City: Codable, Equatable { var name: String, lat: Double, lon: Double }

enum Forecast {
    /// Apple looks the city up; only rounded coordinates go to the weather service.
    static func find(_ text: String) async throws -> City {
        guard let p = try? await MKGeocodingRequest(addressString: text)?.mapItems.first, case let l = p.location.coordinate
        else { throw SystemWallpaper.Failure(errorDescription: "Couldn't find \(text). Try the city and country, like “Montreal, Canada”.") }
        return City(name: p.addressRepresentations?.cityName ?? p.name ?? text, lat: (l.latitude * 100).rounded() / 100, lon: (l.longitude * 100).rounded() / 100)
    }

    /// MET Norway: free for any app, asks only for credit and an app name in the request.
    static func load(_ c: City) async throws -> Weather {
        var r = URLRequest(url: URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(c.lat)&lon=\(c.lon)")!)
        r.setValue("Driftwall/1.1 \(Shared.appID)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: r)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try parse(data, city: c.name)
    }

    static func parse(_ data: Data, city: String, date: Date = .now) throws -> Weather {
        struct Reply: Decodable {
            struct P: Decodable { let timeseries: [T] }
            struct T: Decodable { let time: Date; let data: D }
            struct D: Decodable { let instant: I; let next_1_hours: N?; let next_6_hours: N? }
            struct I: Decodable { let details: [String: Double] }
            struct N: Decodable { let summary: S }
            struct S: Decodable { let symbol_code: String }
            let properties: P
        }
        let json = JSONDecoder()
        json.dateDecodingStrategy = .iso8601
        // the hour closest to now, since the list can start in the past
        guard let now = try json.decode(Reply.self, from: data).properties.timeseries.min(by: { abs($0.time.timeIntervalSince(date)) < abs($1.time.timeIntervalSince(date)) })?.data,
              let degrees = now.instant.details["air_temperature"] else { throw URLError(.cannotParseResponse) }
        let (symbol, text) = look((now.next_1_hours ?? now.next_6_hours)?.summary.symbol_code ?? "")
        return Weather(city: city, celsius: degrees, symbol: symbol, text: text)
    }

    static func look(_ code: String) -> (String, String) {
        let night = code.hasSuffix("_night")
        if code.contains("thunder") { return ("cloud.bolt.rain.fill", "Thunder") }
        if code.contains("sleet") { return ("cloud.sleet.fill", "Sleet") }
        if code.contains("snow") { return ("cloud.snow.fill", "Snow") }
        if code.contains("heavyrain") { return ("cloud.heavyrain.fill", "Heavy rain") }
        if code.contains("rain") { return ("cloud.rain.fill", "Rain") }
        if code.contains("fog") { return ("cloud.fog.fill", "Fog") }
        if code.hasPrefix("clearsky") { return (night ? "moon.stars.fill" : "sun.max.fill", "Clear") }
        if code.hasPrefix("fair") || code.hasPrefix("partly") { return (night ? "cloud.moon.fill" : "cloud.sun.fill", "Partly cloudy") }
        return ("cloud.fill", "Cloudy")
    }
}

// MARK: - AI usage

/// One limit as the company's own tool reports it.
struct Limit: Codable, Equatable { var name: String, used: Double
    var resets: String?, until: Date?
    /// Says "used", as Claude and ChatGPT do on their own pages.
    var usedText: String { "\(Int(used.rounded()))% used" }
}

/// The last answer we got. It stays on screen, with its age, when a later check fails.
struct Reading: Codable, Equatable { var limits: [Limit], at: Date
    /// A limit that has started over since is no longer true, so it goes.
    var current: [Limit] { limits.filter { ($0.until ?? at + 5 * 3600) > .now } }
    var age: String? { at.timeIntervalSinceNow < -360 ? "As of \(at.formatted(Calendar.current.isDateInToday(at) ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day().hour().minute()))" : nil }
}

enum Assistant: String, CaseIterable, Codable { case claude, chatgpt
    var title: String { self == .claude ? "Claude" : "ChatGPT" }
    var tint: Color { self == .claude ? Color(red: 0.87, green: 0.48, blue: 0.35) : Color(red: 0.55, green: 0.80, blue: 0.95) }
    var tool: String { self == .claude ? "claude" : "codex" }
    var toolName: String { self == .claude ? "Claude Code" : "Codex" }
    var signIn: String { self == .claude ? "auth login" : "login" }
    var install: URL { URL(string: self == .claude ? "https://code.claude.com/docs/en/setup" : "https://developers.openai.com/codex/cli")! }
}

/// Asks the official command line tools, which use the person's own sign-in. We never see or store a password or token.
enum Usage {
    static func path(_ a: Assistant) -> String? {
        let home = NSHomeDirectory()
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.claude/local", "\(home)/.npm-global/bin", "\(home)/.bun/bin"]
            .map { "\($0)/\(a.tool)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Nil when signed out or when the tool answers in a way we don't know. Never a guess.
    static func load(_ a: Assistant) async -> [Limit]? {
        guard let tool = path(a) else { return nil }
        let limits: [Limit] = await Task.detached {
            switch a {
            case .claude:
                return parseClaude(run(tool, ["-p", "/usage", "--setting-sources", "", "--strict-mcp-config", "--no-session-persistence"], input: ""))
            case .chatgpt:
                let hello = #"{"id":0,"method":"initialize","params":{"clientInfo":{"name":"driftwall","title":"Driftwall","version":"1.1"}}}"#
                return parseCodex(run(tool, ["app-server"], input: [hello, #"{"method":"initialized"}"#, #"{"id":1,"method":"account/rateLimits/read"}"#].joined(separator: "\n") + "\n",
                                      until: "\"id\":1,"))
            }
        }.value
        return limits.isEmpty ? nil : limits
    }

    static func parseClaude(_ text: String) -> [Limit] {
        text.split(separator: "\n").compactMap { line in
            guard let m = line.firstMatch(of: #/^Current (session|week)(?: \((.+?)\))?: (\d+(?:\.\d+)?)% used(?:.*?resets (.+?)(?: \((.*)\))?$)?/#) else { return nil }
            let name = m.1 == "session" ? "5 hours" : m.2 == nil || m.2 == "all models" ? "Week" : "Week, \(m.2!)"
            return Limit(name: name, used: Double(m.3)!, resets: m.4.map { String($0) }, until: m.4.flatMap { date(String($0), m.5.flatMap { $0 }.map { String($0) }) })
        }
    }

    /// "Dec 26 at 11:10pm" or "Jan 1, 2027 at 2pm"
    static func date(_ text: String, _ zone: String?) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone.flatMap { TimeZone(identifier: $0) } ?? .current
        f.defaultDate = Calendar.current.dateInterval(of: .year, for: .now)?.start  // fills in the year when it is left out
        for format in ["MMM d, yyyy 'at' h:mma", "MMM d, yyyy 'at' ha", "MMM d 'at' h:mma", "MMM d 'at' ha"] {
            f.dateFormat = format
            guard let d = f.date(from: text) else { continue }
            // "Jan 1" read in December means next year
            return !format.contains("y") && d.timeIntervalSinceNow < -180 * 86400 ? Calendar.current.date(byAdding: .year, value: 1, to: d) : d
        }
        return nil
    }

    static func parseCodex(_ text: String) -> [Limit] {
        struct Reply: Decodable { let id: Int?; let result: R? }
        struct R: Decodable { let rateLimits: L }
        struct L: Decodable { let primary: W?; let secondary: W? }
        struct W: Decodable { let usedPercent: Double; let windowDurationMins: Int?; let resetsAt: Double? }
        for line in text.split(separator: "\n") {
            guard let r = try? JSONDecoder().decode(Reply.self, from: Data(line.utf8)), r.id == 1, let l = r.result?.rateLimits else { continue }
            return [l.primary, l.secondary].compactMap { $0 }.map { w in
                let name = switch w.windowDurationMins { case 300: "5 hours"; case 10080: "Week"; case 43200: "Month"; case let m?: "\(m / 60) hours"; case nil: "Limit" }
                let date = w.resetsAt.map { Date(timeIntervalSince1970: $0) }
                return Limit(name: name, used: w.usedPercent, resets: date?.formatted(.dateTime.month(.abbreviated).day().hour().minute()), until: date)
            }
        }
        return []
    }

    /// Runs a tool with text on stdin. Stops at `until`, when it exits, or after 30 seconds.
    private static func run(_ tool: String, _ args: [String], input: String, until: String? = nil) -> String {
        let p = Process(), out = Pipe(), feed = Pipe()
        p.executableURL = URL(filePath: tool)
        p.arguments = args
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.environment = ProcessInfo.processInfo.environment.merging(["PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]) { $1 }
        p.standardOutput = out
        p.standardInput = feed
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        // read on the side, so a tool that hangs can never block the next check
        let done = DispatchSemaphore(value: 0), lock = NSLock()
        nonisolated(unsafe) var data = Data()
        out.fileHandleForReading.readabilityHandler = { h in
            let chunk = h.availableData
            lock.withLock { data.append(chunk) }
            if chunk.isEmpty || until.map({ u in lock.withLock { data.last == 10 && String(decoding: data, as: UTF8.self).contains(u) } }) == true { h.readabilityHandler = nil; done.signal() }
        }
        try? feed.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        if until == nil { try? feed.fileHandleForWriting.close() }
        let late = done.wait(timeout: .now() + 30) == .timedOut
        out.fileHandleForReading.readabilityHandler = nil
        p.terminate()
        if late { kill(p.processIdentifier, SIGKILL) }
        return lock.withLock { String(decoding: data, as: UTF8.self) }
    }

    static func selfTest() {
        let c = parseClaude("You are using your subscription\n\nCurrent session: 17% used · 15m of 5h · resets Dec 26 at 11:10pm (America/Toronto)\nCurrent week (all models): 31% used · day 2 of 7 · resets Jan 1, 2027 at 2pm (America/Toronto)\nLast 24h · 80 requests")
        precondition(c == [Limit(name: "5 hours", used: 17, resets: "Dec 26 at 11:10pm", until: date("Dec 26 at 11:10pm", "America/Toronto")), Limit(name: "Week", used: 31, resets: "Jan 1, 2027 at 2pm", until: ISO8601DateFormatter().date(from: "2027-01-01T19:00:00Z"))], "\(c)")
        precondition(c[0].until != nil)
        let old = Reading(limits: [Limit(name: "a", used: 1, until: .now - 1), Limit(name: "b", used: 2, until: .now + 9)], at: .now - 3600)
        precondition(old.current.map(\.name) == ["b"] && old.age != nil && Reading(limits: [], at: .now).age == nil)
        let g = parseCodex(#"{"id":0,"result":{}}"# + "\n" + #"{"id":1,"result":{"rateLimits":{"primary":{"usedPercent":4,"windowDurationMins":300,"resetsAt":null},"secondary":{"usedPercent":50,"windowDurationMins":10080,"resetsAt":null}}}}"#)
        precondition(g == [Limit(name: "5 hours", used: 4, resets: nil), Limit(name: "Week", used: 50, resets: nil)])
        precondition(parseClaude("Please run /login").isEmpty && parseCodex("oops").isEmpty)
        let w = try! Forecast.parse(Data(#"{"properties":{"timeseries":[{"time":"2026-01-01T00:00:00Z","data":{"instant":{"details":{"air_temperature":9}}}},{"time":"2026-01-01T01:00:00Z","data":{"instant":{"details":{"air_temperature":-3.2}},"next_1_hours":{"summary":{"symbol_code":"lightsnow"}}}}]}}"#.utf8), city: "X", date: ISO8601DateFormatter().date(from: "2026-01-01T00:50:00Z")!)
        precondition(w == Weather(city: "X", celsius: -3.2, symbol: "cloud.snow.fill", text: "Snow") && w.degrees(true) == "26°F" && w.degrees(false) == "-3°C")
    }
}

// MARK: - What it looks like

/// Drawn live on the desktop, and as a picture for the lock screen and screensaver (so no system glass here).
struct WidgetView: View {
    let widget: Widget

    var body: some View {
        Group {
            switch widget {
            case .weather(let weather, let fahrenheit):
                HStack(spacing: 14) {
                    Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: 34)).frame(width: 46)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(weather.degrees(fahrenheit))
                            .font(.system(size: 30, weight: .semibold, design: .rounded))
                        Text("\(weather.text) · \(weather.city)").font(.system(size: 13, weight: .medium)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .frame(width: 208, alignment: .leading)
            case .usage(let assistant, let reading):
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(assistant.title).font(.system(size: 14, weight: .semibold, design: .rounded))
                        if let age = reading?.age { Text(age).font(.system(size: 12)).opacity(0.8) }
                    }
                    if let limits = reading?.current, !limits.isEmpty { HStack(spacing: 18) { ForEach(limits, id: \.name) { ring($0, assistant.tint).frame(width: 188, alignment: .leading) } } }
                    else { Text("Can't read usage right now.\nTrying again every minute.").font(.system(size: 13)).opacity(0.8) }
                }
            }
        }
        // the same size whatever they say, so nothing shifts when the numbers change
        .frame(height: 72)
        .modifier(Bubble())
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    private func ring(_ l: Limit, _ tint: Color) -> some View {
        let left = max(0, 100 - l.used)
        return HStack(spacing: 10) {
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 5)
                Circle().trim(from: 0, to: min(l.used, 100) / 100).stroke(tint, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(l.used.rounded()))").font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(l.name): \(l.usedText)").font(.system(size: 13, weight: .semibold))
                Text("\(Int(left.rounded()))% left").font(.system(size: 12)).opacity(0.8)
                if let r = l.resets { Text("Resets \(r)").font(.system(size: 11)).opacity(0.65).lineLimit(1).minimumScaleFactor(0.7) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Bubble: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 18).padding(.vertical, 14)
            .background(Color(red: 0.05, green: 0.06, blue: 0.10).opacity(0.62), in: .rect(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
    }
}
