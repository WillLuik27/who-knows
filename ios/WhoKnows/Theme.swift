import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }
    static let ink = pair(0x07242B, 0xF3FBFA)
    static let soft = pair(0x23454C, 0xC6D9D9)
    static let onInk = pair(0xFFFFFF, 0x07242B)
}

private func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
    func c(_ s: UInt32) -> Double { (Double(a >> s & 255) * t + Double(b >> s & 255) * (1 - t)) / 255 }
    return Color(red: c(16), green: c(8), blue: c(0))
}

// MARK: Background

/// Sky and three hills. Still, except for one slow roll when a friend asks or answers.
struct Backdrop: View {
    var topic: Topic
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    private var dark: Bool { scheme == .dark }
    private var sky: [Color] {
        dark ? [mix(topic.hills[1], 0x03090C, 0.42), mix(topic.hills[0], 0x040B0E, 0.48)] : topic.sky.map { Color(hex: $0) }
    }
    private var hills: [Color] {
        let far = dark ? mix(topic.hills[0], 0x04090C, 0.52) : Color(hex: topic.hills[0])
        let near = dark ? mix(topic.hills[1], 0x03070A, 0.58) : Color(hex: topic.hills[1])
        let mid = dark ? mix(topic.hills[1], 0x04090C, 0.72) : mix(topic.hills[0], topic.hills[1], 0.5)
        return [far, mid, near]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.72))
            ForEach(0..<3, id: \.self) { i in
                Hill(layer: i).fill(hills[i])
                    .overlay { if i == 0 { Hill(layer: 0, line: true).stroke(.white.opacity(dark ? 0.15 : 0.4), lineWidth: 2) } }
                    .keyframeAnimator(initialValue: CGSize.zero, trigger: still ? 0 : store.swell) { v, o in v.offset(o) } keyframes: { _ in
                        KeyframeTrack(\.width) {
                            CubicKeyframe(0, duration: 0.2 * Double(i) + 0.01)
                            CubicKeyframe(-24, duration: 1.6); CubicKeyframe(20, duration: 1.6); CubicKeyframe(-13, duration: 1.6); CubicKeyframe(7, duration: 1.6); CubicKeyframe(0, duration: 1.6)
                        }
                        KeyframeTrack(\.height) {
                            CubicKeyframe(0, duration: 0.2 * Double(i) + 0.01)
                            CubicKeyframe(-12, duration: 1.6); CubicKeyframe(9, duration: 1.6); CubicKeyframe(-6, duration: 1.6); CubicKeyframe(3, duration: 1.6); CubicKeyframe(0, duration: 1.6)
                        }
                    }
            }
        }
        .animation(.easeInOut(duration: 0.7), value: topic)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Drawn on a 400 by 860 board that is scaled to fill the screen.
struct Hill: Shape {
    var layer: Int
    var line = false

    private static let curves: [[CGFloat]] = [
        [-400, 610, -200, 520, 20, 470, 118, 512, 216, 554, 268, 594, 332, 556, 396, 518, 422, 486, 802, 516],
        [-400, 640, -100, 640, 40, 600, 150, 652, 260, 704, 340, 682, 420, 640, 500, 598, 620, 620, 800, 620],
        [-400, 760, -120, 700, 60, 700, 170, 742, 280, 784, 340, 776, 430, 736, 520, 696, 620, 716, 800, 716],
    ]

    func path(in r: CGRect) -> Path {
        let k = max(r.width / 400, r.height / 860)
        let c = Self.curves[layer]
        func p(_ i: Int) -> CGPoint { CGPoint(x: r.midX + (c[i] - 200) * k, y: r.midY + (c[i + 1] - 430) * k) }
        var path = Path()
        path.move(to: p(0))
        for i in stride(from: 2, to: c.count, by: 6) { path.addCurve(to: p(i + 4), control1: p(i), control2: p(i + 2)) }
        if !line {
            path.addLine(to: CGPoint(x: r.midX + 600 * k, y: r.maxY + 60))
            path.addLine(to: CGPoint(x: r.midX - 600 * k, y: r.maxY + 60))
            path.closeSubpath()
        }
        return path
    }
}

// MARK: Glass

extension View {
    /// Liquid Glass where the phone has it, frosted material before that.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, fill: Double = 0.3) -> some View {
        let base = background(shape.fill(Color(uiColor: .systemBackground).opacity(fill)))
        if #available(iOS 26.0, *) {
            base.glassEffect(.regular, in: shape)
        } else {
            base.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 8)
        }
    }

    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(18).glass(RoundedRectangle(cornerRadius: 28, style: .continuous), fill: 0.5)
    }

    /// The scene behind, with room to scroll and pull to refresh.
    func screen(_ topic: Topic = .home) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Backdrop(topic: topic)).foregroundStyle(Color.ink)
            .navigationBarTitleDisplayMode(.inline).solidTabBar()
    }

    /// Before Liquid Glass the tab bar is see-through over the hills, which hides its icons.
    @ViewBuilder
    private func solidTabBar() -> some View {
        if #available(iOS 26.0, *) { self } else {
            toolbarBackground(Color(uiColor: .systemBackground).opacity(0.92), for: .tabBar).toolbarBackground(.visible, for: .tabBar)
        }
    }

    func fieldStyle() -> some View {
        padding(.horizontal, 15).padding(.vertical, 13)
            .background(Color(uiColor: .systemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.ink.opacity(0.18)))
    }
}

struct GoStyle: ButtonStyle {
    @Environment(\.isEnabled) private var on
    var topic: Topic = .home

    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.headline).foregroundStyle(Color.onInk)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.pair(topic.hills[1], 0xF3FBFA), in: Capsule())
            .opacity(on ? 1 : 0.45).scaleEffect(c.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: c.isPressed)
    }
}

struct QuietStyle: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 56).contentShape(Capsule()).glass(Capsule())
            .scaleEffect(c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.15), value: c.isPressed)
    }
}

/// A choice that can be on or off.
struct PickStyle: ButtonStyle {
    var on: Bool
    var wide = false

    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color.onInk : Color.ink)
            .padding(.horizontal, 15).frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 54 : 44)
            .background(on ? AnyShapeStyle(Color.pair(0x075763, 0xF3FBFA)) : AnyShapeStyle(Color(uiColor: .systemBackground).opacity(0.55)), in: Capsule())
            .overlay(Capsule().stroke(Color.ink.opacity(on ? 0 : 0.18)))
            .contentShape(Capsule()).opacity(c.isPressed ? 0.7 : 1)
    }
}

// MARK: Small pieces

struct Heading: View {
    var text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.system(.largeTitle, design: .rounded, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

struct Title: View {
    var text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(.system(.title3, design: .rounded, weight: .semibold)).accessibilityAddTraits(.isHeader) }
}

struct Avatar: View {
    var name: String?
    var size: CGFloat = 42
    private static let tints: [UInt32] = [0xFF9F7A, 0xFFD15C, 0x8FD9C4, 0x9CC7FF, 0xFFADC4, 0xC9DD6B, 0xF0B98A]

    var body: some View {
        ZStack {
            if let name, let first = name.first {
                Circle().fill(Color(hex: Self.tints[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 7]))
                Text(String(first).uppercased()).font(.system(size: size * 0.43, weight: .semibold, design: .rounded)).foregroundStyle(Color(hex: 0x07242B))
            } else {
                Circle().fill(Color.pair(0xCFE0E0, 0x48656B))
                Image(systemName: "person.fill").font(.system(size: size * 0.42)).foregroundStyle(Color.pair(0x3C5D63, 0xD9E8E8))
            }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Stays out of the way until there are 100 characters left.
struct CountLeft: View {
    var text: String
    var limit: Int
    var body: some View {
        let left = limit - text.count
        if left <= 100 {
            Text("\(left)").font(.subheadline).monospacedDigit().foregroundStyle(Color.soft)
                .frame(maxWidth: .infinity, alignment: .trailing).accessibilityLabel("\(left) characters left")
        }
    }
}

/// Question text that steps down in size as it gets longer.
struct QuestionText: View {
    var text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.system(text.count < 90 ? .largeTitle : text.count < 220 ? .title2 : .body, design: .rounded, weight: .semibold))
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// A name and a line under it. No name means they aren't revealed yet.
struct Who: View {
    var name: String?
    var detail: String
    var body: some View {
        HStack(spacing: 11) {
            Avatar(name: name)
            VStack(alignment: .leading, spacing: 1) {
                Text(name ?? "Someone").font(.body.weight(.semibold))
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(Color.soft) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReactionIcon: View {
    var kind: Reaction
    var size: CGFloat = 24
    var body: some View {
        Group {
            if kind == .up {
                Image(systemName: "hand.thumbsup.fill").resizable().scaledToFit().foregroundStyle(Color(hex: 0xF5A623)).padding(size * 0.06)
            } else { TrollFace() }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// An original little green troll, drawn on a 32 point board.
struct TrollFace: View {
    var body: some View {
        Canvas { g, s in
            g.scaleBy(x: s.width / 32, y: s.height / 32)
            func poly(_ p: [CGFloat], _ c: UInt32) {
                var path = Path(); path.move(to: CGPoint(x: p[0], y: p[1]))
                for i in stride(from: 2, to: p.count, by: 2) { path.addLine(to: CGPoint(x: p[i], y: p[i + 1])) }
                path.closeSubpath(); g.fill(path, with: .color(Color(hex: c)))
            }
            func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ c: UInt32) {
                g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(Color(hex: c)))
            }
            func stroke(_ w: CGFloat, _ build: (inout Path) -> Void) {
                var p = Path(); build(&p); g.stroke(p, with: .color(Color(hex: 0x24401C)), style: StrokeStyle(lineWidth: w, lineCap: .round))
            }
            poly([8, 13, 1, 9.5, 3, 18, 9, 20], 0x6FA35A); poly([24, 13, 31, 9.5, 29, 18, 23, 20], 0x6FA35A)
            poly([9.5, 9, 8, 2, 14, 6.5], 0xF3E2BD); poly([22.5, 9, 24, 2, 18, 6.5], 0xF3E2BD)
            oval(16, 17.2, 10, 11.7, 0x8CC474)
            stroke(1.8) { $0.move(to: CGPoint(x: 9.5, y: 11.5)); $0.addLine(to: CGPoint(x: 14, y: 13.3)) }
            stroke(1.8) { $0.move(to: CGPoint(x: 22.5, y: 11.5)); $0.addLine(to: CGPoint(x: 18, y: 13.3)) }
            oval(12, 15.3, 1.5, 1.5, 0x24401C); oval(20, 15.3, 1.5, 1.5, 0x24401C); oval(16, 18.8, 3.3, 2.5, 0x5F9150)
            poly([11.5, 24.3, 12.5, 21.3, 13.9, 24.6], 0xFFFFFF); poly([20.5, 24.3, 19.5, 21.3, 18.1, 24.6], 0xFFFFFF)
            stroke(1.7) { $0.move(to: CGPoint(x: 10, y: 23.5)); $0.addQuadCurve(to: CGPoint(x: 22, y: 23.5), control: CGPoint(x: 16, y: 27)) }
        }
    }
}

struct Tally: View {
    var up: Int
    var troll: Int
    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 5) { ReactionIcon(kind: .up, size: 17); Text("\(up)") }
            HStack(spacing: 5) { ReactionIcon(kind: .troll, size: 19); Text("\(troll)") }
        }
        .font(.subheadline.weight(.semibold)).monospacedDigit()
        .accessibilityElement(children: .ignore).accessibilityLabel("\(up) thumbs up, \(troll) trolls")
    }
}

struct BigTally: View {
    var up: Int
    var troll: Int
    var body: some View {
        HStack { stat(.up, up, "thumbs up"); stat(.troll, troll, "trolls") }
    }
    private func stat(_ k: Reaction, _ n: Int, _ l: String) -> some View {
        VStack(spacing: 4) {
            ReactionIcon(kind: k, size: 38)
            Text("\(n)").font(.system(.largeTitle, design: .rounded, weight: .semibold)).monospacedDigit()
            Text(l).font(.subheadline).foregroundStyle(Color.soft)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

/// Wraps its children onto new lines.
struct Flow: Layout {
    var gap: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = place(subviews, proposal.width ?? 320)
        return CGSize(width: proposal.width ?? r.width, height: r.height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, place(subviews, b.width).points) { s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: ProposedViewSize(width: b.width, height: nil)) }
    }
    private func place(_ subs: Subviews, _ width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, most: CGFloat = 0, out: [CGPoint] = []
        for s in subs {
            let z = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + z.width > width { x = 0; y += row + gap; row = 0 }
            out.append(CGPoint(x: x, y: y)); x += z.width + gap; row = max(row, z.height); most = max(most, x - gap)
        }
        return (out, most, y + row)
    }
}
