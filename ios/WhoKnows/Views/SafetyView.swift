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
            } message: { Text("You'll stop being friends and won't see anything from each other. You can undo this in your profile.") }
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
                Section("What's wrong with it?") {
                    ForEach(reasons, id: \.self) { r in
                        Button { reason = r } label: { HStack { Text(r); Spacer(); if reason == r { Image(systemName: "checkmark").fontWeight(.semibold) } } }
                            .foregroundStyle(Color.ink).accessibilityAddTraits(reason == r ? .isSelected : [])
                    }
                }
                Section { TextField("Anything we should know (optional)", text: $note, axis: .vertical).lineLimit(2...5) }
                Section { Toggle(name.map { "Block \($0) too" } ?? "Block this person too", isOn: $block) } footer: {
                    Text("We review reports within 24 hours and remove content and people that break the rules. They won't be told who reported them.")
                }
            }
            .navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        busy = true
                        Task {
                            if await store.act("report", ["kind": kind, "target": target, "reason": reason, "note": note], done: "Thanks. We'll look at it.") {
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
        "Be kind. A joke answer is fine, bullying isn't.",
        "No hate, threats, sexual content, or anyone's private information.",
        "No spam, and nothing illegal.",
        "Names are hidden for a moment, not forever. Every question and answer is tied to an account.",
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.rules, id: \.self) { r in HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "checkmark").font(.footnote.weight(.bold)).accessibilityHidden(true); Text(r) } }
            Text("There's no tolerance for abuse. We review reports within 24 hours, remove what breaks the rules, and suspend the people who post it.").font(.subheadline).foregroundStyle(Color.soft)
        }
    }
}
