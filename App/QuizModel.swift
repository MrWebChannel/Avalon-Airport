// Map
// Does: Quizzes on live journeys: checks answers, holds the leg after too many fails, and lets the pilot reset.
// Domain: QuizSpec, PassportForm
// Interactions: I-18

import Foundation
import Model
import Engine
import Passport

// Build 19: graded quizzes in live journeys. The answer key lives in the Engine's rules; the Passport only
// records attempts. A fail blocks the step; after the set number of fails the pilot is notified (the leg
// waits on its airline, so it shows on Orbit's middle ring) and can reset attempts, edit the quiz, or ask
// the Captain to grant "mark passed".

extension AppModel {
    private func tower(for form: PassportForm) -> FlightTower? {
        towers.first { $0.journey.id == form.ref?.journeyId }
    }

    /// The quiz behind a Form, with its answer key, from the Engine's rules.
    func quizSpec(for form: PassportForm) -> QuizSpec? {
        tower(for: form)?.runner.descriptor(form.engineId)?.passport?.form(form.ruleId)?.quiz
    }

    /// Grades an attempt. Returns the result so the Form can say how it went.
    /// Interaction I-18: Grade a quiz.
    @discardableResult
    func checkQuiz(_ formId: String, answers: [String: String]) -> QuizGrader.Result? {
        guard let form = passport.form(formId), let spec = quizSpec(for: form) else { return nil }
        let asked = form.questions ?? []
        let result = QuizGrader.grade(spec, questions: asked, answers: answers)
        var used = Set(form.quizUsedIds ?? [])
        asked.forEach { used.insert($0.id) }
        if result.passed {
            passport.recordQuiz(formId: formId, questions: nil, usedIds: Array(used), attempts: (form.quizAttempts ?? 0) + 1,
                                locked: false, passed: true)
        } else {
            let attempts = (form.quizAttempts ?? 0) + 1
            let locked = attempts >= spec.notifyAfterFails
            let next = locked ? nil : spec.draw(excluding: used, previous: asked.map(\.id)).map(\.formQuestion)
            passport.recordQuiz(formId: formId, questions: next, usedIds: Array(used), attempts: attempts,
                                locked: locked, passed: false)
            if locked { holdForPilot(form, attempts: attempts) }
        }
        savePassport()
        return result
    }

    /// After too many fails the leg waits on its airline (the pilot), so Orbit shows it on the middle ring.
    private func holdForPilot(_ form: PassportForm, attempts: Int) {
        guard let t = tower(for: form), let bpId = form.ref?.boardingPassId,
              let bp = t.journey.boardingPasses.first(where: { $0.id == bpId }) else { return }
        perform("The pilot has been asked to help with \(form.title)", on: t) { tower in
            _ = tower.submit(Proposal(boardingPassId: bpId, authorId: tower.captain?.id ?? actingMemberId, authorType: .member,
                                      reportedAt: Date(),
                                      message: "Quiz failed \(attempts) times: \(form.title). Waiting on the pilot.",
                                      statusChange: StatusChange(waitingOn: WaitingOn(kind: .airline, ref: bp.airlineId, since: Date()))))
        }
    }

    /// Lets the leg continue after the quiz is settled.
    private func releaseHold(_ form: PassportForm, message: String) {
        guard let t = tower(for: form), let bpId = form.ref?.boardingPassId else { return }
        perform(nil, on: t) { tower in
            _ = tower.submit(Proposal(boardingPassId: bpId, authorId: tower.captain?.id ?? actingMemberId, authorType: .member,
                                      reportedAt: Date(), message: message, statusChange: StatusChange(clearWaitingOn: true)))
        }
    }

    /// Pilot option: give the traveler a fresh set of attempts.
    func resetQuiz(_ formId: String) {
        guard let form = passport.form(formId), let spec = quizSpec(for: form) else { return }
        let next = spec.draw(excluding: Set(form.quizUsedIds ?? []), previous: (form.questions ?? []).map(\.id)).map(\.formQuestion)
        passport.recordQuiz(formId: formId, questions: next, usedIds: form.quizUsedIds ?? [], attempts: 0, locked: false, passed: false)
        releaseHold(form, message: "Quiz attempts reset by the pilot: \(form.title)")
        savePassport()
        infoMessage = "Quiz attempts reset"
    }

    /// Pilot asks, Captain grants: the quiz counts as passed.
    func markQuizPassed(_ formId: String) {
        guard let form = passport.form(formId) else { return }
        passport.recordQuiz(formId: formId, questions: nil, usedIds: form.quizUsedIds ?? [], attempts: form.quizAttempts ?? 0,
                            locked: false, passed: true, granted: true)
        releaseHold(form, message: "Quiz marked passed (granted by the Captain): \(form.title)")
        savePassport()
        infoMessage = "Quiz marked passed, granted by the Captain"
    }
}
