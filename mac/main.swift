import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

struct Song: Decodable, Equatable {
    let name: String
    let artist: String
    let album: String?
    let art: String?
    let at: Double?
    let seen: Double?
    let verdict: String?
}

struct Alert: Decodable {
    let id: String
    let title: String
    let text: String
}

struct PlayCounts: Decodable {
    let song: Int?
    let artist: Int?
}

struct Accounts: Decodable {
    let apple: String
    let ownApple: Bool
    let lastfm: String?
    let helper: Bool?
}

struct Status: Decodable {
    let accounts: Accounts?
    let photo: String?
    let alerts: [Alert]?
    let guess: String?
    let checked: Double
    let practice: Bool
    let user: String?
    let today: Int?
    let total: Int?
    let current: Song?
    let problems: [String]
    let recent: [Song]
}

let folder = ProcessInfo.processInfo.environment["SCROBBLER_DATA"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/scrobbler")

func readStatus() -> Status? {
    guard let data = try? Data(contentsOf: folder.appendingPathComponent("status.json")) else { return nil }
    return try? JSONDecoder().decode(Status.self, from: data)
}

func art(_ name: String) -> NSImage? {
    Bundle.main.path(forResource: name, ofType: "svg").flatMap { NSImage(contentsOfFile: $0) }
}

func drawIcon(_ size: CGFloat) {
    let inset = size * 0.1
    let tile = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    NSColor(red: 0x1e / 255, green: 0x1e / 255, blue: 0x1e / 255, alpha: 1).setFill()
    NSBezierPath(roundedRect: tile, xRadius: size * 0.18, yRadius: size * 0.18).fill()
    art("app")?.draw(in: tile)
}

func drawArt(_ name: String, _ size: CGFloat) {
    art(name)?.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
}

func save(_ pixels: Int, _ file: URL, _ draw: (CGFloat) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: file)
}

let verdicts = [
    "sent": ("Sent", "checkmark.circle"),
    "onLastfm": ("Already on Last.fm", "checkmark.circle"),
    "wouldSend": ("Finished, not sent", "circle"),
    "library": ("Finished, sending soon", "clock"),
    "refused": ("Not accepted", "exclamationmark.circle"),
    "skipped": ("Skipped before 40%, not sent", "forward.end"),
    "unsure": ("Not sure if you finished it, not sent", "questionmark.circle"),
]

func songPage(_ name: String, _ artist: String) -> String {
    let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    let part = { (s: String) in s.addingPercentEncoding(withAllowedCharacters: safe) ?? "" }
    return "https://www.last.fm/music/\(part(artist))/_/\(part(name))"
}

final class Covers: ObservableObject {
    static let shared = Covers()
    @Published var images: [String: NSImage] = [:]
    private var asked = Set<String>()

    static func key(_ link: String, _ size: CGFloat) -> String {
        size > 140 ? link : link.replacingOccurrences(of: "600x600", with: "200x200")
    }

    func load(_ source: String?, _ size: CGFloat) {
        guard let source else { return }
        let link = Covers.key(source, size)
        guard asked.insert(link).inserted, let url = URL(string: link), url.scheme == "https" else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let image = data.flatMap(NSImage.init(data:))
            DispatchQueue.main.async {
                if let image { self.images[link] = image } else { self.asked.remove(link) }
            }
        }.resume()
    }
}

struct Cover: View {
    let link: String?
    let size: CGFloat
    var round: CGFloat?
    @ObservedObject var covers = Covers.shared

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let link, let image = covers.images[Covers.key(link, size)] {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.36)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: round ?? (size > 50 ? 8 : 5)))
        .onAppear { covers.load(link, size) }
        .onChange(of: link) { _, next in covers.load(next, size) }
        .accessibilityHidden(true)
    }
}

struct SongRow: View {
    let song: Song
    let time: String
    let open: (String) -> Void
    @State private var over = false

    var body: some View {
        let (word, symbol) = verdicts[song.verdict ?? ""] ?? ("", "music.note")
        let quiet = song.verdict == "skipped" || song.verdict == "unsure"
        Button { open(songPage(song.name, song.artist)) } label: {
            HStack(spacing: 10) {
                Cover(link: song.art, size: 36).opacity(quiet ? 0.5 : 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).lineLimit(1).foregroundStyle(quiet ? .secondary : .primary)
                    Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(time).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(over ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(word)
        .accessibilityLabel("\(song.name) by \(song.artist), \(word), \(time)")
    }
}

struct PopupView: View {
    @ObservedObject var app: App
    let count: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .decimal; return f }()

    func link(_ title: String, _ symbol: String, _ url: String) -> some View {
        Button { app.go(url) } label: { Label(title, systemImage: symbol) }.buttonStyle(.borderless)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let problem = app.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            }
            if let now = app.now {
                HStack(spacing: 8) {
                Button { app.go(songPage(now.name, now.artist)) } label: {
                    HStack(spacing: 12) {
                        Cover(link: app.nowArt, size: 76)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(now.place).font(.caption).foregroundStyle(.secondary)
                            Text(now.name).font(.headline).lineLimit(2)
                            Text(now.artist).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if app.status?.practice == false {
                    Button { app.toggleLove() } label: {
                        Image(systemName: app.loved == true ? "heart.fill" : "heart")
                            .font(.title3)
                            .foregroundStyle(app.loved == true ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(app.loved == nil)
                    .help(app.loved == true ? "Remove from loved tracks" : "Love on Last.fm")
                    .accessibilityLabel(app.loved == true ? "Remove from loved tracks" : "Love on Last.fm")
                }
                }
            } else {
                Text("Nothing playing").foregroundStyle(.secondary)
            }
            if let today = app.status?.today, let total = app.status?.total {
                HStack {
                    Text("\(count.string(from: today as NSNumber) ?? "") today")
                    Spacer()
                    Text("\(count.string(from: total as NSNumber) ?? "") scrobbles").foregroundStyle(.secondary)
                }
                .font(.callout)
                .monospacedDigit()
            }
            Divider()
            VStack(spacing: 0) {
                let recent = Array((app.status?.recent ?? []).prefix(6).enumerated())
                if recent.isEmpty { Text("Nothing yet").foregroundStyle(.secondary).padding(.vertical, 8) }
                ForEach(recent, id: \.offset) { _, song in
                    SongRow(song: song, time: app.time(song), open: app.go)
                }
            }
            .padding(.horizontal, -8)
            Divider()
            HStack(spacing: 14) {
                link("Last.fm", "person.crop.circle", "https://www.last.fm/user/\(app.status?.user ?? "")")
                link("Stats", "chart.bar", "https://www.seena.design/listening/?u=\(app.status?.user ?? "")")
                link("Bleh", "paintbrush", "https://github.com/katelyynn/bleh")
                Spacer()
                Button { app.showWindow() } label: { Image(systemName: "macwindow") }
                    .buttonStyle(.borderless)
                    .help("Open the window")
                    .accessibilityLabel("Open the window")
                Button { app.showSettings() } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Settings")
            }
        }
        .padding(16)
        .focusEffectDisabled(!app.tabbing)
        .frame(width: 330)
        .fixedSize(horizontal: false, vertical: true)
    }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, ObservableObject, UNUserNotificationCenterDelegate {
    var window: NSWindow?
    var appleSignIn: AppleSignIn?
    @Published var settings = false
    @Published var needsKeys = false
    @Published var tabbing = false
    @Published var icon = UserDefaults.standard.string(forKey: "icon") ?? ""
    var shownIcon = -1
    var watching: NSKeyValueObservation?
    @Published var layout = 2
    @Published var lastfmNote = ""
    @Published var appleNote = ""
    @Published var connecting = 0
    var waiting = 0.0
    var historyAsked = Date.distantPast
    @Published var history: [Song] = []
    @Published var look = UserDefaults.standard.string(forKey: "look") ?? "Purple"
    @Published var mode = UserDefaults.standard.string(forKey: "mode") ?? "Match Mac"
    var stale = 0
    var notify: Bool {
        get { UserDefaults.standard.object(forKey: "notify") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "notify") }
    }
    let popover = NSPopover()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    let clock = DateFormatter()
    @Published var status: Status?
    var scrobbler: Process?
    var opened = Date()
    var tried = false
    @Published var loved: Bool?
    var lovedSong = ""
    @Published var plays: PlayCounts?
    var playsSong = ""
    var playsKey = ""
    @Published var macSong: (name: String, artist: String)?
    let styles = ["Icon Only", "Song", "Song and Artist"]
    var style: Int {
        get { min(max(UserDefaults.standard.integer(forKey: "menuBarStyle"), 0), styles.count - 1) }
        set { UserDefaults.standard.set(newValue, forKey: "menuBarStyle") }
    }
    var node: String? {
        [Bundle.main.path(forResource: "node", ofType: nil) ?? "", "/opt/homebrew/bin/node", "/usr/local/bin/node"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    var age: Double { status.map { Date().timeIntervalSince1970 - $0.checked / 1000 } ?? .infinity }

    func applicationDidFinishLaunching(_ note: Notification) {
        clock.dateFormat = "h:mm a"
        let icon = art("menubar")
        icon?.size = NSSize(width: 18, height: 18)
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.imagePosition = .imageLeading
        menu.delegate = self
        menu.autoenablesItems = false
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .transient
        let host = NSHostingController(rootView: PopupView(app: self))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        if !UserDefaults.standard.bool(forKey: "askedLogin") {
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "askedLogin")
        }
        UNUserNotificationCenter.current().delegate = self
        if notify { UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in } }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(musicChanged), name: NSNotification.Name("com.apple.Music.playerInfo"), object: nil)
        Timer.scheduledTimer(timeInterval: 5, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        refresh()
        buildMainMenu()
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            let tab = event.type == .keyDown && event.keyCode == 48
            if tab != self.tabbing, tab || event.type == .leftMouseDown { self.tabbing = tab }
            return event
        }
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin, ProcessInfo.processInfo.systemUptime > 180 {
            showWindow()
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                if let accounts = self.status?.accounts, accounts.lastfm == nil || accounts.apple == "missing" { self.settings = true }
            }
        }
    }

    func applicationWillTerminate(_ note: Notification) { scrobbler?.terminate() }

    @objc func musicChanged(_ note: Notification) {
        let info = note.userInfo ?? [:]
        if info["Player State"] as? String == "Playing", let name = info["Name"] as? String {
            macSong = (name, info["Artist"] as? String ?? "")
        } else {
            macSong = nil
        }
        draw()
    }

    func tell(_ alert: Alert) {
        guard notify else { return }
        var told = UserDefaults.standard.stringArray(forKey: "told") ?? []
        if told.contains(alert.id) { return }
        told.append(alert.id)
        UserDefaults.standard.set(Array(told.suffix(60)), forKey: "told")
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.text
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }

    @objc func toggleNotify() {
        notify.toggle()
        if notify { UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in } }
    }

    @objc func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu(); return }
        if popover.isShown { popover.performClose(nil); return }
        guard let button = item.button else { return }
        status = readStatus() ?? status
        lovedSong = ""
        checkLoved()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    func showMenu() {
        popover.performClose(nil)
        DispatchQueue.main.async {
            self.item.menu = self.menu
            self.item.button?.performClick(nil)
            self.item.menu = nil
        }
    }

    func ask(_ words: [String], input: String? = nil, then: @escaping (String?) -> Void) {
        guard let node, let script = Bundle.main.path(forResource: "scrobble", ofType: "mjs") else { return then(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process(), out = Pipe()
            task.executableURL = URL(fileURLWithPath: node)
            task.arguments = [script] + words
            task.standardOutput = out
            task.standardError = FileHandle.nullDevice
            let typed = Pipe()
            if input == nil { task.standardInput = FileHandle.nullDevice } else { task.standardInput = typed }
            var answer: String?
            if (try? task.run()) != nil {
                if let input {
                    try? typed.fileHandleForWriting.write(contentsOf: Data(input.utf8))
                    try? typed.fileHandleForWriting.close()
                }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                if task.terminationStatus == 0 { answer = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            DispatchQueue.main.async { then(answer) }
        }
    }

    func checkLoved() {
        guard let now else { return }
        let song = now.name + "\n" + now.artist
        if song == lovedSong { return }
        lovedSong = song
        loved = nil
        ask(["loved", now.name, now.artist]) { answer in
            guard self.lovedSong == song else { return }
            if let answer { self.loved = answer == "yes" } else { self.lovedSong = "" }
        }
    }

    func checkPlays() {
        guard let now else { return }
        let song = now.name + "\n" + now.artist
        let key = song + "\n\(status?.total ?? 0)"
        if key == playsKey { return }
        playsKey = key
        if song != playsSong { plays = nil }
        playsSong = song
        ask(["plays", now.name, now.artist]) { answer in
            guard self.playsKey == key else { return }
            if let answer, let counts = try? JSONDecoder().decode(PlayCounts.self, from: Data(answer.utf8)) { self.plays = counts } else { self.playsKey = "" }
        }
    }

    func toggleLove() {
        guard let now, let before = loved else { return }
        let song = lovedSong
        loved = !before
        ask([before ? "unlove" : "love", now.name, now.artist]) { answer in
            if answer != "done", self.lovedSong == song { self.loved = before }
        }
    }

    func go(_ link: String) {
        popover.performClose(nil)
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    func time(_ song: Song) -> String {
        (song.at ?? song.seen).map { clock.string(from: Date(timeIntervalSince1970: $0 / 1000)) } ?? ""
    }

    var nowArt: String? {
        guard let now else { return nil }
        return ([status?.current].compactMap { $0 } + (status?.recent ?? [])).first { $0.name == now.name && $0.artist == now.artist }?.art
    }

    @objc func refresh() {
        status = readStatus() ?? status
        if scrobbler?.isRunning != true, !tried || age > 60 { start() }
        tried = true
        if popover.isShown || window?.isVisible == true { checkLoved() }
        if window?.isVisible == true { checkPlays() }
        if window?.isVisible == true { loadHistory() }
        stale = age > 180 ? stale + 1 : 0
        if stale == 60 { tell(Alert(id: "stopped \(Int(Date().timeIntervalSince1970 / 3600))", title: "The scrobbler has stopped", text: "Quit and reopen Scrobbler to start it again.")) }
        if age < 60 { status?.alerts?.forEach(tell) }
        draw()
    }

    func start() {
        guard let node, let script = Bundle.main.path(forResource: "scrobble", ofType: "mjs") else { return }
        let output = folder.appendingPathComponent("app.log")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let task = Process()
        task.executableURL = URL(fileURLWithPath: node)
        task.arguments = [script]
        task.standardInput = FileHandle.nullDevice
        if let handle = try? FileHandle(forWritingTo: output) {
            task.standardOutput = handle
            task.standardError = handle
        }
        try? task.run()
        scrobbler = task
    }

    var problem: String? {
        if node == nil { return "Node isn't installed" }
        if age > 180, Date().timeIntervalSince(opened) > 60 { return "The scrobbler has stopped checking" }
        if let accounts = status?.accounts, accounts.lastfm == nil { return "Sign in to Last.fm to start" }
        return status?.problems.first
    }

    var now: (name: String, artist: String, place: String)? {
        if let macSong { return (macSong.name, macSong.artist, "Playing on this Mac") }
        guard age < 180, let song = status?.current else { return nil }
        return (song.name, song.artist, "Playing on Apple Music")
    }

    func draw() {
        var text = ""
        if style > 0, let now {
            text = style == 1 ? now.name : "\(now.name) · \(now.artist)"
            if text.count > 38 { text = text.prefix(37).trimmingCharacters(in: .whitespaces) + "…" }
        }
        item.button?.title = text.isEmpty ? "" : " " + text
        item.button?.appearsDisabled = problem != nil
        item.button?.toolTip = problem ?? now.map { "\($0.name) by \($0.artist)" } ?? "Scrobbler"
    }

    func label(_ text: String) {
        let row = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        row.isEnabled = false
        menu.addItem(row)
    }

    func add(_ title: String, _ action: Selector, url: String? = nil, detail: String? = nil, symbol: String? = nil) {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = self
        row.representedObject = url
        if let detail { row.subtitle = detail }
        if let symbol { row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        menu.addItem(row)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        status = readStatus() ?? status
        menu.removeAllItems()
        if let problem {
            label(problem)
            menu.addItem(.separator())
        }
        let user = status?.user ?? ""
        add("Last.fm Profile", #selector(open(_:)), url: "https://www.last.fm/user/\(user)", symbol: "person.crop.circle")
        add("Listening Stats", #selector(open(_:)), url: "https://www.seena.design/listening/?u=\(user)", symbol: "chart.bar")
        add("Bleh", #selector(open(_:)), url: "https://github.com/katelyynn/bleh", symbol: "paintbrush")
        menu.addItem(.separator())
        if status?.practice == true { label("Practice mode, nothing is sent to Last.fm") }
        add("Open Window", #selector(showWindow), symbol: "macwindow")
        add("Settings…", #selector(showSettings), symbol: "gearshape")
        menu.addItem(sizeMenu())
        menu.addItem(colorMenu())
        menu.addItem(.separator())
        let choices = NSMenu()
        for (index, title) in styles.enumerated() {
            let row = NSMenuItem(title: title, action: #selector(pickStyle(_:)), keyEquivalent: "")
            row.target = self
            row.tag = index
            row.state = index == style ? .on : .off
            choices.addItem(row)
        }
        let parent = NSMenuItem(title: "Menu Bar Shows", action: nil, keyEquivalent: "")
        parent.submenu = choices
        menu.addItem(parent)
        if let guess = status?.guess { label("Offline guessing: \(guess)") }
        add("Notifications", #selector(toggleNotify))
        menu.items.last?.state = notify ? .on : .off
        add("Open at Login", #selector(toggleLogin))
        menu.items.last?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        add("Quit and Stop Scrobbling", #selector(quit))
    }

    @objc func open(_ sender: NSMenuItem) {
        if let link = sender.representedObject as? String { go(link) }
    }

    @objc func pickStyle(_ sender: NSMenuItem) {
        style = sender.tag
        draw()
    }

    @objc func toggleLogin() {
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() } else { try? SMAppService.mainApp.register() }
    }

    @objc func quit() { NSApp.terminate(nil) }
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--icons" {
    let out = URL(fileURLWithPath: CommandLine.arguments[2])
    for size in [16, 32, 128, 256, 512] {
        save(size, out.appendingPathComponent("icon_\(size)x\(size).png"), drawIcon)
        save(size * 2, out.appendingPathComponent("icon_\(size)x\(size)@2x.png"), drawIcon)
    }
    exit(0)
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--tray" {
    let out = URL(fileURLWithPath: CommandLine.arguments[2])
    for size in [16, 20, 24, 32, 48] {
        save(size, out.appendingPathComponent("dark-\(size).png")) { drawArt("menubar-white", $0) }
        save(size, out.appendingPathComponent("light-\(size).png")) { drawArt("menubar", $0) }
    }
    exit(0)
}

if CommandLine.arguments.contains("--check") {
    if let status = readStatus() { print("ok, \(status.recent.count) recent, playing: \(status.current?.name ?? "nothing"), user: \(status.user ?? "none")") } else { print("no status") }
    exit(0)
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--badge" {
    MainActor.assumeIsolated { drawBadge(CommandLine.arguments[2]) }
    exit(0)
}

if CommandLine.arguments.count == 6, CommandLine.arguments[1] == "--window" {
    drawWindow(CommandLine.arguments[2], CommandLine.arguments[3], CommandLine.arguments[4], CommandLine.arguments[5])
    exit(0)
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--popup" {
    let shared = NSApplication.shared
    shared.setActivationPolicy(.prohibited)
    let sample = App()
    sample.clock.dateFormat = "h:mm a"
    sample.status = readStatus()
    sample.checkLoved()
    let view = NSHostingView(rootView: PopupView(app: sample).background(Color(nsColor: .windowBackgroundColor)))
    let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: view.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
    exit(0)
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
