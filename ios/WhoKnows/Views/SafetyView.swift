import SwiftUI

/// Report and Block, on every question, answer and profile. Works while the name is still hidden.
struct SafetyMenu: View {
    var kind: String
    var target: String
    var name: String?
    var after: () -> Void
    @Environment(Store.self) private var store
    @State private var reporting = false
    @State private var blocking = false

    init(kind: String, target: String, name: String? = nil, after: @escaping () -> Void) {
        self.kind = kind; self.target = target; self.name = name; self.after = after
    }

    var body: some View {
        Menu {
            Button("Report", systemImage: "flag") { reporting = true }
            Button(name.map { "Block \($0)" } ?? "Block this person", systemImage: "hand.raised", role: .destructive) { blocking = true }
        } label: { Image(systemName: "ellipsis").font(.headline).frame(width: 36, height: 36).contentShape(Rectangle()) }
            .accessibilityLabel("Report or block")
            .sheet(isPresented: $reporting) { ReportSheet(kind: kind, target: target, name: name, after: after) }
            .confirmationDialog(name.map { "Block \($0)?" } ?? "Block whoever wrote this?", isPresented: $blocking, titleVisibility: .visible) {
                Button("Block", role: .destructive) { Task { if await store.act("block", ["kind": kind, "target": target], done: "Blocked.") { after() } } }
            } message: { Text("You won't see each other again.") }
            .onAppear {
                #if DEBUG
                if Mock.screen == "report" { reporting = true }
                #endif
            }
    }
}

struct ReportSheet: View {
    var kind: String
    var target: String
    var name: String?
    var after: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var note = ""
    @State private var block = false
    @State private var busy = false
    private let reasons = ["Bullying or harassment", "Hate speech", "Threats or violence", "Sexual content", "Private information", "Spam", "Something else"]

    var body: some View {
        NavigationStack {
            Form {
                Section("What's wrong?") {
                    ForEach(reasons, id: \.self) { r in
                        Button { reason = r } label: { HStack { Text(r); Spacer(); if reason == r { Image(systemName: "checkmark").fontWeight(.semibold) } } }
                            .foregroundStyle(Color.ink).accessibilityAddTraits(reason == r ? .isSelected : [])
                    }
                }
                Section { TextField("Add a note (optional)", text: $note, axis: .vertical).lineLimit(2...5) }
                Section { Toggle(name.map { "Block \($0) too" } ?? "Block this person too", isOn: $block) } footer: {
                    Text("We check within 24 hours. They won't know it was you.")
                }
            }
            .navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        busy = true
                        Task {
                            if await store.act("report", ["kind": kind, "target": target, "reason": reason, "note": note], done: "Thanks. We'll check.") {
                                if block { await store.act("block", ["kind": kind, "target": target]) }
                                dismiss(); after()
                            }
                            busy = false
                        }
                    }
                    .disabled(reason.isEmpty || busy)
                }
            }
        }
    }
}

struct RulesText: View {
    static let rules = [
        "Be kind. Jokes are fine, bullying isn't.",
        "No hate, threats or sexual content.",
        "No spam or private information.",
        "Every post is tied to your account.",
        "Threatening or abusive posts may be reported to the police.",
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.rules, id: \.self) { r in HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "checkmark").font(.footnote.weight(.bold)).accessibilityHidden(true); Text(r) } }
            Text("Zero tolerance. Break a rule and you're out.").font(.subheadline).foregroundStyle(Color.soft)
        }
    }
}
