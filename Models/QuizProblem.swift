import Foundation

/// A single practice problem for junior/senior students.
///
/// Unlike the arithmetic-only `Question` model, a `QuizProblem` supports three
/// answer formats (calculation, multiple choice, true/false) and carries its own
/// localized question text and explanation. Problems are generated at runtime by
/// `QuizGenerator` from the topic catalog in `Utils/QuizCatalog.swift`.
struct QuizProblem: Identifiable {
    enum Kind: String, CaseIterable {
        case calculation
        case choice
        case judge

        var localizedName: String {
            return "quiztype.\(rawValue)".localized
        }
    }

    let id: UUID
    /// The identity this problem belongs to (always `.junior` or `.senior`).
    let identity: UserIdentity
    /// Grade identifier, e.g. "junior1" ... "senior3".
    let gradeId: String
    /// Knowledge-point identifier, e.g. "junior.rational_mix".
    let topicId: String
    let kind: Kind
    /// Fully localized question text, ready to display and speak via TTS.
    let questionText: String
    /// Choice options for `.choice` problems; nil otherwise.
    let choices: [String]?
    /// Index of the correct option for `.choice` problems; nil otherwise.
    let correctChoiceIndex: Int?
    /// Correct boolean for `.judge` problems; nil otherwise.
    let judgeAnswer: Bool?
    /// Correct answer text for `.calculation` problems; nil otherwise.
    let calcAnswer: String?
    /// Localized step-by-step explanation shown after a wrong answer.
    let explanation: String

    init(id: UUID = UUID(),
         identity: UserIdentity,
         gradeId: String,
         topicId: String,
         kind: Kind,
         questionText: String,
         choices: [String]? = nil,
         correctChoiceIndex: Int? = nil,
         judgeAnswer: Bool? = nil,
         calcAnswer: String? = nil,
         explanation: String) {
        self.id = id
        self.identity = identity
        self.gradeId = gradeId
        self.topicId = topicId
        self.kind = kind
        self.questionText = questionText
        self.choices = choices
        self.correctChoiceIndex = correctChoiceIndex
        self.judgeAnswer = judgeAnswer
        self.calcAnswer = calcAnswer
        self.explanation = explanation
    }

    /// The display text of the correct answer, regardless of kind.
    var answerDisplayText: String {
        switch kind {
        case .calculation:
            return calcAnswer ?? ""
        case .choice:
            guard let index = correctChoiceIndex, let choices = choices, choices.indices.contains(index) else {
                return ""
            }
            return choices[index]
        case .judge:
            return (judgeAnswer ?? false) ? "practice.true".localized : "practice.false".localized
        }
    }
}
