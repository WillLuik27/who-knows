import SwiftUI

enum CommunityRoute: Hashable { case person(Person), me }

struct CommunityTab: View {
    @Environment(Store.self) private var store
    @State private var path: [CommunityRoute] = []
    @State private var query = ""
    @State private var found: [Person] = []
    @State private var searched = ""

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    Heading("Community")
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.soft).accessibilityHidden(true)
                        TextField("Search by name, username or city", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                        if !query.isEmpty { Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }.labelStyle(.iconOnly).foregroundStyle(Color.soft) }
                    }
                    .fieldStyle()
                    if typed.count >= 2 { results } else { lists }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await store.refresh() }
            .screen()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path = [.me] } label: { Avatar(name: store.me?.name, size: 36) }.accessibilityLabel("Your profile")
                }
            }
            .navigationDestination(for: CommunityRoute.self) {
                switch $0 {
                case .person(let p): PersonView(person: p) { path = [] }
                case .me: ProfileView()
                }
            }
            .task(id: typed) {
                guard typed.count >= 2 else { found = []; searched = ""; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await search()
            }
            .onAppear {
                #if DEBUG
                if Mock.screen == "profile" { path = [.me] }
                if ["person", "report"].contains(Mock.screen), let p = store.friends.first { path = [.person(p)] }
                #endif
            }
        }
    }

    private func search() async {
        let t = typed
        do { let r: [Person] = try await API.shared.call("search_people", ["term": t]); if t == typed { found = r; searched = t } } catch is CancellationError {} catch { store.say(error.localizedDescription) }
    }

    @ViewBuilder private var results: some View {
        if !found.isEmpty { section("People", found) } else if searched == typed {
            VStack(alignment: .leading, spacing: 6) { Title("Nobody found"); Text("Check the spelling, or ask them for their username.").foregroundStyle(Color.soft) }.card()
        }
    }

    @ViewBuilder private var lists: some View {
        if !store.incoming.isEmpty { section("Wants to be friends", store.incoming) }
        if store.friends.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Title("Find your friends")
                Text("Search for their name, or give them your username: @\(store.me?.username ?? "")")
            }
            .card()
        } else { section("Your friends (\(store.friends.count))", store.friends) }
        if !store.outgoing.isEmpty { section("Requested", store.outgoing) }
        if let u = URL(string: Config.inviteURL), !Config.inviteURL.isEmpty {
            ShareLink(item: u, message: Text("Come answer my questions on Who Knows. I'm @\(store.me?.username ?? "").")) { Text("Invite a friend") }.buttonStyle(QuietStyle())
        }
    }

    private func section(_ title: String, _ people: [Person]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Title(title)
            ForEach(Array(people.enumerated()), id: \.element.id) { i, p in
                if i > 0 { Divider() }
                HStack(spacing: 10) {
                    NavigationLink(value: CommunityRoute.person(p)) {
                        HStack(spacing: 12) {
                            Avatar(name: p.name)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.body.weight(.semibold))
                                Text(p.place.isEmpty ? "@\(p.username)" : "@\(p.username), \(p.place)").font(.subheadline).foregroundStyle(Color.soft).lineLimit(1)
                                if let up = p.up, let tr = p.troll { Tally(up: up, troll: tr) }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    FriendButton(person: p) { await search() }
                }
                .padding(.vertical, 8)
            }
        }
        .card()
    }
}

/// Add, accept or take back, depending on where things stand.
struct FriendButton: View {
    var person: Person
    var after: () async -> Void
    @Environment(Store.self) private var store
    @State private var busy = false

    private var relation: Person.Relation { store.people.first { $0.id == person.id }?.relation ?? (person.relation == .me ? .me : .none) }

    var body: some View {
        Group {
            switch relation {
            case .none: button("Add", on: false) { await store.act("add_friend", ["person": person.id], done: "Request sent to \(person.name).") }
            case .incoming: button("Accept", on: true) { await store.act("add_friend", ["person": person.id], done: "You're friends with \(person.name) now.") }
            case .outgoing: button("Requested", on: false) { await store.act("remove_friend", ["person": person.id], done: "Request taken back.") }
            case .me, .friend: EmptyView()
            }
        }
        .disabled(busy)
    }

    private func button(_ l: String, on: Bool, _ run: @escaping () async -> Bool) -> some View {
        Button(l) { busy = true; Task { if await run() { await after() }; busy = false } }.buttonStyle(PickStyle(on: on))
            .accessibilityLabel(l == "Requested" ? "Take back request to \(person.name)" : "\(l) \(person.name)")
    }
}

struct PersonView: View {
    var person: Person
    var leave: () -> Void
    @Environment(Store.self) private var store
    @State private var confirm = false

    var body: some View {
        let p = store.people.first { $0.id == person.id } ?? person
        let rel = store.people.first { $0.id == person.id }?.relation ?? Person.Relation.none
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Avatar(name: p.name, size: 82)
                    Text(p.name).font(.system(.largeTitle, design: .rounded, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text(p.place.isEmpty ? "@\(p.username)" : "@\(p.username), \(p.place)").foregroundStyle(Color.soft)
                    if !p.bio.isEmpty { Text(p.bio).multilineTextAlignment(.center) }
                    if rel == .friend, let up = p.up, let tr = p.troll { BigTally(up: up, troll: tr).padding(.top, 8) }
                    if !p.loves.isEmpty { Divider(); Text("Loves talking about \(p.loves.formatted(.list(type: .and)))").font(.subheadline).foregroundStyle(Color.soft).frame(maxWidth: .infinity, alignment: .leading) }
                }
                .frame(maxWidth: .infinity).card()
                switch rel {
                case .friend: Button("Remove friend") { confirm = true }.buttonStyle(QuietStyle())
                case .incoming:
                    HStack(spacing: 12) {
                        Button("Decline") { Task { if await store.act("remove_friend", ["person": p.id]) { leave() } } }.buttonStyle(QuietStyle())
                        Button("Accept") { Task { await store.act("add_friend", ["person": p.id]) } }.buttonStyle(GoStyle())
                    }
                case .outgoing: Button("Take back request") { Task { await store.act("remove_friend", ["person": p.id]) } }.buttonStyle(QuietStyle())
                case .none: Button("Add friend") { Task { await store.act("add_friend", ["person": p.id], done: "Request sent to \(p.name).") } }.buttonStyle(GoStyle())
                case .me: EmptyView()
                }
            }
            .padding(20)
        }
        .screen()
        .toolbar { ToolbarItem(placement: .topBarTrailing) { SafetyMenu(kind: "person", target: p.id, name: p.name) { leave() } } }
        .confirmationDialog("Remove \(p.name) as a friend?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { Task { if await store.act("remove_friend", ["person": p.id]) { leave() } } }
        } message: { Text("You'll stop getting each other's questions.") }
    }
}
