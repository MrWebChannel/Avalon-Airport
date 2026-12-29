// Map
// Does: Picks which quiz questions to ask, avoiding ones already used.
// Domain: QuizSpec, QuizQuestion
// Interactions: I-18

import Foundation

// Build 19: drawing quiz questions for an attempt. The traveler's Form gets FormQuestions (no answers);
// the answer key stays in the Engine's QuizSpec.

public extension QuizQuestion {
    /// The question as the traveler sees it: choices shuffled, no answer.
    var formQuestion: FormQuestion {
        FormQuestion(id: id, ask: ask, choices: choices.filter { !$0.isEmpty }.shuffled())
    }
}

public extension QuizSpec {
    /// Questions for the next attempt. "New questions" draws ones not asked yet and reshuffles once the bank
    /// runs out; "Reshuffle" asks the same questions in a different order.
    func draw(excluding used: Set<String> = [], previous: [String] = []) -> [QuizQuestion] {
        let usable = bank.filter { !$0.ask.trimmingCharacters(in: .whitespaces).isEmpty }
        let count = max(1, min(askCount, usable.count))
        if retry == .reshuffle, !previous.isEmpty {
            let same = previous.compactMap { id in usable.first { $0.id == id } }
            if same.count == count { return same.shuffled() }
        }
        let fresh = usable.filter { !used.contains($0.id) }
        let pool = fresh.count >= count ? fresh : usable
        return Array(pool.shuffled().prefix(count))
    }
}
