#if DEBUG
import Foundation

/// Sample data for looking at screens without a server: run with the argument -mock, and -screen <name>.
/// Left out of the builds testers get.
@MainActor
enum Mock {
    static let on = ProcessInfo.processInfo.arguments.contains("-mock")
    static let screen = value("-screen")
    static let tab = value("-tab")
    /// With -screen welcome or setup, you start with no account and make one.
    private static let fresh = screen == "welcome" || screen == "setup"
    private static var made: (name: String, username: String)?

    private static func value(_ flag: String) -> String {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: flag), i + 1 < a.count else { return "" }
        return a[i + 1]
    }

    static func reply(_ name: String, _ args: [String: Any]) -> Data {
        let mini = { (i: String, n: String, p: String) in #"{"id":"\#(i)","username":"\#(n.lowercased())","name":"\#(n)","place":"\#(p)"}"# }
        let person = { (i: String, n: String, p: String, r: String, up: String, tr: String) in
            #"{"id":"\#(i)","username":"\#(n.lowercased())","name":"\#(n)","place":"\#(p)","bio":"Bakes on Sundays","loves":["Food","Lisbon"],"relation":"\#(r)","up":\#(up),"troll":\#(tr)}"#
        }
        let json: String
        if name == "save_profile", let n = args["name"] as? String, let u = args["username"] as? String { made = (n, u.lowercased()) }
        if fresh, name.hasPrefix("my_") { return Data("[]".utf8) } // a new account has nothing yet
        switch name {
        case "me":
            if fresh { return Data((made.map { #"{"id":"me","username":"\#($0.username)","name":"\#($0.name)","place":"","bio":"","loves":[],"relation":"me","up":0,"troll":0,"banned":false}"# } ?? "null").utf8) }
            json = #"{"id":"me","username":"sample","name":"Sample","place":"New York","bio":"","loves":["Food","Craftsbury"],"relation":"me","up":12,"troll":4,"banned":false}"#
        case "feed":
            let q: [(String, String)] = [("travel", "Is one day enough for Lisbon?"), ("travel", "Which part of Lisbon should I avoid staying in?"), ("travel", "What's overrated in Tokyo?"), ("travel", "Best way to the airport with two bags?"), ("travel", "Are hostels weird after 30?"), ("travel", "Do you ever get tired of vacation?"),
                                         ("food", "Is a better grinder really worth it over a better machine?"), ("food", "Is it cheating to use a bread machine for sourdough?"), ("food", "Can I bake a cake two days early?"), ("food", "How do I stop rice sticking to the pan?"), ("food", "Do you peel mushrooms?"), ("food", "Are expensive mushrooms better?"),
                                         ("sports", "Does everyone hate the first mile?"), ("ent", "What movie works for three generations?"), ("home", "How do you patch a doorknob hole?"), ("tech", "Does closing apps do anything?")]
            json = "[" + q.enumerated().map { #"{"id":"f\#($0.offset)","body":"\#($0.element.1)","topic":"\#($0.element.0)","theme":"\#($0.offset == 0 ? "Lisbon" : "")"}"# }.joined(separator: ",") + "]"
        case "my_answers":
            json = #"[{"id":"a1","question":"Can I bake a cake two days early?","question_id":"x1","topic":"food","theme":"baking","body":"Yes, wrap it well.","how":0,"read":true,"reaction":"up","asker":\#(mini("p1", "Maya", "Chicago"))},{"id":"a2","question":"What size tank is easiest?","question_id":"x2","topic":"pets","body":"Bigger than you think.","how":2,"read":false,"reaction":null,"asker":null}]"#
        case "my_questions":
            json = #"[{"id":"q1","body":"Where should I eat in San Juan?","topic":"travel","open":true,"answers":[{"id":"r1","read":true,"reaction":"troll","body":"The airport. Never leave the airport.","how":2,"author":\#(mini("p2", "Leo", "Austin"))},{"id":"r2","read":true,"reaction":null,"body":"Mofongo with shrimp. Go somewhere loud and plain.","how":0,"author":null},{"id":"r3","read":false,"reaction":null,"body":null,"how":null,"author":null}]},{"id":"q2","body":"Is soup weird at a picnic?","topic":"food","open":true,"answers":[]}]"#
        case "my_people":
            json = "[" + [person("p1", "Maya", "Chicago", "friend", "34", "3"), person("p2", "Leo", "Austin", "friend", "19", "41"), person("p3", "Ruth", "Boston", "friend", "24", "2"), person("p4", "Kofi", "Seattle", "friend", "35", "5"), person("p5", "Nia", "Denver", "incoming", "null", "null")].joined(separator: ",") + "]"
        case "search_people": json = "[" + person("p9", "Omar", "Chicago", "none", "null", "null") + "]"
        case "my_blocks": json = #"[{"id":"b1","person":null}]"#
        default: json = "null"
        }
        return Data(json.utf8)
    }
}
#endif
