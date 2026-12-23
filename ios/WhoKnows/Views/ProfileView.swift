import AuthenticationServices
import SwiftUI

struct ProfileView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var username = ""
    @State private var place = ""
    @State private var bio = ""
    @State private var other = false
    @State private var newPlace = ""
    @State private var blocks: [Blocked] = []
    @State private var deleting = false
    @State private var busy = false
    @State private var apple = AppleCode()

    private var me: Person? { store.me }
    private var changed: Bool { me.map { $0.name != name || $0.username != username.lowercased() || $0.place != place || $0.bio != bio } ?? false }
    private var topics: [String] { Topic.all.map(\.name) }
    /// Places are the loves that aren't one of the topics.
    private var places: [String] { (me?.loves ?? []).filter { !topics.contains($0) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Heading(me?.name ?? "You")
                BigTally(up: me?.up ?? 0, troll: me?.troll ?? 0).card()
                details
                knows
                loves
                if !store.sent.isEmpty { answers }
                alerts
                if !blocks.isEmpty { blocked }
                about
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.refresh(); await loadBlocks() }
        .screen()
        .onAppear { fill() }
        .task { await loadBlocks() }
        .alert("Delete your account?", isPresented: $deleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete account", role: .destructive) { deleteAccount() }
        } message: { Text("This removes your profile, friends, questions, answers and reactions right away. It can't be undone.\(API.shared.session?.apple == true ? " Apple will ask you to confirm." : "")") }
    }

    private func fill() {
        name = me?.name ?? ""; username = me?.username ?? ""; place = me?.place ?? ""; bio = me?.bio ?? ""
    }

    private func save(loves: [String]? = nil) {
        guard let me else { return }
        busy = true
        Task {
            // Changing a pick saves only the picks, not half-typed details.
            let args: [String: Any] = loves.map { ["username": me.username, "name": me.name, "place": me.place, "bio": me.bio, "loves": $0] }
                ?? ["username": username, "name": name, "place": place, "bio": bio, "loves": me.loves]
            if await store.act("save_profile", args, done: loves == nil ? "Saved." : nil), loves == nil { fill() }
            busy = false
        }
    }

    private func loadBlocks() async { if let b: [Blocked] = try? await API.shared.call("my_blocks") { blocks = b } }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Your name", text: $name).fieldStyle()
            TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
            TextField("Where you live", text: $place).fieldStyle()
            TextField("A line about you", text: $bio, axis: .vertical).lineLimit(1...3).fieldStyle()
            if changed { Button("Save") { save() }.buttonStyle(GoStyle()).disabled(busy) }
        }
        .card()
    }

    private var knows: some View {
        // Answers count once, a thumbs up twice more.
        let score = Dictionary(grouping: store.sent.filter { !$0.topic.isEmpty }, by: \.topic).mapValues { $0.reduce(0) { $0 + ($1.reaction == .up ? 3 : 1) } }
        let top = score.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5), most = Double(max(5, top.first?.value ?? 0))
        return VStack(alignment: .leading, spacing: 12) {
            Title("What we think you know")
            if top.isEmpty { Text("Nothing yet. Answer a few questions, or tell us below.").foregroundStyle(Color.soft) }
            ForEach(Array(top), id: \.key) { k, v in
                VStack(alignment: .leading, spacing: 5) {
                    Text(Topic.named(k).name).font(.subheadline.weight(.semibold))
                    GeometryReader { g in
                        ZStack(alignment: .leading) { Capsule().fill(Color.ink.opacity(0.13)); Capsule().fill(Color(hex: Topic.named(k).tint)).frame(width: g.size.width * Double(v) / most) }
                    }
                    .frame(height: 12).accessibilityHidden(true)
                }
            }
            if !top.isEmpty { Text("Grows when you answer, and more with a thumbs up.").font(.subheadline).foregroundStyle(Color.soft) }
        }
        .card()
    }

    private var loves: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Title("Tell us what you love talking about")
                Text("These options will get more specific as we get to know you.").font(.subheadline).foregroundStyle(Color.soft)
            }
            Flow { ForEach(topics, id: \.self) { pick($0) } }
            Title("Places you know well").padding(.top, 8)
            Flow {
                ForEach(places, id: \.self) { pick($0) }
                Button("Other") { withAnimation { other.toggle() } }.buttonStyle(PickStyle(on: other))
            }
            if other {
                HStack {
                    TextField("Type a place", text: $newPlace).submitLabel(.done).onSubmit(addPlace).fieldStyle()
                    Button("Add", action: addPlace).buttonStyle(PickStyle(on: true)).disabled(newPlace.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
        }
        .card()
    }

    private func pick(_ s: String) -> some View {
        let on = me?.loves.contains(s) == true
        return Button(s) { save(loves: on ? (me?.loves ?? []).filter { $0 != s } : (me?.loves ?? []) + [s]) }.buttonStyle(PickStyle(on: on)).disabled(busy).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func addPlace() {
        let p = String(newPlace.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !p.isEmpty, !busy else { return }
        newPlace = ""
        if me?.loves.contains(where: { $0.lowercased() == p.lowercased() }) != true { save(loves: (me?.loves ?? []) + [p]) }
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 12) {
            Title("Your answers")
            ForEach(Array(store.sent.prefix(20).enumerated()), id: \.element.id) { i, a in
                if i > 0 { Divider() }
                VStack(alignment: .leading, spacing: 4) {
                    Text(a.question).font(.body.weight(.semibold))
                    Text(a.body)
                    HStack(spacing: 6) {
                        if let r = a.reaction { ReactionIcon(kind: r, size: 20) }
                        Text(outcome(a)).font(.subheadline).foregroundStyle(Color.soft)
                    }
                }
            }
        }
        .card()
    }

    private var alerts: some View {
        VStack(alignment: .leading, spacing: 10) {
            Title("Notifications")
            Toggle("New questions from friends", isOn: alert(\.alertQuestions))
            Toggle("Answers to your questions", isOn: alert(\.alertAnswers))
            Text("You'll hear about the first new question, then every fifth one up to 25, until you open the app.").font(.subheadline).foregroundStyle(Color.soft)
            if Alerts.shared.denied, let u = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link("Notifications are off for Who Knows. Turn them on in Settings.", destination: u).font(.subheadline.weight(.semibold)).underline()
            }
        }
        .card()
    }

    private func alert(_ which: WritableKeyPath<Person, Bool?>) -> Binding<Bool> {
        Binding(get: { me?[keyPath: which] ?? true }, set: { on in
            store.me?[keyPath: which] = on
            guard let m = store.me else { return }
            Task { await store.act("save_alerts", ["questions": m.alertQuestions ?? true, "answers": m.alertAnswers ?? true]) }
        })
    }

    private func outcome(_ a: Sent) -> String {
        guard let who = a.asker?.name else { return "Not read yet" }
        return a.reaction.map { "\($0.label) from \(who)" } ?? "Read by \(who)"
    }

    private var blocked: some View {
        VStack(alignment: .leading, spacing: 10) {
            Title("Blocked")
            ForEach(blocks) { b in
                HStack {
                    Who(name: b.person?.name, detail: b.person.map { "@\($0.username)" } ?? "Blocked before you knew who")
                    Spacer()
                    Button("Unblock") { Task { await store.act("unblock", ["entry": b.id]); await loadBlocks() } }.buttonStyle(PickStyle(on: false))
                }
            }
        }
        .card()
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 4) {
            Title("Help and account")
            if let u = URL(string: "mailto:" + Config.supportEmail), !Config.supportEmail.isEmpty { row(Link("Contact us: \(Config.supportEmail)", destination: u)) }
            if let u = URL(string: Config.privacyURL) { row(Link("Privacy policy", destination: u)) }
            row(NavigationLink("Community rules") { ScrollView { VStack(spacing: 16) { Heading("Community rules"); RulesText().card() }.padding(20) }.screen() })
            row(Button("Sign out") { store.signOut() })
            row(Button("Delete account", role: .destructive) { deleting = true }.foregroundStyle(Color.pair(0xB3261E, 0xFF9C94)))
        }
        .card()
    }

    private func row<V: View>(_ v: V) -> some View { v.font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }

    private func deleteAccount() {
        busy = true
        Task {
            defer { busy = false }
            if API.shared.session?.apple == true {
                do { if let code = try await apple.ask() { await API.shared.revokeApple(code: code) } } catch {
                    if (error as? ASAuthorizationError)?.code == .canceled { return } // they changed their mind
                }
            }
            do { try await API.shared.run("delete_me"); API.shared.forget(); store.signOut(); store.say("Your account is deleted.") } catch { store.say(error.localizedDescription) }
        }
    }
}
