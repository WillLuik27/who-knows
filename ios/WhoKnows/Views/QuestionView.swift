import SwiftUI

struct QuestionTab: View {
    @Environment(Store.self) private var store
    @State private var path: [String] = []
    @State private var yours = false
    @State private var text = ""
    @State private var urgency = 0
    @State private var busy = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Question views", selection: $yours) { Text("Ask").tag(false); Text("Yours (\(store.asked.count))").tag(true) }.pickerStyle(.segmented)
                    if yours { list } else { ask }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await store.refresh() }
            .screen(yours ? .home : Topic.named(Topic.guess(text)))
            .navigationDestination(for: String.self) { ThreadView(id: $0) { path = [] } }
            .onAppear {
                #if DEBUG
                if Mock.screen == "yours" { yours = true }
                if Mock.screen == "thread" { yours = true; path = ["q1"] }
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
                    .onChange(of: text) { if text.count > 140 { text = String(text.prefix(140)) } }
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
                    if await store.act("ask", ["body": text, "urgency": urgency, "topic": Topic.guess(text)], done: "Sent without your name.") { typing = false; text = ""; urgency = 0; yours = true }
                    busy = false
                }
            }
            .buttonStyle(GoStyle(topic: Topic.named(Topic.guess(text)))).disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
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
