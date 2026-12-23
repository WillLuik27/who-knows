import Foundation
import NaturalLanguage

/// The second level of bubbles. Nothing here is a fixed menu: groups are made from the questions waiting right now,
/// and the one with the most questions comes first.
struct QuestionGroup: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var symbol: String
    var questions: [String] // ids

    private typealias Theme = (name: String, symbol: String, words: String)

    private static let themes: [String: [Theme]] = [
        "travel": [
            ("Getting there", "airplane.departure", "flight fly airport jfk lga newark train bus drive driving car ferry taxi uber layover route bag bags luggage"),
            ("Where to stay", "bed.double.fill", "hotel hostel airbnb stay staying neighborhood neighbourhood area room"),
            ("Eating there", "fork.knife", "eat food restaurant dinner lunch breakfast coffee bar drink"),
            ("Things to do", "ticket.fill", "museum beach hike tour day itinerary see visit visiting swim show"),
        ],
        "food": [
            ("Baking", "birthday.cake.fill", "bake baking cake bread sourdough cookie dough oven pie flour yeast"),
            ("Coffee and drinks", "cup.and.saucer.fill", "coffee espresso latte grinder tea beer wine cocktail drink machine brew"),
            ("Eating out", "wineglass.fill", "restaurant order menu tip reservation takeout place spot"),
            ("Cooking", "frying.pan.fill", "cook cooking recipe meal dinner lunch breakfast rice pasta soup grill bbq steak chicken pan sauce salt spice kimchi pickle"),
        ],
        "sports": [
            ("Running", "figure.run", "run running marathon mile 5k 10k jog pace shoe"),
            ("Gym", "dumbbell.fill", "gym workout lift lifting weight squat bench stretch yoga"),
            ("Watching", "sportscourt.fill", "watch fan nfl nba league fantasy offside team score playoff tournament"),
            ("Outdoors", "figure.hiking", "hike hiking climb climbing ski skiing snowboard bike cycling trail swim"),
            ("Playing", "tennisball.fill", "play playing basketball soccer tennis pickleball racket golf baseball hockey football hoop"),
        ],
        "ent": [
            ("Movies and TV", "tv.fill", "movie film cinema show series season episode netflix tv watch documentary"),
            ("Music", "music.note", "song music concert guitar piano band gig album playlist spotify sing instrument"),
            ("Books", "book.fill", "book novel read reading author chapter library"),
            ("Games", "gamecontroller.fill", "game playstation switch xbox board console"),
        ],
        "home": [
            ("Fixing things", "wrench.and.screwdriver.fill", "fix repair leak plumber drill wall toilet tap sink broken patch hole heater squeak"),
            ("Moving and renting", "shippingbox.fill", "move moving mover box roommate rent landlord lease apartment deposit neighbor"),
            ("Plants", "leaf.fill", "plant garden balcony lawn seed soil water tomato"),
            ("Cleaning", "bubbles.and.sparkles.fill", "clean cleaning stain laundry smell mold dust wash"),
            ("Decorating", "paintbrush.fill", "paint sofa couch room lamp ikea furniture rug shelf"),
        ],
        "tech": [
            ("Phones", "iphone", "phone iphone android app apps battery text"),
            ("Computers", "laptopcomputer", "laptop macbook computer wifi password printer backup keyboard monitor"),
            ("Photos", "camera.fill", "photo camera picture video"),
            ("Coding", "chevron.left.forwardslash.chevron.right", "code coding python programming website ai developer"),
            ("Smart home", "lightbulb.fill", "smart thermostat speaker doorbell light lock"),
        ],
        "pets": [
            ("Dogs", "dog.fill", "dog puppy leash bark walk"), ("Cats", "cat.fill", "cat kitten litter"),
            ("Fish", "fish.fill", "fish aquarium tank"), ("Birds", "bird.fill", "bird parrot budgie feeder squirrel"),
        ],
        "work": [
            ("Finding a job", "doc.text.fill", "interview resume recruiter linkedin internship apply application offer hire job"),
            ("Money", "dollarsign.circle.fill", "salary raise pay invoice rate negotiate bonus tax"),
            ("People at work", "person.3.fill", "boss manager coworker team meeting office email"),
            ("Going freelance", "briefcase.fill", "freelance client contract quit business"),
        ],
    ]
    private static let vague: Set<String> = ["thing", "way", "time", "day", "week", "year", "people", "person", "friend", "lot", "kind", "one", "something", "anything", "someone", "anyone", "idea", "question", "place", "part", "bit", "minute", "hour"]

    /// Named places first, then themes, then any noun two or more of the leftovers share.
    static func make(from all: [Waiting], topic: String) -> [QuestionGroup] {
        var order: [String] = [], found: [String: QuestionGroup] = [:]
        func put(_ name: String, _ symbol: String, _ id: String) {
            if found[name] == nil { found[name] = QuestionGroup(name: name, symbol: symbol, questions: []); order.append(name) }
            found[name]?.questions.append(id)
        }
        let themes = (Self.themes[topic] ?? []).map { ($0.name, $0.symbol, Set($0.words.split(separator: " ").map(String.init))) }
        var left: [(id: String, nouns: [String])] = []
        for q in all {
            if topic == "travel", let p = place(in: q.body) { put(p, "mappin.and.ellipse", q.id); continue }
            let words = words(in: q.body)
            let best = themes.map { ($0.0, $0.1, $0.2.intersection(words).count) }.reduce(nil as (String, String, Int)?) { $1.2 > ($0?.2 ?? 0) ? $1 : $0 }
            if let best { put(best.0, best.1, q.id) } else { left.append((q.id, nouns(in: q.body))) }
        }
        while let top = Dictionary(grouping: left.flatMap { Set($0.nouns) }, by: { $0 }).filter({ $0.value.count > 1 }).min(by: { ($1.value.count, $0.key) < ($0.value.count, $1.key) })?.key {
            left.removeAll { if $0.nouns.contains(top) { put(top.capitalized, "text.bubble.fill", $0.id); return true } else { return false } }
        }
        let rest = left.map(\.id)
        let sorted = order.compactMap { found[$0] }.enumerated()
            .sorted { ($1.element.questions.count, $0.offset) < ($0.element.questions.count, $1.offset) }.map(\.element)
        return rest.isEmpty ? sorted : sorted + [QuestionGroup(name: sorted.isEmpty ? "Everything" : "Everything else", symbol: "sparkles", questions: rest)]
    }

    private static func words(in text: String) -> Set<String> {
        let w = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return Set(w + w.filter { $0.count > 3 && $0.hasSuffix("s") }.map { String($0.dropLast()) })
    }

    private static func place(in text: String) -> String? {
        let t = NLTagger(tagSchemes: [.nameType])
        t.string = text
        t.setLanguage(.english, range: text.startIndex..<text.endIndex)
        var hit: String?
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, r in
            if tag == .placeName { hit = String(text[r]); return false }
            return true
        }
        return hit
    }

    private static func nouns(in text: String) -> [String] {
        let t = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        t.string = text
        t.setLanguage(.english, range: text.startIndex..<text.endIndex)
        var out: [String] = []
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitPunctuation, .omitWhitespace]) { tag, r in
            if tag == .noun {
                let w = (t.tag(at: r.lowerBound, unit: .word, scheme: .lemma).0?.rawValue ?? String(text[r])).lowercased()
                if w.count > 2, !vague.contains(w) { out.append(w) }
            }
            return true
        }
        return out
    }
}
