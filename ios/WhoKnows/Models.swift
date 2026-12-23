import Foundation

enum Reaction: String, Codable, CaseIterable {
    case up, troll
    var label: String { self == .up ? "Thumbs up" : "Troll" }
}

struct Mini: Codable, Identifiable, Hashable {
    var id: String
    var username: String
    var name: String
    var place: String
}

struct Person: Codable, Identifiable, Hashable {
    enum Relation: String, Codable { case me, friend, incoming, outgoing, none }
    var id: String
    var username: String
    var name: String
    var place: String
    var bio: String
    var loves: [String]
    var relation: Relation?
    var up: Int?
    var troll: Int?
    var banned: Bool?
    var alertQuestions: Bool?
    var alertAnswers: Bool?
}

/// A question waiting for you. The server never says who asked.
struct Waiting: Codable, Identifiable, Hashable {
    var id: String
    var body: String
    var urgency: Int
    var topic: String
    var theme: String?
}

/// An answer you gave. `asker` arrives once they have read it.
struct Sent: Codable, Identifiable, Hashable {
    var id: String
    var question: String
    var questionId: String
    var topic: String
    var body: String
    var how: Int
    var read: Bool
    var reaction: Reaction?
    var asker: Mini?
}

struct Asked: Codable, Identifiable, Hashable {
    var id: String
    var body: String
    var urgency: Int
    var topic: String
    var sentTo: Int
    var answers: [Reply]
    var unread: Int { answers.filter { !$0.read }.count }
}

/// An answer you got. `body` arrives once you open it, `author` once you react.
struct Reply: Codable, Identifiable, Hashable {
    var id: String
    var read: Bool
    var reaction: Reaction?
    var body: String?
    var how: Int?
    var author: Mini?
}

struct Blocked: Codable, Identifiable, Hashable {
    var id: String
    var person: Mini?
}

let urgencyLabels = ["No rush", "This week", "Day or two"]
let howLabels = ["Did it myself", "Second-hand", "Best guess"]

extension Array where Element == String {
    func at(_ i: Int) -> String { indices.contains(i) ? self[i] : "" }
}
