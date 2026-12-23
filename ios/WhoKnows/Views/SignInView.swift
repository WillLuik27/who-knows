import AuthenticationServices
import CryptoKit
import SwiftUI

struct SignInView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var nonce = ""
    @State private var email = false
    @State private var busy = false

    var body: some View {
        ZStack {
            Backdrop(topic: .home)
            VStack(alignment: .leading, spacing: 18) {
                Spacer()
                Text("Who Knows").font(.system(size: 48, weight: .semibold, design: .rounded)).accessibilityAddTraits(.isHeader)
                Text("Ask your friends the thing you'd feel silly asking out loud. They answer first, then find out it was you.").font(.title3)
                Spacer()
                VStack(spacing: 14) {
                    SignInWithAppleButton(.continue) { r in
                        nonce = Nonce.make()
                        r.requestedScopes = [.fullName]
                        r.nonce = Nonce.hash(nonce)
                    } onCompletion: { finish($0) }
                        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black).frame(height: 54).clipShape(Capsule()).disabled(busy)
                    Button("Sign in with email") { email = true }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    if let u = URL(string: Config.privacyURL) { Link("Privacy policy", destination: u).font(.footnote).underline() }
                }
                .frame(maxWidth: .infinity).card()
            }
            .padding(20).foregroundStyle(Color.ink)
        }
        .sheet(isPresented: $email) { EmailSignIn() }
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let e):
            if (e as? ASAuthorizationError)?.code != .canceled { store.say("Apple sign-in didn't work. Try again.") }
        case .success(let auth):
            guard let c = auth.credential as? ASAuthorizationAppleIDCredential, let d = c.identityToken, let token = String(data: d, encoding: .utf8) else { store.say("Apple sign-in didn't work. Try again."); return }
            store.suggestedName = c.fullName?.givenName ?? ""
            busy = true
            Task {
                do { try await API.shared.signInWithApple(idToken: token, nonce: nonce); await store.load() } catch { store.say(error.localizedDescription) }
                busy = false
            }
        }
    }
}

/// For accounts we create, such as the one App Review uses. New people sign up with Apple.
struct EmailSignIn: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                } footer: { Text(error.isEmpty ? "Only for accounts we've set up for you. Everyone else can continue with Apple." : error) }
                Button("Sign in") {
                    busy = true; error = ""
                    Task {
                        do { try await API.shared.signIn(email: email, password: password); dismiss(); await store.load() } catch { self.error = error.localizedDescription }
                        busy = false
                    }
                }
                .disabled(busy || email.isEmpty || password.isEmpty)
            }
            .navigationTitle("Sign in with email").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

enum Nonce {
    static func make() -> String {
        let set = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
        return String((0..<32).map { _ in set.randomElement()! }) // the system generator is cryptographically secure
    }
    static func hash(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
}

/// First run: a name, a username, and the rules.
struct SetupView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var username = ""
    @State private var place = ""
    @State private var agreed = false
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Heading("Set up your profile")
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Your name", text: $name).textContentType(.givenName).fieldStyle()
                    TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                    TextField("Where you live (optional)", text: $place).fieldStyle()
                    Text("Friends find you by any of these. A city is plenty.").font(.subheadline).foregroundStyle(Color.soft)
                }
                .card()
                VStack(alignment: .leading, spacing: 14) {
                    Title("Community rules")
                    RulesText()
                    Divider()
                    Toggle("I'm 13 or older and I agree to these rules", isOn: $agreed).font(.body.weight(.semibold))
                    if let u = URL(string: Config.privacyURL) { Link("Read the privacy policy", destination: u).font(.subheadline).underline() }
                }
                .card()
                Button("Get started") {
                    busy = true
                    Task {
                        do {
                            try await API.shared.run("save_profile", ["username": username, "name": name, "place": place, "agreed": agreed])
                            await store.load()
                        } catch { store.say(error.localizedDescription) }
                        busy = false
                    }
                }
                .buttonStyle(GoStyle()).disabled(busy || !agreed || name.isEmpty || username.count < 3)
                Button("Sign out") { store.signOut() }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .screen()
        .onAppear { if name.isEmpty { name = store.suggestedName } }
    }
}

/// Asks Apple for a fresh code, so the sign-in link can be removed when an account is deleted.
@MainActor
final class AppleCode: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var done: CheckedContinuation<String?, Error>?

    func ask() async throws -> String? {
        try await withCheckedThrowingContinuation { c in
            done = c
            let controller = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization a: ASAuthorization) {
        let code = (a.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        done?.resume(returning: code); done = nil
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) { done?.resume(throwing: error); done = nil }
}
