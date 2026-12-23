import SwiftUI

struct QuestionTab: View {
    @Environment(Store.self) private var store
    @State private var path: [String] = []
    @State private var text = ""
    @State private var about = Suggest.About()
    /// Once you change the topic or theme yourself, suggestions stop.
    @State private var chosen = false
    @State private var busy = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Question views", selection: Binding(get: { store.yours }, set: { store.yours = $0 })) { Text("Ask").tag(false); Text("Yours (\(store.asked.count))").tag(true) }.pickerStyle(.segmented)
                    if store.yours { list } else { ask }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await store.refresh() }
            .screen(store.yours ? .home : Topic.named(about.topic))
            .navigationDestination(for: String.self) { ThreadView(id: $0) { path = [] } }
            .onAppear {
                #if DEBUG
                if Mock.screen == "asking" { text = "Is it cheating to use a bread machine?" }
                if Mock.screen == "yours" { store.yours = true }
                if Mock.screen == "thread" { store.yours = true; path = ["q1"] }
                #endif
            }
        }
    }

    @ViewBuilder private var ask: some View {
        Heading("What do you want to know?")
        VStack(alignment: .leading, spacing: 16) {
            TextField("Ask anything", text: $text, axis: .vertical).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(4...12).focused($typing).fieldStyle()
                .onChange(of: text) {
                    if text.count > 700 { text = String(text.prefix(700)) }
                    if text.isEmpty { chosen = false }
                    if !chosen { about = Suggest.quick(text) }
                }
                .task(id: text) {
                    guard text.count > 10, !chosen else { return }
                    try? await Task.sleep(for: .seconds(0.8)) // wait for a pause in typing
                    guard !Task.isCancelled, let better = await Suggest.smart(text, known: Array(Set(store.feed.compactMap(\.theme).filter { !$0.isEmpty }))), !Task.isCancelled, !chosen else { return }
                    withAnimation { about = better }
                }
            CountLeft(text: text, limit: 700)
            if text.isEmpty { Text("Send it out for the world to answer.").font(.subheadline).foregroundStyle(Color.soft) } else { aboutRow }
        }
        .card()
        Button("Send") {
            busy = true
            Task {
                if await store.act("ask", ["body": text, "topic": about.topic, "theme": about.theme], done: "Sent!") { typing = false; text = ""; about = Suggest.About(); chosen = false; store.yours = true }
                busy = false
            }
        }
        .buttonStyle(GoStyle(topic: Topic.named(about.topic))).disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
    }

    /// What it's about. Filled in for you, and easy to change.
    private var aboutRow: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Topic", selection: Binding(get: { about.topic }, set: { about = Suggest.About(topic: $0); chosen = true })) {
                    ForEach(Topic.all + [.home]) { Label($0.name, systemImage: $0.symbol).tag($0.id) }
                }
            } label: {
                let t = Topic.named(about.topic)
                HStack(spacing: 6) { Image(systemName: t.symbol).foregroundStyle(Color(hex: t.tint)); Text(t.name); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.lineLimit(1).fixedSize()
            }
            .buttonStyle(PickStyle(on: false)).accessibilityLabel("Topic: \(Topic.named(about.topic).name)")
            TextField("Theme", text: Binding(get: { about.theme }, set: { about.theme = String($0.prefix(30)); chosen = true })).textInputAutocapitalization(.never).submitLabel(.done).fieldStyle()
        }
    }

    @ViewBuilder private var list: some View {
        Heading("Your questions")
        if store.asked.isEmpty { Text("Nothing yet.").card() }
        ForEach(store.asked) { q in
            NavigationLink(value: q.id) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(q.body).font(.system(.headline, design: .rounded)).multilineTextAlignment(.leading).lineLimit(3)
                    HStack {
                        Text(status(q)).font(.subheadline.weight(q.unread > 0 ? .semibold : .regular)).foregroundStyle(q.unread > 0 ? Color.ink : Color.soft)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.soft).accessibilityHidden(true)
                    }
                }
                .card()
            }
            .buttonStyle(.plain)
        }
    }

    private func status(_ q: Asked) -> String {
        if q.unread > 0 { return "\(q.unread) new answer\(q.unread == 1 ? "" : "s")" }
        return q.answers.isEmpty ? q.open ? "Waiting" : "Closed" : "\(q.answers.count) answer\(q.answers.count == 1 ? "" : "s")"
    }
}

struct ThreadView: View {
    var id: String
    var leave: () -> Void
    @Environment(Store.self) private var store
    @State private var confirm = false

    var body: some View {
        let q = store.asked.first { $0.id == id }
        ScrollView {
            VStack(spacing: 16) {
                if let q {
                    QuestionText(q.body)
                    ForEach(q.answers) { ReplyCard(reply: $0) }
                    if q.answers.isEmpty { Text("No answers yet.").foregroundStyle(Color.soft).card() }
                } else { Text("This one's gone.").card() }
            }
            .padding(20)
        }
        .refreshable { await store.refresh() }
        .screen(Topic.named(q?.topic ?? ""))
        .toolbar {
            if q != nil { ToolbarItem(placement: .topBarTrailing) { Button("Delete question", systemImage: "trash") { confirm = true } } }
        }
        .confirmationDialog("Delete this question?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { if await store.act("delete_question", ["question": id]) { leave() } } }
        }
    }
}

struct ReplyCard: View {
    var reply: Reply
    @Environment(Store.self) private var store
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !reply.read {
                Who(name: nil, detail: "Answered you")
                Text("They'll see it was you.").font(.subheadline).foregroundStyle(Color.soft)
                Button("Read it") { go("read_answer", [:]) }.buttonStyle(GoStyle()).disabled(busy)
            } else {
                HStack(alignment: .top) {
                    Who(name: reply.author?.name, detail: reply.author?.place ?? "")
                    Spacer()
                    SafetyMenu(kind: "answer", target: reply.id) {}
                }
                Text(reply.body ?? "").textSelection(.enabled)
                Text(howLabels.at(reply.how ?? 0)).font(.subheadline).foregroundStyle(Color.soft)
                if reply.reaction == nil { Text("React to see who").font(.subheadline.weight(.semibold)) }
                HStack(spacing: 10) {
                    ForEach(Reaction.allCases, id: \.self) { r in
                        Button { go("react", ["reaction": r.rawValue]) } label: { HStack { ReactionIcon(kind: r, size: 27); Text(r.label) } }
                            .buttonStyle(PickStyle(on: reply.reaction == r, wide: true)).disabled(busy).accessibilityAddTraits(reply.reaction == r ? .isSelected : [])
                    }
                }
            }
        }
        .card().animation(.easeInOut, value: reply)
    }

    private func go(_ fn: String, _ extra: [String: Any]) {
        busy = true
        Task { await store.act(fn, ["answer": reply.id].merging(extra) { $1 }); busy = false }
    }
}
