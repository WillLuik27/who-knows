import SwiftUI
import Observation

@MainActor
@Observable
final class Store {
    enum Phase { case loading, offline, signedOut, needsProfile, banned, ready }
    enum Tab: Hashable { case answer, question, community }

    var phase = Phase.loading
    var tab = Tab.answer
    /// Whether the Question tab shows your questions or the ask form.
    var yours = false
    var me: Person?
    var feed: [Waiting] = []
    var sent: [Sent] = []
    var asked: [Asked] = []
    var people: [Person] = []
    var toast: String?
    /// Goes up when a friend asks or answers something. The background wave rolls once each time.
    var swell = 0
    /// From Apple, on the first sign-in only.
    var suggestedName = ""

    private var seen: Set<String>?
    private var refreshing = false

    var friends: [Person] { people.filter { $0.relation == .friend } }
    var incoming: [Person] { people.filter { $0.relation == .incoming } }
    var outgoing: [Person] { people.filter { $0.relation == .outgoing } }
    var unread: Int { asked.reduce(0) { $0 + $1.unread } }

    func start() async {
        #if DEBUG
        if Mock.on {
            tab = ["question": .question, "community": .community][Mock.tab] ?? .answer
            if Mock.screen == "welcome" { phase = .signedOut; return }
            await load()
            return
        }
        #endif
        guard API.shared.session != nil else { phase = .signedOut; return }
        await load()
    }

    func load() async {
        do {
            me = try await API.shared.call("me") as Person?
            if me == nil { phase = .needsProfile } else if me?.banned == true { phase = .banned } else {
                await refresh()
                // Signing in starts from the signed-out screen, so go by the session, not by the phase.
                if (API.shared.session != nil || isMock) && phase != .banned {
                    phase = .ready
                    await Alerts.shared.seen()
                }
            }
        } catch {
            if API.shared.session == nil { signOut() } else { phase = .offline }
        }
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            async let a: Person? = API.shared.call("me")
            async let b: [Waiting] = API.shared.call("feed")
            async let c: [Sent] = API.shared.call("my_answers")
            async let d: [Asked] = API.shared.call("my_questions")
            async let e: [Person] = API.shared.call("my_people")
            let got = try await (a, b, c, d, e)
            if got.0?.banned == true { phase = .banned; return }
            if let p = got.0 { me = p }
            feed = got.1; sent = got.2; asked = got.3; people = got.4
            let now = Set(feed.map(\.id) + asked.flatMap { $0.answers.map(\.id) })
            if let seen, !now.subtracting(seen).isEmpty { swell += 1 }
            seen = (seen ?? []).union(now)
        } catch is CancellationError {
        } catch { if API.shared.session == nil && !isMock { signOut() } }
    }

    private var isMock: Bool {
        #if DEBUG
        return Mock.on
        #else
        return false
        #endif
    }

    /// Runs one change, then refreshes. Shows the server's message when it is refused.
    @discardableResult
    func act(_ name: String, _ args: [String: Any] = [:], done: String? = nil) async -> Bool {
        do {
            try await API.shared.run(name, args)
            await refresh()
            if let done { say(done) }
            return true
        } catch is CancellationError { return false } catch {
            if API.shared.session == nil && !isMock { signOut() }
            say(error.localizedDescription)
            return false
        }
    }

    func say(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if toast == text { toast = nil }
        }
    }

    func signOut() {
        API.shared.signOut()
        me = nil; feed = []; sent = []; asked = []; people = []; seen = nil; toast = nil
        tab = .answer
        yours = false
        phase = .signedOut
    }
}
