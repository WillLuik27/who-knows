import SwiftUI

@main
struct WhoKnowsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView().environment(store).tint(.ink)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch store.phase {
            case .loading:
                Backdrop(topic: .home)
                ProgressView()
            case .offline:
                Notice(title: "Can't connect", text: "Check your connection and try again.", button: "Try again") { store.phase = .loading; Task { await store.load() } }
            case .signedOut: SignInView()
            case .needsProfile: SetupView()
            case .banned:
                Notice(title: "Account suspended", text: "This account broke the community rules. If you think that's a mistake, email \(Config.supportEmail).", button: "Sign out") { store.signOut() }
            case .ready: MainTabs()
            }
        }
        .overlay(alignment: .bottom) { ToastView() }
        .task { await store.start() }
        // Checks for new questions and answers while the app is open.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                if store.phase == .ready { await Alerts.shared.seen(); await store.refresh() }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
}

struct MainTabs: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.tab) {
            AnswerTab().tabItem { Label("Answer", systemImage: "checkmark.bubble") }.tag(Store.Tab.answer)
            QuestionTab().tabItem { Label("Question", systemImage: "questionmark.circle") }.badge(store.unread).tag(Store.Tab.question)
            CommunityTab().tabItem { Label("Community", systemImage: "person.2") }.badge(store.incoming.count).tag(Store.Tab.community)
        }
        .task(id: store.friends.isEmpty) { if !store.friends.isEmpty { await Alerts.shared.start() } }
        .onChange(of: Alerts.shared.opened, initial: true) { _, to in
            guard let to else { return }
            if to == "question" { store.yours = true; store.tab = .question } else { store.tab = .answer }
            Alerts.shared.opened = nil
        }
    }
}

struct Notice: View {
    var title: String
    var text: String
    var button: String
    var action: () -> Void

    var body: some View {
        ZStack {
            Backdrop(topic: .home)
            VStack(alignment: .leading, spacing: 14) {
                Heading(title)
                Text(text)
                Button(button, action: action).buttonStyle(GoStyle())
            }
            .card().padding(20)
        }
    }
}

struct ToastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let t = store.toast {
            Text(t).font(.subheadline.weight(.medium)).foregroundStyle(Color(uiColor: .systemBackground))
                .padding(.horizontal, 18).padding(.vertical, 13)
                .background(Color.ink, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 24).padding(.bottom, 70)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(t)
                .onAppear { AccessibilityNotification.Announcement(t).post() }
                .onTapGesture { store.toast = nil }
        }
    }
}
