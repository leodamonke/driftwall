import SwiftUI
import UniformTypeIdentifiers

/// Same as @State. The SDK's @State is now a macro that only ships with full Xcode, and this builds without it.
@propertyWrapper struct Local<Value>: DynamicProperty {
    private let state: State<Value>
    init(wrappedValue: Value) { state = State(initialValue: wrappedValue) }
    var wrappedValue: Value { get { state.wrappedValue } nonmutating set { state.wrappedValue = newValue } }
    var projectedValue: Binding<Value> { state.projectedValue }
}

struct LoopPlayer: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> LoopView { LoopView(glass: true) }
    func updateNSView(_ view: LoopView, context: Context) { view.show(url) }
    static func dismantleNSView(_ view: LoopView, coordinator: ()) { view.playing = false }
}

struct ContentView: View {
    @Bindable var model: Model
    @Local private var dropping = false
    @Local private var kind: Kind?
    @Local private var panel: Panel?
    enum Panel { case weather, ai, settings }

    private var shown: [Scene] { model.scenes.filter { kind == nil || $0.kind == kind } }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LoopPlayer(url: model.scene.url(model.mood)).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text(model.scene.title).font(.system(size: 22, weight: .semibold, design: .rounded)).lineLimit(1).contentTransition(.opacity)
                    if model.scene.moods { Label(model.mood.title, systemImage: model.mood.icon).font(.system(size: 13, weight: .medium)).opacity(0.85) }
                    Spacer(minLength: 12)
                    places
                }
                .padding(.horizontal, 20)
                kinds.padding(.horizontal, 20)
                filmstrip
            }
            .padding(.vertical, 16)
            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .rect(cornerRadius: 26))
            .padding(16)
        }
        // the lit edge of a pane of glass
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.12), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).ignoresSafeArea().allowsHitTesting(false) }
        .overlay(alignment: .topTrailing) { corner.padding(.top, 14).padding(.trailing, 20) }
        .animation(.smooth(duration: 0.4), value: model.scene)
        .frame(minWidth: 880, minHeight: 580)
        .preferredColorScheme(.dark)
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 3).padding(8).ignoresSafeArea()
            }
        }
        .dropDestination(for: URL.self) { urls, _ in model.add(urls); return !urls.isEmpty } isTargeted: { dropping = $0 }
        .alert("That didn't work", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") {}
        } message: { Text(model.error ?? "") }
    }

    private var corner: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                pill("Weather", "cloud.sun.fill", model.settings.city != nil && !model.settings.weatherOn.isEmpty, floating: true) { panel = .weather }
                    .popover(isPresented: open(.weather), arrowEdge: .bottom) {
                        Form { WeatherSection(model: model) }.formStyle(.grouped).frame(width: 380).fixedSize(horizontal: false, vertical: true)
                    }
                pill("AI usage", "gauge.with.needle", model.settings.ai, floating: true) { panel = .ai }
                    .popover(isPresented: open(.ai), arrowEdge: .bottom) { AIPanel(model: model) }
                Button { panel = .settings } label: { Image(systemName: "gearshape.fill").frame(width: 40, height: 40).contentShape(.circle) }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(.black.opacity(0.35)).interactive(), in: .circle)
                    .help("Settings").accessibilityLabel("Settings")
                    .popover(isPresented: open(.settings), arrowEdge: .bottom) { SettingsPanel(model: model) }
            }
        }
    }
    private func open(_ p: Panel) -> Binding<Bool> { Binding(get: { panel == p }, set: { if !$0, panel == p { panel = nil } }) }

    private var places: some View {
        HStack(spacing: 8) {
                pill("Desktop", "menubar.dock.rectangle", model.settings.desktop) { model.settings.desktop.toggle() }
                pill("Lock Screen", "lock.fill", model.slots.contains(.lock)) { model.set(.lock, !model.slots.contains(.lock)) }
                    .help("macOS uses one picture for both, so this also sets your normal wallpaper. Switch it off to get yours back.")
                pill("Screensaver", "sparkles.tv", model.slots.contains(.saver)) { model.set(.saver, !model.slots.contains(.saver)) }
        }
    }

    private func pill(_ title: String, _ icon: String, _ on: Bool, floating: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: on ? "checkmark" : icon).contentTransition(.symbolEffect(.replace)).frame(width: 18) }
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 16).padding(.vertical, 11)
                .foregroundStyle(on ? .black : .white)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .background(.white.opacity(floating ? 0 : on ? 0.92 : 0.14), in: .capsule)
        .glassEffect(floating ? Glass.regular.tint(on ? .white.opacity(0.9) : .black.opacity(0.35)).interactive() : .identity, in: .capsule)
        .animation(.smooth(duration: 0.25), value: on)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(on ? "On" : "Off")
    }

    private var kinds: some View {
        HStack(spacing: 20) {
            ForEach([nil] + Kind.allCases.filter { k in model.scenes.contains { $0.kind == k } }, id: \.self) { k in
                Button { kind = k } label: {
                    Text(k?.rawValue ?? "All").font(.system(size: 13, weight: kind == k ? .semibold : .regular))
                        .opacity(kind == k ? 1 : 0.7).padding(.vertical, 4).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(kind == k ? .isSelected : [])
            }
        }
    }

    private var filmstrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                Button { pickFiles(model) } label: {
                    VStack(spacing: 6) {
                        if model.adding > 0 { ProgressView().controlSize(.small); Text("Adding…").font(.caption) }
                        else { Image(systemName: "plus").font(.title2); Text("Your video or picture").font(.caption) }
                    }
                    .frame(width: 148, height: 88).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 12))
                .help("MP4, MOV, AVI, GIF, PNG, JPEG and more. You can also drop files anywhere in this window.")
                ForEach(shown) { scene in
                    Thumb(scene: scene, mood: model.mood, selected: scene == model.scene, progress: model.progress[scene.id]) { model.pick(scene) }
                        .contextMenu {
                            Button(scene.files.isEmpty ? "Move to Trash" : "Remove", systemImage: "trash", role: .destructive) { model.remove(scene) }.disabled(!model.canRemove(scene))
                        }
                        .accessibilityAction(named: "Remove") { model.remove(scene) }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 4)
        }
        .scrollIndicators(.never)
    }
}

/// "Show on: Desktop, Lock Screen, Screensaver" for one kind of bubble.
private struct PlacePicker: View {
    @Binding var places: Set<Place>
    var body: some View {
        ForEach(Place.allCases, id: \.self) { p in
            Toggle("Show on \(p.title)", isOn: Binding(get: { places.contains(p) }, set: { if $0 { places.insert(p) } else { places.remove(p) } }))
        }
    }
}

private struct AIPanel: View {
    @Bindable var model: Model
    var body: some View {
        Form {
            Section {
                Toggle("Show AI usage", isOn: $model.settings.ai)
            } footer: { Text("Shows how much of your Claude and ChatGPT limits you have used. Your sign-in stays with each company's own tool on this Mac. \(appName) never sees it.") }
            if model.settings.ai {
                Section("Accounts") {
                    ForEach(Assistant.allCases, id: \.self) { a in
                        LabeledContent {
                            if let r = model.usage[a], !model.failing.contains(a) || r.age == nil {
                                VStack(alignment: .trailing) { ForEach(r.current, id: \.name) { Text("\($0.name): \($0.usedText)") } }
                            } else if model.checking { ProgressView().controlSize(.small) }
                            else if Usage.path(a) == nil { Button("Get \(a.toolName)…") { model.signIn(a) } }
                            else { Button("Sign in…") { model.signIn(a) } }
                        } label: {
                            Text(a.title)
                            Text(model.usage[a] != nil && model.failing.contains(a) ? "Can't reach \(a.toolName) right now. Showing the last numbers." : model.usage[a] != nil ? "Connected through \(a.toolName)" : Usage.path(a) == nil ? "Needs the free \(a.toolName) tool" : "Opens Terminal, then your browser")
                        }
                    }
                    LabeledContent {
                        Link("Open usage page", destination: URL(string: "https://gemini.google.com/usage")!)
                    } label: { Text("Gemini"); Text("Google only shows this on its website") }
                    LabeledContent(model.checked.map { "Checked at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Checking…") { Button("Check now") { model.refreshUsage() }.disabled(model.checking) }
                }
                Section { PlacePicker(places: $model.settings.usageOn) } footer: { Text(moveHint) }
            }
        }
        .formStyle(.grouped).frame(width: 400).fixedSize(horizontal: false, vertical: true)
        .onAppear { model.refreshUsage() }
    }
}

private let moveHint = "Drag a widget on your desktop to move it. Hold Shift to place it exactly."

private struct WeatherSection: View {
    @Bindable var model: Model
    @Local private var city = ""
    var body: some View {
        Section {
            TextField("City", text: $city, prompt: Text("Type your city")).onSubmit { model.setCity(city) }
            if model.findingCity { LabeledContent("Looking for \(city)…") { ProgressView().controlSize(.small) } }
            else if let note = model.cityNote { Label(note, systemImage: "exclamationmark.triangle") }
            else if let w = model.weather { LabeledContent("Now in \(w.city)", value: "\(w.degrees(model.settings.inFahrenheit)), \(w.text)") }
            else if let c = model.settings.city { Text(model.settings.weatherOn.isEmpty ? "Choose where to show it below." : "Waiting for the weather in \(c.name)…") }
            else { Text("No city yet, so there is no weather to show.") }
            Picker("Temperature", selection: $model.settings.inFahrenheit) { Text("°C").tag(false); Text("°F").tag(true) }.pickerStyle(.segmented)
            PlacePicker(places: $model.settings.weatherOn)
        } header: { Text("Weather") } footer: { Text("\(moveHint) Weather data from MET Norway.") }
        .onAppear { city = model.settings.city?.name ?? "" }
        .onDisappear { model.setCity(city) }
        .task(id: city) {  // saves by itself when typing stops
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { model.setCity(city) }
        }
    }
}

private struct SettingsPanel: View {
    @Bindable var model: Model
    var body: some View {
        Form {
            WeatherSection(model: model)
            Section {
                Toggle("Follow the time of day", isOn: $model.settings.followTime)
                if model.settings.followTime {
                    hour("Sunrise from", $model.settings.schedule.dawn)
                    hour("Day from", $model.settings.schedule.day)
                    hour("Sunset from", $model.settings.schedule.dusk)
                    hour("Night from", $model.settings.schedule.night)
                } else {
                    Picker("Light", selection: $model.settings.mood) { ForEach(Mood.allCases, id: \.self) { Text($0.title) } }
                }
            } header: { Text("Light") } footer: { Text("For \(Library.builtIn.filter(\.moods).map(\.title).formatted()).") }
            if !model.notHere.isEmpty {
                Section {
                    LabeledContent {
                        Button(model.settings.getAll == true ? "Stop" : "Download all") { model.settings.getAll = model.settings.getAll != true }
                    } label: {
                        Text("\(model.notHere.count) more to download")
                        Text(model.waiting ? "Waiting for Wi-Fi…" : model.settings.getAll == true ? "Downloading…" : left)
                    }
                } header: { Text("Backgrounds") } footer: { Text("Or click one in the gallery to get just that one.") }
            }
            Section {
                ForEach(model.removed) { s in LabeledContent(s.title) { Button("Bring back") { model.bringBack([s]) } } }
                if model.removed.count > 1 { Button("Bring all back") { model.bringBack(model.removed) } }
            } header: { Text("Removed backgrounds") } footer: { Text("Right-click a background in the gallery to remove it. It stays removed after updates.") }
            Section("Mac") {
                Toggle("Open at login", isOn: $model.openAtLogin)
                Toggle("Pause on battery", isOn: $model.settings.pauseOnBattery)
            }
        }
        .formStyle(.grouped).frame(width: 380, height: 520)
    }
    private var left: String { Int64(model.notHere.flatMap(\.missing).compactMap { Downloads.list[$0]?.size }.reduce(0, +)).formatted(.byteCount(style: .file)) }
    private func hour(_ title: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(0..<24, id: \.self) { h in Text(Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: .now)!.formatted(.dateTime.hour())) }
        }
    }
}

private struct Thumb: View {
    let scene: Scene, mood: Mood, selected: Bool, progress: Double?, action: () -> Void
    @Local private var image: CGImage?
    @Local private var hover = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                if let image { Image(decorative: image, scale: 2).resizable().scaledToFill() } else { Color.white.opacity(0.08) }
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                Text(scene.title).font(.caption.weight(.medium)).lineLimit(1).padding(8)
            }
            .frame(width: 148, height: 88)
            .overlay(alignment: .topTrailing) {
                Group {
                    if let progress { ProgressView(value: progress).progressViewStyle(.circular).controlSize(.small).tint(.white) }
                    else if !scene.missing.isEmpty { Image(systemName: "arrow.down.circle.fill").font(.system(size: 16)).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.45)) }
                }.padding(7)
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(selected ? 1 : 0.18), lineWidth: selected ? 2.5 : 1) }
            .scaleEffect(hover && !still ? 1.04 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.smooth(duration: 0.2), value: hover)
        .accessibilityLabel(scene.title)
        .accessibilityValue(progress != nil ? "Downloading" : scene.missing.isEmpty ? "" : "Not downloaded yet")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .task(id: scene.moods ? mood : .day) { image = await scene.thumbnail(mood) ?? image }
    }
}

func pickFiles(_ model: Model) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.movie, .image, .avi] + ["mkv", "webm"].compactMap { UTType(filenameExtension: $0) }
    panel.allowsMultipleSelection = true
    panel.directoryURL = .downloadsDirectory
    panel.message = "Choose videos or pictures"
    if panel.runModal() == .OK { model.add(panel.urls) }
}
