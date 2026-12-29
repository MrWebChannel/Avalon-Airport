// Map
// Does: Grades a quiz. The answer key stays with the Engine.
// Domain: QuizSpec
// Interactions: I-18

import Foundation
import Model

/// Build 19: grades a quiz attempt against the Engine's answer key. The Passport never sees the key.
public enum QuizGrader {
    /// The score, and whether it passed.
    public struct Result: Hashable, Sendable {
        public var correct: Int
        public var asked: Int
        public var passMark: Int
        public var passed: Bool { correct >= passMark }
    }

    /// Compares the answers with the key.
    /// Interaction I-18: Grade a quiz.
    public static func grade(_ spec: QuizSpec, questions: [FormQuestion], answers: [String: String]) -> Result {
        var correct = 0
        for q in questions {
            guard let key = spec.bank.first(where: { $0.id == q.id }), key.choices.indices.contains(key.correct) else { continue }
            if answers[q.id] == key.choices[key.correct] { correct += 1 }
        }
        return Result(correct: correct, asked: questions.count, passMark: min(spec.passCount, max(questions.count, 1)))
    }
}
