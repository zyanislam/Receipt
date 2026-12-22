import Foundation

/// Friends sorted by what's between you, so the list needs only a name and an amount on each row.
struct PeopleSections {
    struct Row: Identifiable {
        let person: Person
        /// Always shown as a plain amount; the section says which way it goes.
        let amount: Amounts
        var id: UUID { person.id }
    }

    private(set) var owesYou: [Row] = []
    private(set) var youOwe: [Row] = []
    private(set) var square: [Person] = []

    /// Someone who owes you in one currency and is owed in another is listed under both.
    init(friends: [Person], balance: (Person) -> Amounts) {
        for person in friends {
            let amounts = balance(person)
            let theirs = amounts.positive, mine = amounts.negated.positive
            if !theirs.isZero { owesYou.append(Row(person: person, amount: theirs)) }
            if !mine.isZero { youOwe.append(Row(person: person, amount: mine)) }
            if theirs.isZero && mine.isZero { square.append(person) }
        }
    }
}
