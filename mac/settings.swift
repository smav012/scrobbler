import AppKit
import ServiceManagement
import SwiftUI
import WebKit

struct Shine<S: InsettableShape>: View {
    let shape: S
    let color: Color

    var body: some View {
        shape.fill(color)
            .overlay(shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.42), location: 0), .init(color: .white.opacity(0.1), location: 0.46), .init(color: .clear, location: 0.54), .init(color: .black.opacity(0.12), location: 1)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct Switcher: View {
    let options: [String]
    let picked: Int
    let look: Look
    let pick: (Int) -> Void
    @State private var over = -1
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let track = RoundedRectangle(cornerRadius: 18.5, style: .circular)
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, name in
                Button { pick(index) } label: {
                    Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(picked == index ? look.ink : over == index ? look.text : look.soft)
                        .frame(maxWidth: .infinity)
                        .frame(height: 29)
                        .background(Capsule().fill(look.text.opacity(over == index && picked != index ? 0.1 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(Press())
                .onHover { over = $0 ? index : over == index ? -1 : over }
                .accessibilityAddTraits(picked == index ? .isSelected : [])
            }
        }
        .background(alignment: .leading) {
            GeometryReader { box in
                let width = (box.size.width - 4 * CGFloat(options.count - 1)) / CGFloat(options.count)
                if picked >= 0 {
                    Shine(shape: RoundedRectangle(cornerRadius: 14.5, style: .circular), color: look.button)
                        .frame(width: width)
                        .offset(x: CGFloat(picked) * (width + 4))
                }
            }
        }
        .animation(still ? nil : .spring(response: 0.36, dampingFraction: 0.68), value: picked)
        .padding(4)
        .background {
            track.fill(look.card)
                .overlay(track.fill(LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .top, endPoint: .center)))
                .overlay(track.strokeBorder(look.edge))
        }
    }
}

func about(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }

struct SettingsPage: View {
    @ObservedObject var app: App
    let look: Look
    let top: CGFloat
    @State private var key = ""
    @State private var secret = ""

    func pill(_ title: String, strong: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(strong ? look.ink : look.text).fixedSize()
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background {
                    if strong { Shine(shape: Capsule(), color: look.button) } else { RoundedRectangle(cornerRadius: 14, style: .circular).strokeBorder(look.soft.opacity(0.6)) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(Press())
    }

    func line<Side: View>(_ title: String, _ note: String, @ViewBuilder side: () -> Side) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(look.text)
                if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(look.soft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            side()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
    }

    var rule: some View { Rectangle().fill(look.edge).frame(height: 1).padding(.leading, 14) }

    func group<Inside: View>(_ title: String, @ViewBuilder inside: () -> Inside) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(look.soft).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: inside)
                .background(RoundedRectangle(cornerRadius: 14).fill(look.card))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(look.edge))
        }
    }

    func choice(_ title: String, _ options: [String], _ picked: Int, _ pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(look.text)
            Switcher(options: options, picked: picked, look: look, pick: pick)
        }
        .padding(14)
    }

    func radio(_ name: String, _ on: Bool, _ pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack(spacing: 7) {
                ZStack {
                    if on {
                        Shine(shape: Circle(), color: look.button)
                        Circle().fill(look.ink).frame(width: 6, height: 6)
                    } else {
                        Circle().strokeBorder(look.soft.opacity(0.8), lineWidth: 1.5)
                    }
                }
                .frame(width: 16, height: 16)
                Text(name).font(.system(size: 13)).foregroundStyle(on ? look.text : look.soft).fixedSize()
            }
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    func radios(_ title: String, _ options: [String], _ picked: Int, _ pick: @escaping (Int) -> Void) -> some View {
        let buttons = ForEach(Array(options.enumerated()), id: \.offset) { index, name in radio(name, picked == index) { pick(index) } }
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(look.text)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { buttons }
                VStack(alignment: .leading, spacing: 2) { buttons }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    func toggle(_ title: String, _ note: String, _ on: Bool, _ flip: @escaping () -> Void) -> some View {
        line(title, note) {
            Toggle(title, isOn: Binding(get: { on }, set: { _ in flip(); app.objectWillChange.send() })).labelsHidden().toggleStyle(.switch).tint(look.button)
        }
    }

    func field<Box: View>(_ box: Box) -> some View {
        box.textFieldStyle(.plain).font(.system(size: 13)).foregroundStyle(look.text).tint(look.mark)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).fill(look.card))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(look.soft.opacity(0.5)))
    }

    var keys: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last.fm needs a free API key. Create one, give it any name, then paste both codes here.").font(.system(size: 12)).foregroundStyle(look.soft).fixedSize(horizontal: false, vertical: true)
            field(TextField("API key", text: $key, prompt: Text("API key").foregroundStyle(look.soft)))
            field(SecureField("Shared secret", text: $secret, prompt: Text("Shared secret").foregroundStyle(look.soft)))
            HStack(spacing: 8) {
                pill("Create a Key") { app.go("https://www.last.fm/api/account/create") }
                Spacer(minLength: 0)
                pill("Save", strong: true) { app.saveKeys(key, secret); secret = "" }
            }
        }
        .padding(14)
    }

    var appleText: String {
        if !app.appleNote.isEmpty { return app.appleNote }
        guard let accounts = app.status?.accounts else { return "Checking" }
        switch accounts.apple {
        case "missing": return "Not signed in. Needed for songs from your phone"
        case "expired": return "Sign-in has run out"
        case "trouble": return "Can't reach Apple Music right now"
        default: return accounts.ownApple ? "Signed in" : "Using the aScrobble sign-in"
        }
    }

    var body: some View {
        let accounts = app.status?.accounts
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.system(size: 20, weight: .semibold)).foregroundStyle(look.text).accessibilityAddTraits(.isHeader)
                Spacer()
                pill("Done", strong: true) { app.settings = false }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, top)
            .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    group("Accounts") {
                        line("Last.fm", !app.lastfmNote.isEmpty ? app.lastfmNote : accounts?.lastfm.map { "Signed in as \($0)" } ?? (accounts == nil ? "Checking" : "Not signed in, so nothing is sent")) {
                            if app.connecting > 0 { pill("Cancel") { app.cancelLastfm() } }
                            else if accounts?.lastfm != nil { pill("Sign Out") { app.signOutLastfm() } }
                            else if accounts != nil { pill("Sign In", strong: true) { app.signInLastfm() } }
                        }
                        if app.needsKeys { rule; keys }
                        rule
                        line("Apple Music", appleText) {
                            if accounts?.apple == "ok", accounts?.ownApple == true { pill("Sign Out") { app.signOutApple() } }
                            else if accounts != nil { pill("Sign In", strong: accounts?.apple != "ok") { app.signInApple() } }
                        }
                        if let helper = accounts?.helper {
                            rule
                            line("Backup computer", helper ? "Ready to take over when this Mac is off" : "Not answering") {
                                Image(systemName: helper ? "checkmark.circle" : "exclamationmark.circle").font(.system(size: 16)).foregroundStyle(look.mark)
                            }
                        } else if accounts != nil {
                            rule
                            line("Backup computer", "Takes over when this Mac is off") {
                                pill("Add") {}.disabled(true)
                            }
                            .opacity(0.45)
                            .contentShape(Rectangle())
                            .help("Coming soon")
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Backup computer, coming soon")
                        }
                    }
                    group("Window") {
                        choice("Color", ["Purple", "Grey"], app.look == "Grey" ? 1 : 0) { app.setLook(["Purple", "Grey"][$0]) }
                        rule
                        radios("Appearance", ["Match Mac", "Dark", "Light"], ["Match Mac", "Dark", "Light"].firstIndex(of: app.mode) ?? 0) { app.setMode(["Match Mac", "Dark", "Light"][$0]) }
                        rule
                        radios("Size", sizes.map(\.name), app.layout) { app.setSize($0) }
                    }
                    group("App icon") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                            ForEach(icons.indices, id: \.self) { index in
                                let on = app.icon == icons[index].name
                                Button { app.setIcon(icons[index].name) } label: {
                                    if let picture = iconPictures[index] {
                                        Image(nsImage: picture).resizable().frame(width: 52, height: 52).padding(-4)
                                            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? look.button : .clear, lineWidth: 2.5))
                                    }
                                }
                                .buttonStyle(Press())
                                .help(icons[index].name)
                                .accessibilityLabel(icons[index].name)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(12)
                        rule
                        toggle("Match the window", "Changes with the color and dark or light", app.icon.isEmpty) { app.setIcon(app.icon.isEmpty ? icons[max(app.shownIcon, 0)].name : "") }
                    }
                    group("Mac") {
                        radios("Menu bar shows", ["Icon", "Song", "Both"], app.style) { app.style = $0; app.draw(); app.objectWillChange.send() }
                        rule
                        toggle("Notifications", "When something needs your attention", app.notify) { app.toggleNotify() }
                        rule
                        toggle("Open at login", "", SMAppService.mainApp.status == .enabled) { app.toggleLogin() }
                    }
                    if let guess = app.status?.guess { Text("Offline guessing test: \(guess)").font(.system(size: 12)).foregroundStyle(look.soft) }
                    pill("Quit and Stop Scrobbling") { app.quit() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Version \(about("CFBundleShortVersionString")) · \(about("BuildDate"))")
                        Button { app.go("https://www.seena.design") } label: { Text("Made by Seena").foregroundStyle(look.text).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .help("seena.design")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(look.soft)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
    }
}

let findLogin = """
(() => {
  const kit = window.MusicKit && window.MusicKit.getInstance && window.MusicKit.getInstance();
  return kit ? JSON.stringify({ developer_token: kit.developerToken || '', music_user_token: (kit.isAuthorized && kit.musicUserToken) || '' }) : '';
})()
"""

final class AppleSignIn: NSObject, WKUIDelegate, NSWindowDelegate {
    let window: NSWindow
    let web: WKWebView
    var extra: [NSWindow] = []
    var timer: Timer?
    var found: ((String) -> Void)?
    var closed: (() -> Void)?

    override init() {
        let setup = WKWebViewConfiguration()
        setup.applicationNameForUserAgent = "Version/18.5 Safari/605.1.15"
        setup.preferences.javaScriptCanOpenWindowsAutomatically = true
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 980, height: 720), configuration: setup)
        window = NSWindow(contentRect: web.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        web.uiDelegate = self
        window.title = "music.apple.com"
        window.subtitle = "Click Sign In. This closes by itself when it's done."
        window.contentView = web
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        web.load(URLRequest(url: URL(string: "https://music.apple.com/")!))
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.look() }
    }

    func look() {
        guard web.url?.host == "music.apple.com", web.url?.scheme == "https" else { return }
        web.evaluateJavaScript(findLogin) { answer, _ in
            guard let text = answer as? String, let parts = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return }
            guard parts["developer_token"]?.isEmpty == false, parts["music_user_token"]?.isEmpty == false else { return }
            self.found?(text)
            self.found = nil
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let child = WKWebView(frame: NSRect(x: 0, y: 0, width: 560, height: 680), configuration: configuration)
        child.uiDelegate = self
        let box = NSWindow(contentRect: child.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        box.title = action.request.url?.host ?? "Apple"
        box.contentView = child
        box.isReleasedWhenClosed = false
        box.center()
        box.makeKeyAndOrderFront(nil)
        extra.append(box)
        return child
    }

    func webViewDidClose(_ webView: WKWebView) { webView.window?.close() }

    func windowWillClose(_ note: Notification) {
        timer?.invalidate()
        extra.forEach { $0.close() }
        closed?()
    }
}

extension App {
    @objc func showSettings() {
        settings = !(settings && window?.isVisible == true)
        showWindow()
    }

    func restart() {
        scrobbler?.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if self.scrobbler?.isRunning != true { self.start() }
        }
    }

    func signInLastfm() {
        lastfmNote = "Opening Last.fm"
        connecting += 1
        let turn = Date().timeIntervalSince1970
        waiting = turn
        ask(["connect"]) { answer in
            guard self.waiting == turn else { return }
            guard let answer, let parts = try? JSONDecoder().decode([String: String].self, from: Data(answer.utf8)) else { return self.stopLastfm("Last.fm didn't answer. Try again.") }
            guard let page = parts["page"], let token = parts["token"], let url = URL(string: page) else { self.needsKeys = true; return self.stopLastfm("Needs an API key first") }
            NSWorkspace.shared.open(url)
            self.lastfmNote = "Click Yes, allow access in your browser"
            self.waitLastfm(token, turn, 60)
        }
    }

    func saveKeys(_ key: String, _ secret: String) {
        let both = ["key": key, "secret": secret].mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let data = try? JSONEncoder().encode(both) else { return }
        ask(["save-keys"], input: String(decoding: data, as: UTF8.self)) { answer in
            guard answer == "done" else { return self.stopLastfm("Those don't look right. Each code is 32 letters and numbers.") }
            self.needsKeys = false
            self.signInLastfm()
        }
    }

    func waitLastfm(_ token: String, _ turn: Double, _ left: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard self.waiting == turn else { return }
            if left == 0 { return self.stopLastfm("That took too long. Try again.") }
            self.ask(["connected", token]) { answer in
                guard self.waiting == turn else { return }
                if answer == "done" {
                    self.stopLastfm("Signed in")
                    self.restart()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.lastfmNote = "" }
                } else if answer == "waiting" { self.waitLastfm(token, turn, left - 1) } else { self.stopLastfm("Last.fm didn't accept that. Try again.") }
            }
        }
    }

    func stopLastfm(_ note: String) {
        waiting = 0
        connecting = 0
        lastfmNote = note
    }

    func cancelLastfm() { stopLastfm("") }

    func confirm(_ title: String, _ text: String, _ yes: String) -> Bool {
        let box = NSAlert()
        box.messageText = title
        box.informativeText = text
        box.addButton(withTitle: yes)
        box.addButton(withTitle: "Cancel")
        return box.runModal() == .alertFirstButtonReturn
    }

    func signOutLastfm() {
        guard confirm("Sign out of Last.fm?", "This Mac stops sending songs until you sign in again.", "Sign Out") else { return }
        ask(["disconnect"]) { answer in
            self.lastfmNote = answer == "done" ? "Signed out" : "That didn't work. Try again."
            self.restart()
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.lastfmNote = "" }
        }
    }

    func signInApple() {
        guard confirm("Sign in to Apple Music", "This opens Apple's own website. Your password goes only to Apple, and the sign-in stays on this Mac. Reading your recently played songs this way isn't officially supported, so Apple could stop it from working.", "Continue") else { return }
        appleSignIn?.window.close()
        let page = AppleSignIn()
        appleSignIn = page
        appleNote = "Waiting for you to sign in"
        page.closed = { [weak page] in
            guard page?.found != nil else { return }
            self.appleNote = ""
        }
        page.found = { login in
            self.appleNote = "Checking"
            self.ask(["save-apple"], input: login) { answer in
                self.appleNote = answer == "done" ? "Signed in" : "Apple didn't accept that. Try again."
                page.window.close()
                DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.appleNote = "" }
            }
        }
        page.window.makeKeyAndOrderFront(nil)
    }

    func signOutApple() {
        guard confirm("Sign out of Apple Music?", "Songs from your phone won't be picked up by this Mac until you sign in again.", "Sign Out") else { return }
        ask(["forget-apple"]) { _ in
            WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
            self.appleNote = "Signed out"
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.appleNote = "" }
        }
    }
}
