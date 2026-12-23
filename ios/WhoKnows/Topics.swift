import SwiftUI

/// A topic sets the bubble a question lands in and the colors behind it.
struct Topic: Identifiable, Hashable {
    var id: String
    var name: String
    var symbol: String
    var tint: UInt32
    var sky: [UInt32]   // top, bottom
    var hills: [UInt32] // far, near
    var words: String

    static let home = Topic(id: "", name: "Anything else", symbol: "sparkles", tint: 0xF0803C, sky: [0x86DCDC, 0xFFF0C4], hills: [0x12A19B, 0x075763], words: "")
    static let all: [Topic] = [
        Topic(id: "travel", name: "Travel", symbol: "airplane", tint: 0xEF4A30, sky: [0xFFC689, 0xFFF0D2], hills: [0x1A9AA8, 0x0A4F6B],
              words: "trip travel flight hotel visit visiting vacation airport itinerary beach train abroad passport city tokyo japan lisbon portugal mexico paris london rome spain italy san juan puerto rico nyc brooklyn manhattan hostel airbnb"),
        Topic(id: "food", name: "Food", symbol: "fork.knife", tint: 0xFF7D1C, sky: [0xFFDF78, 0xFFF6D3], hills: [0xEE5A34, 0x8F2418],
              words: "food eat bake cake bread sourdough cookies oven dough dinner lunch breakfast brunch cook cooking recipe meal rice pasta grill bbq steak chicken coffee espresso latte kimchi pickles pizza taco tacos ramen sushi soup restaurant mofongo snack beer wine cocktail"),
        Topic(id: "sports", name: "Sports", symbol: "figure.run", tint: 0x4C9A2A, sky: [0xB5E4FB, 0xF1FBD9], hills: [0x3BB35D, 0x155C36],
              words: "run running marathon 10k 5k jog gym workout lift basketball nba hoops soccer football nfl fantasy goalkeeper tennis racket pickleball climb climbing bouldering ski skiing snowboard bike cycling swim yoga golf baseball hockey hike hiking"),
        Topic(id: "ent", name: "Entertainment", symbol: "music.note", tint: 0xE63C6C, sky: [0xFFB9C6, 0xFFE9DC], hills: [0xE63C6C, 0x84143F],
              words: "movie movies film cinema watch show series season episode netflix song songs concert guitar piano band gig album playlist spotify game games playstation switch xbox book books novel read reading author podcast"),
        Topic(id: "home", name: "Home", symbol: "house.fill", tint: 0xE08E0B, sky: [0xD3EBF0, 0xFDF5CF], hills: [0x63A357, 0x25533A],
              words: "home house apartment roommate rent landlord lease fix leak plumber drill wall toilet tap sink broken plant plants garden balcony lawn paint sofa couch room lamp clean cleaning stain laundry smell move moving movers boxes ikea furniture"),
        Topic(id: "tech", name: "Tech", symbol: "desktopcomputer", tint: 0x2860F5, sky: [0xB3D5FF, 0xEEF6FF], hills: [0x5790F0, 0x17357F],
              words: "phone iphone android laptop macbook computer wifi app apps photo photos camera pictures backup smart thermostat speaker doorbell code coding python programming website ai printer password charger bluetooth"),
        Topic(id: "pets", name: "Pets", symbol: "pawprint.fill", tint: 0x8A4C2B, sky: [0xFFDCAE, 0xFFF4E2], hills: [0xE8913F, 0x7D3D18],
              words: "pet pets dog dogs puppy leash cat cats kitten litter fish aquarium tank bird birds parrot budgie feeder vet hamster rabbit"),
        Topic(id: "work", name: "Work", symbol: "briefcase.fill", tint: 0xB98600, sky: [0xC4E8E2, 0xFBF7DC], hills: [0x2F958B, 0x0F4748],
              words: "work job jobs boss office manager interview resume recruiter client freelance invoice career quit salary raise promotion team meeting meetings coworker linkedin internship"),
        Topic(id: "health", name: "Health", symbol: "heart.text.square.fill", tint: 0x0E9384, sky: [0xBDEFE2, 0xF6FBE6], hills: [0x29B39B, 0x0C5B57],
              words: "health doctor dentist therapy therapist anxiety sleep insomnia pain headache rash skin acne sick cold flu medicine vitamin allergy allergies period birth stress weight snore snoring sweat body"),
        Topic(id: "relations", name: "Relationships", symbol: "heart.fill", tint: 0xD6336C, sky: [0xFFC9D6, 0xFFF0E6], hills: [0xD9577F, 0x6E1F47],
              words: "relationship girlfriend boyfriend partner wife husband date dating hinge tinder bumble breakup ex crush wedding marriage engaged ring kids baby parents mom dad inlaws friendship ghosted roommates"),
        Topic(id: "money", name: "Money", symbol: "dollarsign.circle.fill", tint: 0x2F9E44, sky: [0xCDEFC2, 0xFBF9DC], hills: [0x4CAF6A, 0x1B5438],
              words: "money budget tax taxes credit loan debt savings save invest investing stock stocks 401k ira mortgage insurance bank refund tip tipping venmo afford expensive"),
    ]

    /// Personal topics. Notifications name the topic only, never the theme.
    var personal: Bool { ["health", "relations", "money"].contains(id) }

    static func named(_ id: String) -> Topic { all.first { $0.id == id } ?? home }

    private static let lookup: [(String, Set<String>)] = all.map { ($0.id, Set($0.words.split(separator: " ").map(String.init))) }

    /// Picks a topic from the words in a question. Empty when nothing fits.
    static func guess(_ text: String) -> String {
        let words = Set(text.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let best = lookup.map { ($0.0, $0.1.intersection(words).count) }.max { $0.1 < $1.1 }
        guard let best, best.1 > 0 else { return "" }
        return best.0
    }
}
