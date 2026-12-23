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
            ("Places to eat", "fork.knife", "eat food restaurant dinner lunch breakfast coffee bar drink"),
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
            ("Watching sports", "sportscourt.fill", "watch fan nfl nba league fantasy offside team score playoff tournament"),
            ("Outdoor sports", "figure.hiking", "hike hiking climb climbing ski skiing snowboard bike cycling trail swim"),
            ("Playing sports", "tennisball.fill", "play playing basketball soccer tennis pickleball racket golf baseball hockey football hoop"),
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
            ("Pay", "dollarsign.circle.fill", "salary raise pay invoice rate negotiate bonus tax"),
            ("People at work", "person.3.fill", "boss manager coworker team meeting office email"),
            ("Going freelance", "briefcase.fill", "freelance client contract quit business"),
        ],
    ]
    private static let vague: Set<String> = ["thing", "way", "time", "day", "week", "year", "people", "person", "friend", "lot", "kind", "one", "something", "anything", "someone", "anyone", "idea", "question", "place", "part", "bit", "minute", "hour"]

    /// Named places first, then themes, then any noun two or more of the leftovers share.
    static func make(from all: [Waiting], topic: String) -> [QuestionGroup] {
        var order: [String] = [], found: [String: QuestionGroup] = [:]
        func themed(_ t: String) -> String {
            let name = t.prefix(1).uppercased() + t.dropFirst()
            return order.first { $0.lowercased() == name.lowercased() } ?? name
        }
        func put(_ name: String, _ symbol: String, _ id: String) {
            if found[name] == nil { found[name] = QuestionGroup(name: name, symbol: symbol, questions: []); order.append(name) }
            found[name]?.questions.append(id)
        }
        let themes = (Self.themes[topic] ?? []).map { ($0.name, $0.symbol, Set($0.words.split(separator: " ").map(String.init))) }
        var left: [(id: String, nouns: [String])] = []
        for q in all {
            // The theme picked when it was asked. Anything without one is sorted by its words below.
            if let t = q.theme, !t.isEmpty { put(themed(t), symbol(t, topic), q.id); continue }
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

    private static func symbol(_ theme: String, _ topic: String) -> String {
        if let known = themes[topic]?.first(where: { $0.name.lowercased() == theme.lowercased() }) { return known.symbol }
        return topic == "travel" && theme.first?.isUppercase == true ? "mappin.and.ellipse" : Topic.named(topic).symbol
    }

    /// A theme for one question, from its words: a place, or the closest theme we know. Empty when nothing fits.
    static func suggest(_ text: String, topic: String) -> String {
        if topic == "travel", let p = place(in: text) { return p }
        let w = words(in: text)
        let best = (themes[topic] ?? []).map { ($0.name, Set($0.words.split(separator: " ").map(String.init)).intersection(w).count) }.max { $0.1 < $1.1 }
        guard let best, best.1 > 0 else { return "" }
        return best.0.lowercased().replacingOccurrences(of: "tv", with: "TV")
    }

    private static func words(in text: String) -> Set<String> {
        let w = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return Set(w + w.filter { $0.count > 3 && $0.hasSuffix("s") }.map { String($0.dropLast()) })
    }

    private static let cities = ["new york", "nyc", "brooklyn", "los angeles", "san francisco", "chicago", "boston", "austin", "miami", "seattle", "nashville", "new orleans", "san juan", "puerto rico", "mexico city", "mexico", "montreal", "quebec", "toronto", "london", "paris", "rome", "italy", "barcelona", "madrid", "spain", "lisbon", "portugal", "berlin", "amsterdam", "dublin", "tokyo", "kyoto", "japan", "seoul", "bangkok", "thailand", "bali", "costa rica", "colombia", "hawaii"]
    private static let notPlaces: Set<String> = ["i'm", "i'd", "i've", "i'll", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "christmas", "thanksgiving", "airbnb", "uber", "lyft", "google", "tsa", "amtrak", "english", "american"]
    private static let common = Set("""
        about after again always another around away back because been before being best better between both came cheap cheaper come could does doing done down each early easy else enough even ever every everyone expensive feel find from getting give goes going good hard have having hate here into just keep know last late least less like long look looking love made make makes making many maybe mean more most much must need never next nice normal okay only other over peel people please pretty probably really right same should some someone something stop still stopped such take taking tell than that their them then there these they thing think this those tired time today tomorrow under until used using very want wants weird well went were what when where which while will with without work worth would wrong your yours
        """.split { $0.isWhitespace }.map(String.init))

    /// Apple's place recognition first. It isn't on every device, so capital letters and well-known cities back it up.
    private static func place(in text: String) -> String? {
        let t = NLTagger(tagSchemes: [.nameType])
        t.string = text
        var hit: String?
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, r in
            if tag == .placeName { hit = String(text[r]); return false }
            return true
        }
        if let hit { return hit }
        let padded = " " + text.lowercased().map { $0.isLetter ? String($0) : " " }.joined() + " "
        if let c = cities.first(where: { padded.contains(" " + $0 + " ") }) { return c == "nyc" ? "New York" : c.capitalized }
        // Capitalized words after the first one: "enough for Craftsbury", "around San Miguel".
        var run: [String] = []
        for w in text.replacingOccurrences(of: "\u{2019}", with: "'").split(whereSeparator: \.isWhitespace).dropFirst() {
            let word = w.trimmingCharacters(in: .punctuationCharacters)
            if word.count > 2, word.first?.isUppercase == true, !notPlaces.contains(word.lowercased()) {
                run.append(word)
                if w.last?.isPunctuation == true { break }
            } else if !run.isEmpty { break }
        }
        return run.isEmpty ? nil : run.joined(separator: " ")
    }

    /// What a question is about: its nouns, or its less common words where the phone can't tell nouns apart.
    private static func nouns(in text: String) -> [String] {
        let t = NLTagger(tagSchemes: [.lexicalClass])
        t.string = text
        var out: [String] = []
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitPunctuation, .omitWhitespace]) { tag, r in
            if tag == .noun { out.append(text[r].lowercased()) }
            return true
        }
        if out.isEmpty { out = text.lowercased().split { !$0.isLetter }.map(String.init) }
        return out.filter { $0.count > 3 }.map { $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : $0 }
            .filter { !vague.contains($0) && !common.contains($0) && !common.contains($0 + "s") }
    }
}
