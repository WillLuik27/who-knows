import SwiftUI

enum AnswerRoute: Hashable {
    case groups(String)
    /// A topic, and the ids in the group that was picked. No topic means anything goes.
    case deck(String?, [String]?)
}

struct AnswerTab: View {
    @Environment(Store.self) private var store
    @State private var path: [AnswerRoute] = []
    @State private var page = 0

    private struct Option: Identifiable { var topic: Topic; var count: Int; var id: String { topic.id } }

    /// Topics with something waiting. The ones you love talking about come first.
    private var options: [Option] {
        let counts = Dictionary(grouping: store.feed, by: \.topic).mapValues(\.count), loves = store.me?.loves ?? []
        return (Topic.all + [.home]).compactMap { t in counts[t.id].map { Option(topic: t, count: $0) } }
            .enumerated().sorted { a, b in
                let x = loves.contains(a.element.topic.name), y = loves.contains(b.element.topic.name)
                return x == y ? a.offset < b.offset : x
            }.map(\.element)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 22) {
                    if store.feed.isEmpty { empty } else {
                        Heading("What do you feel like answering?")
                        let all = options, pages = max(1, (all.count + 4) / 5), p = min(page, pages - 1)
                        BubbleField(items: all.dropFirst(p * 5).prefix(5).map { .init(id: $0.id, topic: $0.topic, count: $0.count) }, pick: open)
                        HStack(spacing: 10) {
                            if pages > 1 { Button("Something else") { withAnimation { page = (p + 1) % pages } }.buttonStyle(QuietStyle()) }
                            Button("Surprise me") { path = [.deck(nil, nil)] }.buttonStyle(QuietStyle())
                        }
                    }
                }
                .padding(20)
            }
            .refreshable { await store.refresh() }
            .screen()
            .navigationDestination(for: AnswerRoute.self) {
                switch $0 {
                case .groups(let t): GroupsView(topic: t) { path.append(.deck(t, $0)) }
                case .deck(let t, let ids): DeckView(topic: t, ids: ids) { leave(t) }
                }
            }
            .onAppear {
                #if DEBUG
                if Mock.screen == "deck" || Mock.screen == "write" { path = [.deck("food", nil)] }
                if Mock.screen == "groups" { open("travel") }
                if Mock.screen == "groups2" { open("food") }
                #endif
            }
        }
    }

    /// Shows the second level when there's more than one kind of question to choose from.
    private func open(_ topic: String) {
        let kinds = QuestionGroup.make(from: store.feed.filter { $0.topic == topic }, topic: topic).count
        path = [kinds > 1 ? .groups(topic) : .deck(topic, nil)]
    }

    /// Back to the topic while it still has questions, otherwise to all topics.
    private func leave(_ topic: String?) {
        if path.count > 1, store.feed.contains(where: { $0.topic == topic }) { path.removeLast() } else { path = [] }
    }

    @ViewBuilder private var empty: some View {
        Heading("Nothing waiting")
        VStack(alignment: .leading, spacing: 14) {
            Text(store.friends.isEmpty ? "Questions here come from your friends. Add a few people to get started." : "You're all caught up. When a friend asks something, it shows up here without their name.")
            if store.friends.isEmpty { Button("Find people") { store.tab = .community }.buttonStyle(GoStyle()) }
        }
        .card()
    }
}

/// What the waiting questions in one topic are about.
struct GroupsView: View {
    var topic: String
    var pick: ([String]?) -> Void
    @Environment(Store.self) private var store
    @State private var page = 0

    var body: some View {
        let t = Topic.named(topic), all = QuestionGroup.make(from: store.feed.filter { $0.topic == topic }, topic: topic)
        let pages = max(1, (all.count + 4) / 5), p = min(page, pages - 1)
        ScrollView {
            VStack(spacing: 22) {
                Heading(topic.isEmpty ? "What about?" : "What about \(t.name.lowercased())?")
                if all.isEmpty { Text("You've been through everything here.").card() } else {
                    BubbleField(items: all.dropFirst(p * 5).prefix(5).map { .init(id: $0.id, topic: t, count: $0.questions.count, name: $0.name, symbol: $0.symbol) }) { id in
                        pick(all.first { $0.id == id }?.questions)
                    }
                    HStack(spacing: 10) {
                        if pages > 1 { Button("Something else") { withAnimation { page = (p + 1) % pages } }.buttonStyle(QuietStyle()) }
                        Button("Surprise me") { pick(nil) }.buttonStyle(QuietStyle())
                    }
                }
            }
            .padding(20)
        }
        .refreshable { await store.refresh() }
        .screen(t)
    }
}

/// Glass bubbles that drift a few points around their spot, each with slow warm rings on its own beat.
struct BubbleField: View {
    struct Item: Identifiable { var id: String; var topic: Topic; var count: Int; var name: String?; var symbol: String? }
    var items: [Item]
    var pick: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    /// Size, x and y as a percentage of the width, for one to five bubbles.
    private static let spots: [[(CGFloat, CGFloat, CGFloat)]] = [
        [(64, 18, 14)], [(56, 0, 2), (50, 47, 50)], [(52, 0, 0), (44, 56, 12), (48, 24, 57)],
        [(48, 0, 0), (42, 56, 5), (42, 3, 52), (46, 51, 51)], [(48, 0, 0), (42, 56, 4), (42, 1, 51), (46, 51, 49), (37, 30, 90)],
    ]
    private static let warm: [UInt32] = [0xFF8A3D, 0xFFC04D, 0xFF6B57]
    private static let beats: [Double] = [13, 17, 15, 19, 11]
    private static let drifts: [Double] = [10, 12.5, 11, 14, 9]

    var body: some View {
        let spots = Self.spots[max(0, min(items.count, 5) - 1)]
        let tall = spots.map { $0.0 + $0.2 }.max() ?? 100
        GeometryReader { geo in
            let u = geo.size.width / 100
            TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
                let t = still ? 0 : time.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .topLeading) {
                    if !still {
                        Canvas { g, _ in
                            for i in spots.indices where i < items.count {
                                let s = spots[i], d = drift(i, t), mid = CGPoint(x: (s.1 + s.0 / 2) * u + d.width + 60, y: (s.2 + s.0 / 2) * u + d.height + 60)
                                for k in 0..<3 {
                                    let f = (t / Self.beats[i] + Double(k) / 3).truncatingRemainder(dividingBy: 1), r = s.0 / 2 * u * (0.97 + 0.45 * f)
                                    let alpha = f < 0.18 ? f / 0.18 * 0.55 : (1 - f) / 0.82 * 0.55
                                    g.stroke(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: Self.warm[k]).opacity(alpha)), lineWidth: 2)
                                }
                            }
                        }
                        .frame(width: geo.size.width + 120, height: tall * u + 120).offset(x: -60, y: -60).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    ForEach(Array(items.prefix(5).enumerated()), id: \.element.id) { i, item in
                        let s = spots[i], d = drift(i, t)
                        Button { pick(item.id) } label: { label(item, big: s.0 > 47) }
                            .buttonStyle(BubbleStyle()).frame(width: s.0 * u, height: s.0 * u)
                            .offset(x: s.1 * u + d.width, y: s.2 * u + d.height)
                    }
                }
            }
        }
        .aspectRatio(100 / tall, contentMode: .fit)
    }

    private func drift(_ i: Int, _ t: Double) -> CGSize {
        guard !still else { return .zero }
        let a = t / Self.drifts[i] * 2 * .pi + Double(i) * 1.7
        return CGSize(width: 3.5 * sin(a), height: 4 * cos(a * 0.8))
    }

    private func label(_ item: Item, big: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: item.symbol ?? item.topic.symbol).font(.system(size: big ? 28 : 22, weight: .semibold)).foregroundStyle(Color(hex: item.topic.tint)).accessibilityHidden(true)
            Text(item.name ?? item.topic.name).font(.system(big ? .title3 : .headline, design: .rounded, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            Text("\(item.count) waiting").font(.footnote).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
    }
}

private struct BubbleStyle: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Circle()).glass(Circle(), fill: 0.35)
            .scaleEffect(c.isPressed ? 1.07 : 1).animation(.spring(duration: 0.25), value: c.isPressed)
    }
}

/// One question at a time.
struct DeckView: View {
    var topic: String?
    var ids: [String]?
    var leave: () -> Void
    @Environment(Store.self) private var store
    @State private var current: Waiting?
    @State private var writing = false
    @State private var answered: Waiting?
    @State private var text = ""
    @State private var how = 0
    @State private var drag: CGFloat = 0
    @State private var busy = false
    @FocusState private var typing: Bool

    private var shown: Topic { Topic.named((answered ?? current)?.topic ?? topic ?? "") }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let q = answered { sentCard(q) } else if let q = current { if writing { write(q) } else { card(q) } } else { done }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .screen(shown)
        .toolbar {
            if let q = current, answered == nil {
                ToolbarItem(placement: .topBarTrailing) { SafetyMenu(kind: "question", target: q.id) { next() } }
            }
        }
        .navigationBarBackButtonHidden(writing && answered == nil)
        .toolbar {
            if writing && answered == nil { ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.left") { withAnimation { writing = false } } } }
        }
        .onAppear {
            if current == nil && answered == nil { next() }
            #if DEBUG
            if Mock.screen == "write" { writing = true }
            #endif
        }
    }

    private func next() {
        let old = current?.id
        let pool = store.feed.filter { q in q.id != old && (topic == nil || q.topic == topic) && (ids?.contains(q.id) ?? true) }
        withAnimation(.spring(duration: 0.4)) {
            answered = nil; writing = false; text = ""; how = 0; drag = 0
            current = topic == nil || ids == nil ? pool.randomElement() : pool.first
        }
    }

    private func skip(_ q: Waiting) {
        next()
        store.feed.removeAll { $0.id == q.id }
        Task { await store.act("skip_question", ["question": q.id]) }
    }

    private func card(_ q: Waiting) -> some View {
        VStack(spacing: 26) {
            VStack(alignment: .leading, spacing: 22) {
                Who(name: nil, detail: urgencyLabels.at(q.urgency))
                Text(q.body).font(.system(.largeTitle, design: .rounded, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 40)
                Divider()
                Text("You'll find out which friend asked once they read your answer.").font(.subheadline).foregroundStyle(Color.soft)
            }
            .frame(minHeight: 330).card()
            .offset(x: drag).rotationEffect(.degrees(drag / 26))
            .gesture(DragGesture(minimumDistance: 20).onChanged { if abs($0.translation.width) > abs($0.translation.height) { drag = $0.translation.width } }.onEnded { _ in
                if drag < -100 { skip(q) } else { if drag > 100 { start() }; withAnimation(.spring) { drag = 0 } }
            })
            HStack(spacing: 12) {
                Button("Skip") { skip(q) }.buttonStyle(QuietStyle())
                Button("I know this") { start() }.buttonStyle(GoStyle(topic: shown))
            }
        }
        .id(q.id).transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
    }

    private func start() { withAnimation { writing = true }; typing = true }

    private func write(_ q: Waiting) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 16) {
                Who(name: nil, detail: urgencyLabels.at(q.urgency))
                Text(q.body).font(.system(.title2, design: .rounded, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                HStack { Text("Your answer").font(.subheadline.weight(.semibold)); Spacer(); Text("\(280 - text.count)").font(.subheadline).monospacedDigit().foregroundStyle(Color.soft).accessibilityLabel("\(280 - text.count) characters left") }
                TextField("Write it like you'd text a friend", text: $text, axis: .vertical).lineLimit(4...9).focused($typing).fieldStyle()
                    .onChange(of: text) { if text.count > 280 { text = String(text.prefix(280)) } }
                Text("How do you know?").font(.subheadline.weight(.semibold))
                Picker("How do you know?", selection: $how) { ForEach(0..<3, id: \.self) { Text(howLabels[$0]).tag($0) } }.pickerStyle(.segmented)
            }
            .card()
            Button("Send answer") {
                busy = true
                Task {
                    if await store.act("send_answer", ["question": q.id, "body": text, "how": how]) { typing = false; withAnimation { answered = q } }
                    busy = false
                }
            }
            .buttonStyle(GoStyle(topic: shown)).disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 1)
        }
    }

    private func sentCard(_ q: Waiting) -> some View {
        VStack(spacing: 26) {
            if let a = store.sent.first(where: { $0.questionId == q.id }) { SentCard(answer: a) }
            HStack(spacing: 12) {
                Button("Done", action: leave).buttonStyle(QuietStyle())
                Button("Next question") { next() }.buttonStyle(GoStyle(topic: shown))
            }
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("That's all for now")
            Text("You've been through everything here.")
            Button("Back to topics", action: leave).buttonStyle(GoStyle())
        }
        .card()
    }
}

/// An answer you gave, and what became of it.
struct SentCard: View {
    var answer: Sent

    private var headline: String {
        guard let n = answer.asker?.name else { return "Answer sent" }
        switch answer.reaction {
        case .up: return "\(n) gave you a thumbs up"
        case .troll: return "\(n) called you a troll"
        case nil: return "It was \(n)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Who(name: answer.asker?.name, detail: answer.read ? "Asked this one" : "Hasn't read it yet")
            Text(headline).font(.system(.title, design: .rounded, weight: .semibold))
            if let r = answer.reaction { ReactionIcon(kind: r, size: 60) }
            Text(answer.question).font(.subheadline).foregroundStyle(Color.soft)
            Text(answer.body)
            if !answer.read { Divider(); Text("You'll find out which friend asked once they read it.").font(.subheadline).foregroundStyle(Color.soft) }
        }
        .card()
    }
}
