import SwiftUI

struct QuestionTab: View {
    @Environment(Store.self) private var store
    @State private var path: [String] = []
    @State private var text = ""
    @State private var urgency = 0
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
        let n = store.friends.count
        Heading("Ask your friends anything")
        if n == 0 {
            VStack(alignment: .leading, spacing: 14) {
                Title("You need a friend first")
                Text("Questions here only go to your friends.")
                Button("Find people") { store.tab = .community }.buttonStyle(GoStyle())
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 16) {
                TextField("The thing you'd feel silly asking out loud", text: $text, axis: .vertical).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(4...7).focused($typing).fieldStyle()
                    .onChange(of: text) {
                        if text.count > 140 { text = String(text.prefix(140)) }
                        if text.isEmpty { chosen = false }
                        if !chosen { about = Suggest.quick(text) }
                    }
                    .task(id: text) {
                        guard text.count > 10, !chosen else { return }
                        try? await Task.sleep(for: .seconds(0.8)) // wait for a pause in typing
                        guard !Task.isCancelled, let better = await Suggest.smart(text, known: Array(Set(store.feed.compactMap(\.theme).filter { !$0.isEmpty }))), !Task.isCancelled, !chosen else { return }
                        withAnimation { about = better }
                    }
                if !text.isEmpty { aboutRow }
                Text("When do you need it?").font(.subheadline.weight(.semibold))
                Picker("When do you need it?", selection: $urgency) { ForEach(0..<3, id: \.self) { Text(urgencyLabels[$0]).tag($0) } }.pickerStyle(.segmented)
                Divider()
                Text("Goes to \(n == 1 ? "your one friend" : "all \(n) of your friends") without your name. Whoever answers finds out it was you once you open their answer.\(n < 4 ? " With so few friends, they may guess." : "")")
                    .font(.subheadline).foregroundStyle(Color.soft)
            }
            .card()
            Button("Ask my friends") {
                busy = true
                Task {
                    if await store.act("ask", ["body": text, "urgency": urgency, "topic": about.topic, "theme": about.theme], done: "Sent without your name.") { typing = false; text = ""; urgency = 0; about = Suggest.About(); chosen = false; store.yours = true }
                    busy = false
                }
            }
            .buttonStyle(GoStyle(topic: Topic.named(about.topic))).disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
        }
    }

    /// What it's about, and exactly what friends will be told.
    private var aboutRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What's it about?").font(.subheadline.weight(.semibold))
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
            Text("Friends will see: \u{201C}\(about.notice)\u{201D}").font(.subheadline).foregroundStyle(Color.soft).contentTransition(.opacity)
        }
    }

    @ViewBuilder private var list: some View {
        Heading("Your questions")
        if store.asked.isEmpty { Text("Nothing yet. Ask something and it'll be here.").card() }
        ForEach(store.asked) { q in
            NavigationLink(value: q.id) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(q.body).font(.system(.headline, design: .rounded)).multilineTextAlignment(.leading)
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
        return q.answers.isEmpty ? "Waiting for your friends" : "\(q.answers.count) answer\(q.answers.count == 1 ? "" : "s")"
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
                    Heading(q.body)
                    Text(urgencyLabels.at(q.urgency)).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(q.answers) { ReplyCard(reply: $0) }
                    if q.answers.count < q.sentTo {
                        VStack(alignment: .leading, spacing: 6) {
                            Title(q.answers.isEmpty ? "Your friends have it" : "Still open to your friends")
                            Text(q.answers.isEmpty ? "They can't see it's from you. Answers will show up here." : "More answers will show up here.").foregroundStyle(Color.soft)
                        }
                        .card()
                    }
                } else { Text("This question was deleted.").card() }
            }
            .padding(20)
        }
        .refreshable { await store.refresh() }
        .screen(Topic.named(q?.topic ?? ""))
        .toolbar {
            if q != nil { ToolbarItem(placement: .topBarTrailing) { Button("Delete question", systemImage: "trash") { confirm = true } } }
        }
        .confirmationDialog("Delete this question and its answers?", isPresented: $confirm, titleVisibility: .visible) {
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
                Who(name: nil, detail: "Answered your question")
                Text("Once you open this, they'll know you asked.")
                Button("Read the answer") { go("read_answer", [:]) }.buttonStyle(GoStyle()).disabled(busy)
            } else {
                HStack(alignment: .top) {
                    Who(name: reply.author?.name, detail: reply.author?.place ?? "Answered your question")
                    Spacer()
                    SafetyMenu(kind: "answer", target: reply.id) {}
                }
                Text(reply.body ?? "").textSelection(.enabled)
                Text(howLabels.at(reply.how ?? 0)).font(.subheadline).foregroundStyle(Color.soft)
                Text(reply.reaction == nil ? "React to see who wrote it" : "Your reaction").font(.subheadline.weight(.semibold))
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
