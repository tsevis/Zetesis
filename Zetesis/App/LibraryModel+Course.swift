import Foundation

/// The papers of a topic as a course.
extension LibraryModel {
    /// Where one stands in the room of the papers: where the person went, or else in the first course there is.
    var studyPlace: PaperList.Place {
        let topics = paperTopics.map(\.name)
        switch study.place {
        case .topic(let name)? where !topics.contains(name): break
        case let place?: return place
        case nil: break
        }
        // A library's folders for what has just come in are no subject to study.
        let first = topics.first { !Topic.isUnsorted($0) && !$0.hasPrefix("_") && !course(of: $0).lessons.isEmpty }
        return (first ?? topics.first).map(PaperList.Place.topic) ?? .all
    }

    func course(of topic: String) -> Course {
        let papers = papers
        return study.course(of: topic, books: booksRevision) {
            Course(of: papersOf(topic), in: papers, plan: study.record.plan, thisYear: Calendar.current.component(.year, from: .now)) { id in
                Int(papers.entry(id)?.year ?? "")
            } keys: { id in
                ([id] + papers.copies(of: id)).compactMap { self.booksByID[$0]?.key }
            }
        }
    }

    /// The lesson that is read next, and how many of them were read.
    func nextLesson(of course: Course) -> Book? {
        course.next { id in booksByID[id].flatMap(tray) }.flatMap { booksByID[$0] }
    }

    func lessonsRead(of course: Course) -> Int {
        course.lessons.count { id in booksByID[id].flatMap(tray) == .done }
    }

    /// The part of its topic's course a paper is in; nil when the topic is no course.
    func part(of book: Book) -> Course.Part? {
        let course = course(of: book.topic)
        guard !course.lessons.isEmpty else { return nil }
        return course.part(of: standing(book, in: course) ?? book.id)
    }

    /// The person says where a paper belongs; nil leaves it to Zetesis.
    func place(_ book: Book, in part: Course.Part?) {
        let plan = study.record.plan.placing(book.key, in: part, copies: keysOfCopies(of: book))
        decide(study.record.planning(plan), named: String(localized: "Place in the Course"))
    }

    /// The paper changes places with the one before or after it in its part.
    func move(_ book: Book, by step: Int) {
        guard let (part, at) = position(of: book), let other = part.indices.contains(at + step) ? at + step : nil else { return }
        var moved = part
        moved.swapAt(at, other)
        let plan = study.record.plan.arranging(moved.compactMap { booksByID[$0]?.key })
        decide(study.record.planning(plan), named: String(localized: "Place in the Course"))
    }

    func canMove(_ book: Book, by step: Int) -> Bool {
        position(of: book).map { part, at in part.indices.contains(at + step) } ?? false
    }

    private func position(of book: Book) -> ([Int64], Int)? {
        let course = course(of: book.topic)
        guard let id = standing(book, in: course), let part = course.part(of: id), part != .further,
              let papers = course.papers[part], let at = papers.firstIndex(of: id) else { return nil }
        return (papers, at)
    }

    /// Of a paper's copies, the one the course names.
    private func standing(_ book: Book, in course: Course) -> Int64? {
        ([book.id] + papers.copies(of: book.id)).first { course.part(of: $0) != nil }
    }
}
