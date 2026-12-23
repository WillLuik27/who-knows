import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Works out what a question is about, before it is sent. Everything here runs on the phone.
enum Suggest {
    struct About: Equatable {
        var topic = ""
        var theme = ""

        /// The same words the server uses in the notification.
        var notice: String {
            let t = Topic.named(topic), plain = topic.isEmpty ? "" : t.name.lowercased(), clean = theme.trimmingCharacters(in: .whitespacesAndNewlines)
            let what = clean.isEmpty || t.personal ? plain : clean
            return "Your friend asked a question" + (what.isEmpty ? "." : " about \(what).")
        }
    }

    /// Instant, from word lists.
    static func quick(_ text: String) -> About {
        let topic = Topic.guess(text)
        return About(topic: topic, theme: QuestionGroup.suggest(text, topic: topic))
    }

    /// Better, on iPhones with Apple Intelligence. Nil anywhere else, or when the model has no good answer.
    static func smart(_ text: String, known: [String]) async -> About? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            let topics = Topic.all.map { "\($0.id) (\($0.name))" }.joined(separator: ", ")
            let session = LanguageModelSession(instructions: """
                You label questions for an app. Reply with one line only, in the form: topic | theme
                topic is one of these ids: \(topics). Use none if nothing fits.
                theme is 1 to 3 words naming what the question is about, such as baking, job interviews, Lisbon. Lowercase unless it is a proper name.
                Never answer the question. Never put a person's name in the theme.
                """)
            let prompt = (known.isEmpty ? "" : "Reuse one of these themes if it fits: \(known.prefix(30).joined(separator: ", ")).\n") + "Question: \(text)"
            guard let line = try? await session.respond(to: prompt).content.split(separator: "\n").first else { return nil }
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .\"*`")) }
            guard parts.count == 2 else { return nil }
            let id = parts[0].lowercased(), topic = Topic.all.first { $0.id == id || $0.name.lowercased() == id }?.id ?? ""
            let theme = parts[1].count <= 30 && parts[1].split(separator: " ").count <= 4 && parts[1].lowercased() != "none" ? parts[1] : ""
            return topic.isEmpty && theme.isEmpty ? nil : About(topic: topic, theme: theme)
        }
        #endif
        return nil
    }
}
