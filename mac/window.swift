import AppKit
import SwiftUI

extension Color {
    init(_ hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

struct Look {
    let back, card, text, soft, mark, button, ink, edge: Color
    let glow: [Color]

    static func named(_ name: String, dark: Bool) -> Look {
        switch (name, dark) {
        case ("Grey", true):
            Look(back: Color(0x1e1e1e), card: .white.opacity(0.06), text: Color(0xf4f2dc), soft: Color(0xa5a49b), mark: Color(0x7aa8ff), button: Color(0x7aa8ff), ink: Color(0x1e1e1e), edge: .white.opacity(0.12), glow: [])
        case ("Grey", false):
            Look(back: Color(0xf1f1ee), card: .white, text: Color(0x1e1e1e), soft: Color(0x66665f), mark: Color(0x1f5fdc), button: Color(0x1f5fdc), ink: .white, edge: .black.opacity(0.1), glow: [])
        case (_, true):
            Look(back: Color(0x1d1a4a), card: Color(0xf0ece0, 0.09), text: Color(0xf0ece0), soft: Color(0xacadd3), mark: Color(0xf3d465), button: Color(0xc9a4f3), ink: Color(0x1d1a4a), edge: Color(0xf0ece0, 0.16), glow: [Color(0x3385ea, 0.46), Color(0xb57bee, 0.38), Color(0x3f3f9b, 0.9)])
        default:
            Look(back: Color(0xdedef0), card: .white.opacity(0.55), text: Color(0x1d1a4a), soft: Color(0x565292), mark: Color(0x3f3f9b), button: Color(0x3f3f9b), ink: .white, edge: Color(0x1d1a4a, 0.14), glow: [Color(0x7ab0f5, 0.55), Color(0xc9a4f3, 0.55), Color(0xf3d465, 0.4)])
        }
    }
}

let sizes: [(name: String, size: NSSize)] = [("Mini", NSSize(width: 300, height: 460)), ("Tall", NSSize(width: 380, height: 700)), ("Wide", NSSize(width: 840, height: 552))]

func picture(_ name: String, _ type: String) -> NSImage? {
    Bundle.main.path(forResource: name, ofType: type).flatMap { NSImage(contentsOfFile: $0) }
}

let photo = picture("seena-photo", "webp")

struct Glow: View {
    let look: Look

    func spot(_ color: Color, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0.5), color.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .position(x: x, y: y)
    }

    var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height, big = max(w, h)
            ZStack {
                look.back
                if look.glow.count == 3 {
                    spot(look.glow[2], big * 1.2, w * 0.36, h * 1.02)
                    spot(look.glow[0], big * 1.1, w * 0.04, h * 0.1)
                    spot(look.glow[1], big * 1.0, w * 0.98, h * 0.6)
                }
            }
        }
        .clipped()
    }
}

struct Jewel: View {
    let link: String?
    let size: CGFloat
    var flat = false
    @State var spot: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let over = spot != nil && !still
        let x = over ? min(max(spot!.x / size * 2 - 1, -1), 1) : 0
        let y = over ? min(max(spot!.y / size * 2 - 1, -1), 1) : 0
        let round = flat ? 0 : max(4, size * 0.026)
        let edge = RoundedRectangle(cornerRadius: round)
        let tilt = flat ? 0.0 : 11
        Cover(link: link, size: size, round: round)
            .overlay {
                ZStack {
                    if !flat {
                        HStack(spacing: 0) {
                            LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .white.opacity(0.28), location: 0.3), .init(color: .black.opacity(0.22), location: 0.62), .init(color: .black.opacity(0.42), location: 0.94), .init(color: .white.opacity(0.4), location: 1)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: size * 0.055)
                            Spacer(minLength: 0)
                        }
                    }
                    LinearGradient(colors: [Color(0xff5fa2), Color(0xffd45f), Color(0x6fffc0), Color(0x5fb4ff), Color(0xb57bee), Color(0xff5fa2)], startPoint: UnitPoint(x: -0.5 + x * 0.6, y: y * 0.4), endPoint: UnitPoint(x: 1.5 + x * 0.6, y: 1 + y * 0.4))
                        .opacity(over ? 0.09 : 0.03)
                        .blendMode(.screen)
                    LinearGradient(stops: [.init(color: .white.opacity(0.2), location: 0), .init(color: .white.opacity(0.04), location: 0.37), .init(color: .white.opacity(0.08), location: 0.395), .init(color: .clear, location: 0.4)], startPoint: UnitPoint(x: x * 0.35, y: y * 0.2), endPoint: UnitPoint(x: 1 + x * 0.35, y: 1.15 + y * 0.2))
                }
                .clipShape(edge)
                .allowsHitTesting(false)
            }
            .overlay { if !flat { edge.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.2), .white.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2) } }
            .shadow(color: Color(0x0a081e, flat ? 0 : 0.5), radius: over ? 16 : 9, x: -x * 6, y: over ? 10 : 5)
            .rotation3DEffect(.degrees(-y * tilt), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(x * tilt), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(over && !flat ? 1.025 : 1)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.42, dampingFraction: 0.68), value: spot)
            .onContinuousHover { phase in
                if case .active(let at) = phase { spot = at } else { spot = nil }
            }
    }
}

struct Badge: View {
    let size: CGFloat
    var ring = false
    var link: String?
    var look = Look.named("Purple", dark: true)
    @ObservedObject var covers = Covers.shared
    @State var spot: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let over = spot != nil && !still
        let x = over ? min(max(spot!.x / size * 2 - 1, -1), 1) : 0
        let y = over ? min(max(spot!.y / size * 2 - 1, -1), 1) : 0
        let picture = photo ?? link.flatMap { covers.images[Covers.key($0, size)] }
        Group {
            if let picture { Image(nsImage: picture).resizable().scaledToFill() } else {
                Image(systemName: "person.fill").font(.system(size: size * 0.46)).foregroundStyle(look.ink)
                    .frame(width: size, height: size).background(look.button)
            }
        }
                .frame(width: size, height: size)
                .overlay(LinearGradient(stops: [.init(color: .white.opacity(over ? 0.26 : 0.16), location: 0), .init(color: .white.opacity(0.03), location: 0.42), .init(color: .clear, location: 0.5)], startPoint: UnitPoint(x: 0.2 + x * 0.3, y: y * 0.2), endPoint: UnitPoint(x: 0.8 + x * 0.3, y: 1 + y * 0.2)))
                .clipShape(Circle())
                .overlay { if !ring { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 1) } }
                .padding(ring ? 3 : 0)
                .background { if ring { Circle().fill(Color(0xf9d150)) } }
                .shadow(color: Color(0x14103a, 0.4), radius: over ? 8 : 4, x: -x * 3, y: over ? 5 : 2)
                .rotation3DEffect(.degrees(-y * 14), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                .rotation3DEffect(.degrees(x * 14), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .scaleEffect(over ? 1.06 : 1)
                .contentShape(Circle())
                .animation(.spring(response: 0.42, dampingFraction: 0.62), value: spot)
                .onAppear { if photo == nil { covers.load(link, size) } }
                .onChange(of: link) { _, next in if photo == nil { covers.load(next, size) } }
                .onContinuousHover { phase in
                    if case .active(let at) = phase { spot = at } else { spot = nil }
                }
    }
}

struct Heart: View {
    @ObservedObject var app: App
    let look: Look

    var body: some View {
        let on = app.loved == true
        Button { app.toggleLove() } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(on ? look.ink : look.text)
                .frame(width: 38, height: 38)
                .background { if on { Shine(shape: Circle(), color: look.button) } }
                .overlay(Circle().strokeBorder(on ? .clear : look.soft.opacity(0.7), lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(app.loved == nil)
        .help(on ? "Remove from loved tracks" : "Love on Last.fm")
        .accessibilityLabel(on ? "Remove from loved tracks" : "Love on Last.fm")
    }
}

struct HistoryRow: View {
    let song: Song
    let time: String
    let look: Look
    let open: (String) -> Void
    @State private var over = false

    var body: some View {
        let (word, symbol) = verdicts[song.verdict ?? ""] ?? ("", "music.note")
        let quiet = song.verdict == "skipped" || song.verdict == "unsure"
        Button { open(songPage(song.name, song.artist)) } label: {
            HStack(spacing: 12) {
                Cover(link: song.art, size: 40, round: 8).opacity(quiet ? 0.5 : 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).font(.system(size: 14, weight: .medium)).foregroundStyle(quiet ? look.soft : look.text).lineLimit(1)
                    Text(song.artist).font(.system(size: 12)).foregroundStyle(look.soft).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(time).font(.system(size: 12)).monospacedDigit().foregroundStyle(look.soft).fixedSize()
                Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(quiet ? look.soft : look.mark).frame(width: 20)
            }
            .padding(.horizontal, 8)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 10).fill(look.text.opacity(over ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(word)
        .accessibilityLabel("\(song.name) by \(song.artist), \(word), \(time)")
    }
}

struct WindowView: View {
    @ObservedObject var app: App
    @Environment(\.colorScheme) private var scheme
    @State private var filter = ProcessInfo.processInfo.environment["FILTER"] ?? "All"
    let filters = ["All", "Sent", "Skipped", "Not sure"]
    let meanings = [
        "Sent": "On Last.fm. A song counts after you've heard 40% of it, or 4 minutes.",
        "Skipped": "You moved on before 40%, so these weren't sent.",
        "Not sure": "Apple listed these, but not whether you finished them. That's usually because this Mac was off or asleep. They weren't sent.",
    ]
    let count: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .decimal; return f }()
    var look: Look { Look.named(app.look, dark: scheme == .dark) }

    var days: [(title: String, songs: [Song])] {
        let shown = app.songs.filter { song in
            switch filter {
            case "Sent": song.verdict == "sent" || song.verdict == "onLastfm"
            case "Skipped": song.verdict == "skipped"
            case "Not sure": song.verdict == "unsure"
            default: true
            }
        }
        var out: [(title: String, songs: [Song])] = []
        for song in shown {
            let title = app.day(song)
            if out.last?.title == title { out[out.count - 1].songs.append(song) } else { out.append((title, [song])) }
        }
        return out
    }

    func number(_ value: Int?) -> String { value.flatMap { count.string(from: $0 as NSNumber) } ?? "0" }

    func total(_ value: Int?, _ word: String) -> some View {
        HStack(spacing: 4) {
            Text(number(value)).foregroundStyle(look.text)
            Text(word).foregroundStyle(look.soft)
        }
        .font(.system(size: 13, weight: .medium)).monospacedDigit()
    }

    func played(_ value: Int, _ word: String) -> some View {
        HStack(spacing: 4) {
            if value == 0 { Text("First \(word) play").foregroundStyle(look.soft) } else {
                Text(number(value)).foregroundStyle(look.text)
                Text(value == 1 ? "\(word) play" : "\(word) plays").foregroundStyle(look.soft)
            }
        }
        .font(.system(size: 12, weight: .medium)).monospacedDigit().lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var counts: some View {
        if app.now != nil, let plays = app.plays {
            if let song = plays.song { played(song, "song") }
            if let artist = plays.artist { played(artist, "artist") }
        }
    }

    func thick(_ words: String, _ lines: Int) -> some View {
        Text(words).font(.system(size: 21, weight: .heavy)).foregroundStyle(look.text).lineLimit(lines).multilineTextAlignment(.leading)
    }

    func title(_ lines: Int = 2) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let now = app.now {
                Button { app.go(songPage(now.name, now.artist)) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Now playing").font(.system(size: 12, weight: .semibold)).foregroundStyle(look.soft)
                        thick(now.name, lines)
                        Text(now.artist).font(.system(size: 14)).foregroundStyle(look.soft).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                thick("Nothing playing", 1)
                Text(app.problem ?? "Play something on Apple Music").font(.system(size: 13)).foregroundStyle(look.soft).lineLimit(2)
            }
        }
    }

    @ViewBuilder var heart: some View {
        if app.now != nil, app.status?.practice == false { Heart(app: app, look: look) }
    }

    var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(days, id: \.title) { day in
                    Text(day.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(look.soft).padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 4)
                    ForEach(Array(day.songs.enumerated()), id: \.offset) { _, song in
                        HistoryRow(song: song, time: app.time(song), look: look, open: app.go)
                    }
                }
                if days.isEmpty { Text(filter == "All" ? "Nothing yet" : "None here").font(.system(size: 13)).foregroundStyle(look.soft).padding(8).padding(.top, 8) }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    func link(_ title: String, _ url: String) -> some View {
        Button { app.go(url) } label: { Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(look.text).contentShape(Rectangle()) }.buttonStyle(.plain)
    }

    var gear: some View {
        Button { app.showSettings() } label: {
            Image(systemName: "gearshape").font(.system(size: 14)).foregroundStyle(look.soft).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }

    var links: some View {
        VStack(spacing: 0) {
            Rectangle().fill(look.edge).frame(height: 1)
            HStack(spacing: 18) {
                if let user = app.status?.user, !user.isEmpty {
                    link("Last.fm", "https://www.last.fm/user/\(user)")
                    link("Stats", "https://www.seena.design/listening/?u=\(user)")
                }
                link("Bleh", "https://github.com/katelyynn/bleh")
                Spacer()
                gear
            }
            .padding(.horizontal, 20)
            .frame(height: 48)
        }
    }

    var wide: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Jewel(link: app.nowArt, size: 260)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 12) { title(); Spacer(minLength: 0); heart }
                    HStack(spacing: 14) { counts }.frame(height: 16)
                }
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    Badge(size: look.glow.isEmpty ? 60 : 56, ring: !look.glow.isEmpty, link: app.status?.photo, look: look)
                        .accessibilityHidden(true)
                    if let accounts = app.status?.accounts, accounts.lastfm == nil {
                        Text("Not signed in").font(.system(size: 13, weight: .medium)).foregroundStyle(look.soft)
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            total(app.status?.today, "today")
                            total(app.status?.total, "total")
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 48)
            .padding(.bottom, 20)
            .frame(width: 300)
            Rectangle().fill(look.edge).frame(width: 1)
            if app.settings { SettingsPage(app: app, look: look, top: 14) } else { VStack(spacing: 0) {
                Switcher(options: filters, picked: filters.firstIndex(of: filter) ?? 0, look: look) { filter = filters[$0] }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
                if let meaning = meanings[filter] {
                    Text(meaning).font(.system(size: 12)).foregroundStyle(look.soft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 6)
                }
                list
                links
            } }
        }
    }

    var tall: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                Jewel(link: app.nowArt, size: 132)
                VStack(alignment: .leading, spacing: 0) { title(); Spacer(minLength: 6); HStack(spacing: 10) { heart; VStack(alignment: .leading, spacing: 3) { counts } } }.frame(height: 132)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 44)
            .padding(.bottom, 16)
            HStack { total(app.status?.today, "today"); Spacer(); total(app.status?.total, "total") }
                .padding(.horizontal, 16)
                .frame(height: 37)
                .background(RoundedRectangle(cornerRadius: 18.5, style: .circular).fill(look.card))
                .overlay(RoundedRectangle(cornerRadius: 18.5, style: .circular).strokeBorder(look.edge))
                .padding(.horizontal, 20)
                .padding(.bottom, 4)
            list
            links
        }
    }

    func mini(_ box: CGSize) -> some View {
        VStack(spacing: 0) {
            Jewel(link: app.nowArt, size: box.width, flat: true).frame(height: max(0, min(box.width, box.height - 160))).clipped()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) { title(1); Spacer(minLength: 0); heart }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    ForEach(Array(app.songs.filter { $0.verdict != "skipped" && $0.verdict != "unsure" }.prefix(5).enumerated()), id: \.offset) { _, song in
                        Button { app.go(songPage(song.name, song.artist)) } label: { Cover(link: song.art, size: 40, round: 8) }
                            .buttonStyle(.plain)
                            .help("\(song.name) by \(song.artist)")
                            .accessibilityLabel("\(song.name) by \(song.artist)")
                    }
                    Spacer(minLength: 0)
                    gear
                }
            }
            .padding(16)
        }
    }

    var body: some View {
        GeometryReader { box in
            Group {
                if box.size.width >= 660 { wide } else if app.settings { SettingsPage(app: app, look: look, top: 44) } else if box.size.height >= 540 { tall } else { mini(box.size) }
            }
            .frame(width: box.size.width, height: box.size.height, alignment: .top)
        }
        .background(Glow(look: look))
        .focusEffectDisabled(!app.tabbing)
        .ignoresSafeArea()
    }
}

let icons: [(name: String, back: String, ring: String, note: String, soft: Bool)] = [
    ("Purple dark", "#1d1a4a", "#acadd3", "#f3d465", false),
    ("Purple light", "#cfd0ea", "#1d1a4a", "#3f3f9b", false),
    ("Yellow", "#f3d465", "#1d1a4a", "#3f3f9b", false),
    ("Grey dark", "#1e1e1e", "#3478f6", "#f4f2dc", true),
    ("Grey light", "#f1f1ee", "#3478f6", "#1e1e1e", true),
    ("Navy and yellow", "#111635", "#f3d465", "#f3d465", true),
]

func appIcon(_ index: Int) -> NSImage? {
    guard icons.indices.contains(index), let path = Bundle.main.path(forResource: "app", ofType: "svg"), var text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
    let pick = icons[index]
    text = text.replacingOccurrences(of: "#3478f6", with: "RING").replacingOccurrences(of: "#f4f2dc", with: pick.note).replacingOccurrences(of: "RING", with: pick.ring)
    if !pick.soft { text = text.replacingOccurrences(of: "fill-opacity=\".85\"", with: "") }
    guard let art = NSImage(data: Data(text.utf8)), let back = UInt32(pick.back.dropFirst(), radix: 16) else { return nil }
    return NSImage(size: NSSize(width: 512, height: 512), flipped: false) { _ in
        let tile = NSRect(x: 51, y: 51, width: 410, height: 410)
        NSColor(Color(back)).setFill()
        NSBezierPath(roundedRect: tile, xRadius: 92, yRadius: 92).fill()
        art.draw(in: tile)
        return true
    }
}

let iconPictures = icons.indices.map(appIcon)

extension App {
    var songs: [Song] {
        let local = (status?.recent ?? []).filter { $0.verdict == "library" || $0.verdict == "refused" || $0.verdict == "wouldSend" }
        if history.isEmpty { return status?.recent ?? [] }
        let extra = local.filter { mine in !history.contains { $0.name == mine.name && $0.artist == mine.artist && abs(($0.at ?? 0) - (mine.at ?? mine.seen ?? 0)) < 600_000 } }
        return extra + history
    }

    func day(_ song: Song) -> String {
        guard let at = song.at ?? song.seen else { return "Today" }
        let date = Date(timeIntervalSince1970: at / 1000)
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    func loadHistory(force: Bool = false) {
        guard force || Date().timeIntervalSince(historyAsked) > 60 else { return }
        historyAsked = Date()
        ask(["history"]) { answer in
            guard let answer, let list = try? JSONDecoder().decode([Song].self, from: Data(answer.utf8)), list != self.history else { return }
            self.history = list
        }
    }

    func applyLook() {
        window?.appearance = mode == "Dark" ? NSAppearance(named: .darkAqua) : mode == "Light" ? NSAppearance(named: .aqua) : nil
        let dark = (window?.effectiveAppearance ?? NSApp.effectiveAppearance).bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let index = icons.firstIndex { $0.name == icon } ?? (look == "Grey" ? (dark ? 3 : 4) : (dark ? 0 : 1))
        guard index != shownIcon, let picture = iconPictures[index] else { return }
        shownIcon = index
        NSApp.applicationIconImage = picture
        NSWorkspace.shared.setIcon(picture, forFile: Bundle.main.bundlePath)
    }

    func makeWindow() -> NSWindow {
        let made = NSWindow(contentRect: NSRect(origin: .zero, size: sizes[2].size), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        made.title = "Scrobbler"
        made.titleVisibility = .hidden
        made.titlebarAppearsTransparent = true
        made.isMovableByWindowBackground = true
        made.isReleasedWhenClosed = false
        made.collectionBehavior = [.fullScreenNone]
        let host = NSHostingView(rootView: WindowView(app: self))
        host.sizingOptions = []
        made.contentView = host
        made.contentMinSize = NSSize(width: 280, height: 420)
        made.setContentSize(sizes[2].size)
        made.center()
        made.delegate = self
        return made
    }

    @objc func showWindow() {
        popover.performClose(nil)
        if window == nil {
            window = makeWindow()
            window?.setFrameAutosaveName("main")
            windowDidResize(Notification(name: NSWindow.didResizeNotification))
        }
        NSApp.setActivationPolicy(.regular)
        applyLook()
        status = readStatus() ?? status
        loadHistory(force: true)
        checkLoved()
        checkPlays()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ note: Notification) {
        if note.object as? NSWindow === window { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func row(_ title: String, _ action: Selector, _ tag: Int, on: Bool, key: String = "") -> NSMenuItem {
        let made = NSMenuItem(title: title, action: action, keyEquivalent: key)
        made.target = self
        made.tag = tag
        made.state = on ? .on : .off
        return made
    }

    func holding(_ title: String, _ rows: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: ""), inside = NSMenu(title: title)
        rows.forEach(inside.addItem)
        parent.submenu = inside
        return parent
    }

    func sizeMenu() -> NSMenuItem {
        holding("Window Size", sizes.enumerated().map { row($1.name, #selector(pickSize(_:)), $0, on: false, key: "\($0 + 1)") })
    }

    func colorMenu() -> NSMenuItem {
        let looks = ["Purple", "Grey"].enumerated().map { row($1, #selector(pickLook(_:)), $0, on: look == $1) }
        let modes = ["Match Mac", "Dark", "Light"].enumerated().map { row($1, #selector(pickMode(_:)), $0, on: mode == $1) }
        return holding("Window Color", looks + [.separator()] + modes)
    }

    @objc func pickSize(_ sender: NSMenuItem) { setSize(sender.tag) }

    func windowDidResize(_ note: Notification) {
        guard let size = window?.contentLayoutRect.size, let full = window?.frame.size else { return }
        let next = size.width >= 660 ? 2 : full.height >= 540 ? 1 : 0
        if next != layout { layout = next }
    }

    func setSize(_ index: Int) {
        if window?.isVisible != true { showWindow() }
        guard let window, sizes.indices.contains(index) else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: sizes[index].size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if let screen = window.screen?.visibleFrame {
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
            frame.origin.y = max(screen.minY, frame.minY)
        }
        window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func setIcon(_ name: String) {
        icon = name
        UserDefaults.standard.set(icon, forKey: "icon")
        applyLook()
    }

    @objc func pickLook(_ sender: NSMenuItem) {
        setLook(sender.title)
    }

    func setLook(_ name: String) {
        look = name
        UserDefaults.standard.set(look, forKey: "look")
        applyLook()
    }

    @objc func pickMode(_ sender: NSMenuItem) {
        setMode(sender.title)
    }

    func setMode(_ name: String) {
        mode = name
        UserDefaults.standard.set(mode, forKey: "mode")
        applyLook()
    }

    func buildMainMenu() {
        let bar = NSMenu()
        let close = NSMenuItem(title: "Close Window and Keep Scrobbling", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "q")
        let shut = NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let small = NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let stop = NSMenuItem(title: "Quit and Stop Scrobbling", action: #selector(quit), keyEquivalent: "")
        stop.target = self
        let prefs = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        prefs.target = self
        bar.addItem(holding("Scrobbler", [prefs, .separator(), close, .separator(), stop]))
        bar.addItem(holding("Window", [shut, small, .separator(), sizeMenu()]))
        NSApp.mainMenu = bar
        applyLook()
        watching = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in DispatchQueue.main.async { self?.applyLook() } }
    }
}

@MainActor func drawBadge(_ file: String) {
    let spots: [CGPoint?] = [nil, CGPoint(x: 10, y: 10), CGPoint(x: 52, y: 46)]
    let sheet = HStack(spacing: 0) {
        ForEach(["Purple", "Grey"], id: \.self) { name in
            ForEach([true, false], id: \.self) { dark in
                HStack(spacing: 24) { ForEach(0..<3, id: \.self) { Badge(size: 56, ring: name == "Purple", spot: spots[$0]) } }.padding(24).background(Look.named(name, dark: dark).back)
            }
        }
    }
    let link = readStatus()?.current?.art
    Covers.shared.load(link, 260)
    Covers.shared.load(link, 132)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
    let cases = HStack(spacing: 40) {
        Jewel(link: link, size: 260)
        Jewel(link: link, size: 260, spot: CGPoint(x: 30, y: 40))
        Jewel(link: link, size: 260, spot: CGPoint(x: 235, y: 200))
        Jewel(link: link, size: 132)
    }.padding(40)
    let renderer = ImageRenderer(content: VStack(spacing: 0) { sheet; cases.background(Look.named("Purple", dark: true).back); cases.background(Look.named("Purple", dark: false).back) })
    renderer.scale = 2
    if let image = renderer.cgImage { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file)) }
}

func drawWindow(_ file: String, _ size: String, _ look: String, _ mode: String) {
    let shared = NSApplication.shared
    shared.setActivationPolicy(.prohibited)
    let sample = App()
    sample.clock.dateFormat = "h:mm a"
    sample.look = look
    sample.mode = mode
    sample.status = readStatus()
    sample.loadHistory(force: true)
    sample.checkLoved()
    sample.checkPlays()
    let window = sample.makeWindow()
    window.appearance = NSAppearance(named: mode == "Dark" ? .darkAqua : .aqua)
    sample.window = window
    sample.settings = ProcessInfo.processInfo.environment["PAGE"] == "settings"
    sample.needsKeys = ProcessInfo.processInfo.environment["KEYS"] == "yes"
    if sample.needsKeys { sample.lastfmNote = "Needs an API key first" }
    window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
    window.orderFrontRegardless()
    let pick = NSMenuItem()
    pick.tag = sizes.firstIndex { $0.name == size } ?? 2
    sample.pickSize(pick)
    if let tall = ProcessInfo.processInfo.environment["HEIGHT"].flatMap(Double.init) { window.setContentSize(NSSize(width: window.frame.width, height: tall)) }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 8))
    if ProcessInfo.processInfo.environment["HEART"] == "empty" {
        sample.loved = false
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
    }
    guard let view = window.contentView?.superview, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
}
