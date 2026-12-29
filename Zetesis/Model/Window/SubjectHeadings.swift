import Accelerate
import Foundation

/// The headings librarians file books under, for knowing what a topic is by its name, in any language, and whether a
/// book is about it. A topic of a few books cannot outvote the large ones round it; its heading speaks for it.
/// How this was measured: documents/shop-window.md.
struct SubjectHeadings: Sendable {
    static let all: [String] = list("""
        architecture, architectural drawing, landscape architecture, interior design, urban planning, gardens, furniture, industrial
        design, product design, engineering, civil engineering, mechanical engineering, electrical engineering, electronics, graphic
        design, graphic arts, commercial art, advertising, branding, logos, posters, typography, type design, lettering,
        calligraphy, alphabets, writing, printing, bookbinding, books, illustration, comics, caricature, children's literature,
        textile design, textile fabrics, weaving, embroidery, needlework, lace, knitting, quilting, tapestry, carpets, costume,
        fashion, clothing, dyes and dyeing, basketry, mosaics, ceramics, pottery, glass, stained glass, tiles, metalwork, jewelry,
        woodwork, leatherwork, paper, origami, handicraft, decorative arts, ornament, decoration and ornament, pattern, symmetry,
        geometry, mathematics, algebra, topology, number theory, probability, statistics, logic, fractals, tessellations,
        algorithms, computer science, computer architecture, software engineering, computer graphics, computer art, digital art, computer programming, artificial intelligence,
        machine learning, robotics, image processing, computer vision, human-computer interaction, user interfaces, web design,
        information visualization, cartography, maps, software, internet, video games, photography, photomontage, collage, motion
        pictures, film direction, animation, television, theater, dance, music, musical instruments, opera, art, art history, art
        theory, aesthetics, painting, watercolor, drawing, sculpture, engraving, woodcuts, prints, modern art, abstract art,
        surrealism, contemporary art, installation art, folk art, islamic art, byzantine art, medieval art, renaissance art, baroque
        art, greek art, roman art, egyptian art, asian art, chinese art, japanese art, indian art, african art, pre-columbian art,
        christian art, icons, artists, color, color theory, visual perception, optical illusions, design, design education, design
        theory, creativity, symbols, signs and symbols, semiotics, heraldry, emblems, archaeology, classical antiquities, ancient
        history, history, greek history, roman history, byzantine history, medieval history, modern history, world war, military
        history, mythology, folklore, anthropology, sociology, psychology, psychoanalysis, education, teaching, philosophy, ethics,
        religion, christianity, islam, judaism, buddhism, theology, magic, astrology, politics, political science, law, economics,
        business, management, marketing, entrepreneurship, finance, accounting, computer industry, literature, poetry, novels, short
        stories, drama, literary criticism, linguistics, language, greek language, greek literature, latin literature, dictionaries,
        grammar, journalism, rhetoric, biography, autobiography, letters, travel, geography, atlases, physics, quantum mechanics,
        relativity, astronomy, space exploration, chemistry, biology, evolution, genetics, botany, plants, flowers, trees, zoology,
        animals, birds, insects, fishes, geology, minerals, shells, oceanography, ecology, environment, climate, natural history,
        patterns in nature, agriculture, gardening, food, cooking, wine, medicine, anatomy, nursing, nutrition, health, psychiatry,
        neuroscience, sports, chess, games, puzzles, toys, hobbies, model making, automobiles, aeronautics, ships, railroads,
        museums, library science, collecting, antiques, coins, postage stamps, clocks and watches, optics, light, sound, acoustics,
        materials, nanotechnology, 3d printing, manufacturing, packaging, optimization, operations research
        """)
    /// Known, so that a topic's "Design" is not taken for "web design", but too wide to ask a catalogue about.
    static let broad = Set(list("""
        animals, art, artists, biography, books, business, collecting, design, education, food, health, history, hobbies, icons,
        internet, language, letters, light, magic, management, materials, modern art, modern history, software, sound, teaching,
        writing
        """))

    /// The Dewey numbers that librarians give the books of a heading, for those that Open Library has enough of under
    /// them. They hold where subjects are in other words. Checked against its answers: documents/shop-window.md.
    static let dewey: [String: [String]] = [
        "human-computer interaction": ["005.437", "004.019"], "user interfaces": ["005.437"], "computer graphics": ["006.6"],
        "artificial intelligence": ["006.3"], "machine learning": ["006.31"], "computer vision": ["006.37"],
        "information visualization": ["001.4226"], "visual perception": ["152.14"], "optical illusions": ["152.148"],
        "typography": ["686.22"], "bookbinding": ["686.3"], "calligraphy": ["745.61"], "lettering": ["745.61"],
        "graphic design": ["741.6"], "posters": ["741.674"], "illustration": ["741.64"], "color theory": ["701.85"],
        "industrial design": ["745.2"], "product design": ["745.2"], "architecture": ["720"], "landscape architecture": ["712"],
        "urban planning": ["711"], "interior design": ["747"], "furniture": ["749"], "photography": ["770"],
        "textile fabrics": ["677"], "weaving": ["746.14"], "embroidery": ["746.44"], "lace": ["746.22"], "knitting": ["746.43"],
        "tapestry": ["746.3"], "mosaics": ["738.5"], "ceramics": ["738"], "stained glass": ["748.5"], "jewelry": ["739.27"],
        "origami": ["736.982"], "archaeology": ["930.1"],
    ]

    /// So near a heading that it is its name, or near enough and well ahead of the next one.
    private static let sure: Float = 0.79, likely: Float = 0.76, lead: Float = 0.08
    static let mostNames = 3
    /// Headings that librarians use one for the other.
    private static let also = ["product design": "industrial design", "industrial design": "product design", "color": "color theory",
                               "pattern": "decoration and ornament"]
    /// Words that give a heading's own word another sense in a subject: "Pattern recognition systems" is not about
    /// patterns, nor "Computer architecture" about buildings. Read from Open Library's subjects: documents/shop-window.md.
    private static let otherSenses: [String: Set<String>] = [
        "pattern": plain("recognition perception computer software design dressmaking tailoring making formation settlement"),
        "architecture": plain("computer software network system"),
        "mosaics": plain("virus viruses"),
    ]
    /// So many of a book's subjects have the heading's words, or such a share of them.
    private static let leastSubjects = 3.0, leastShare = 1.0 / 3
    /// Of all the headings, the one asked about is the book's nearest; or among the first, where most of its subjects say so.
    private static let near = 3, mostSubjects = 0.5

    /// The vectors of `all`, in its order.
    let vectors: [[Float]]

    static func isKnown(_ word: String) -> Bool { all.contains(word.lowercased()) && !broad.contains(word.lowercased()) }

    /// What of a topic's name to compare: each of the things it names, and all of it.
    static func parts(of topic: String) -> [String] {
        let name = topic.lowercased().trimmingCharacters(in: .decimalDigits.union(.whitespaces).union(.punctuationCharacters))
        let parts = name.replacing(/\s(?:and|und|et|και|y|e|en)\s/, with: "&").split { ",&/·+;".contains($0) }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.count > 1 ? parts + [name] : parts
    }

    /// The headings that say what a topic is, from the vectors of the parts of its name.
    func naming(_ parts: [[Float]]) -> [String] {
        let named = parts.compactMap { part -> (heading: String, score: Float)? in
            let ranked = ranked(part)
            guard let best = ranked.first, best.score >= Self.sure || (best.score >= Self.likely && best.score - ranked[1].score >= Self.lead),
                  !Self.broad.contains(best.heading) else { return nil }
            return best
        }
        var kept: [String] = []
        for heading in named.map(\.heading) + named.compactMap({ Self.also[$0.heading] }) where !kept.contains(heading) { kept.append(heading) }
        return Array(kept.prefix(Self.mostNames))
    }

    /// Whether a book is about the heading: librarians file it there, by subject or by number, and what the whole of its
    /// words means agrees.
    func isAbout(_ heading: String, subjects: [String], numbers: [String] = [], vector: [Float]) -> Bool {
        guard Self.isFiled(under: heading, subjects, numbers: numbers),
              let place = ranked(vector).firstIndex(where: { $0.heading == heading }) else { return false }
        let isSure = Self.isNumbered(under: heading, numbers) || Self.count(of: heading, in: subjects) >= Self.mostSubjects * Double(subjects.count)
        return place == 0 || (place < Self.near && isSure)
    }

    static func isFiled(under heading: String, _ subjects: [String], numbers: [String] = []) -> Bool {
        if isNumbered(under: heading, numbers) { return true }
        let count = count(of: heading, in: subjects)
        return count > 0 && (count >= leastSubjects || count >= leastShare * Double(subjects.count))
    }

    private static func isNumbered(under heading: String, _ numbers: [String]) -> Bool {
        dewey[heading, default: []].contains { own in numbers.contains { $0.hasPrefix(own) } }
    }

    private static func count(of heading: String, in subjects: [String]) -> Double {
        let wanted = plain(heading), others = otherSenses[heading, default: []]
        return Double(subjects.count { subject in
            let words = plain(subject)
            return wanted.isSubset(of: words) && others.isDisjoint(with: words)
        })
    }

    /// Also short words, which `TopicWords` leaves out: "art".
    private static func plain(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter }.map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0) })
    }

    private func ranked(_ vector: [Float]) -> [(heading: String, score: Float)] {
        zip(Self.all, vectors).map { ($0, Self.likeness($1, vector)) }.sorted { $0.score > $1.score }
    }

    static func likeness(_ one: [Float], _ other: [Float]) -> Float {
        guard one.count == other.count else { return 0 }
        let size = (vDSP.sumOfSquares(one) * vDSP.sumOfSquares(other)).squareRoot()
        return size > 0 ? vDSP.dot(one, other) / size : 0
    }

    private static func list(_ text: String) -> [String] {
        text.replacing("\n", with: " ").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
