import Foundation
import SwiftUI
import Combine

/// Drives junior/senior practice sessions built on `QuizProblem`s.
///
/// Mirrors `GameViewModel`'s reactive patterns (timer, TTS gating, wrong-answer
/// tracking) but works on the parallel quiz stack instead of arithmetic `Question`s.
class PracticeViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published private(set) var problems: [QuizProblem]
    @Published private(set) var currentIndex: Int = 0
    @Published private(set) var score: Int = 0
    @Published private(set) var timeRemaining: Int
    @Published var timerActive: Bool = false

    /// True while the current problem was answered wrong and the session awaits "Next".
    @Published private(set) var awaitingNext: Bool = false
    @Published private(set) var lastAnswerWasCorrect: Bool = false
    @Published private(set) var submittedAnswerText: String = ""
    @Published private(set) var gameCompleted: Bool = false

    /// Questions per practice round (dashboard shows this as the round size).
    static let questionsPerRound = 20

    static func questionsPerRound(for timeInMinutes: Int) -> Int {
        max(questionsPerRound, timeInMinutes * 2)
    }

    let identity: UserIdentity
    let gradeId: String
    private let preference: QuestionTypePreference

    // MARK: - Constants
    private enum Constants {
        static let pointsPerQuestion = 5
        static let defaultTimeInMinutes = 10
    }

    private let pointsPerQuestion = Constants.pointsPerQuestion
    private let questionCount: Int
    private let totalTimeInSeconds: Int
    private let wrongAnswerManager = QuizWrongAnswerManager()

    // MARK: - Computed State
    var currentProblem: QuizProblem? {
        return problems.indices.contains(currentIndex) ? problems[currentIndex] : nil
    }

    var totalQuestions: Int {
        return problems.count
    }

    var maxScore: Int {
        return totalQuestions * pointsPerQuestion
    }

    var progressText: String {
        return "practice.progress".localizedFormat(currentIndex + 1, totalQuestions)
    }

    var scoreText: String {
        return "practice.score_label".localizedFormat(score)
    }

    // MARK: - Initialization
    init(identity: UserIdentity, gradeId: String, preference: QuestionTypePreference, timeInMinutes: Int = Constants.defaultTimeInMinutes) {
        self.identity = identity
        self.gradeId = gradeId
        self.preference = preference
        self.questionCount = PracticeViewModel.questionsPerRound(for: timeInMinutes)
        self.problems = QuizGenerator.generate(identity: identity, gradeId: gradeId, preference: preference, count: questionCount)
        self.timeRemaining = timeInMinutes * 60
        self.totalTimeInSeconds = timeInMinutes * 60
    }

    /// Starts the timer and reads the first question aloud.
    func start() {
        timerActive = true
        readCurrentQuestion()
    }

    // MARK: - Answer Submission

    func submitChoice(_ index: Int) {
        guard let problem = currentProblem, problem.kind == .choice, !awaitingNext else { return }
        guard let choices = problem.choices, choices.indices.contains(index) else { return }
        finishAttempt(isCorrect: index == problem.correctChoiceIndex, submitted: choices[index])
    }

    func submitJudge(_ answer: Bool) {
        guard let problem = currentProblem, problem.kind == .judge, !awaitingNext else { return }
        let submitted = answer ? "practice.true".localized : "practice.false".localized
        finishAttempt(isCorrect: answer == problem.judgeAnswer, submitted: submitted)
    }

    func submitCalculation(_ text: String) {
        guard let problem = currentProblem, problem.kind == .calculation, !awaitingNext else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isCorrect = !trimmed.isEmpty && trimmed == problem.calcAnswer
        finishAttempt(isCorrect: isCorrect, submitted: trimmed)
    }

    private func finishAttempt(isCorrect: Bool, submitted: String) {
        guard let problem = currentProblem else { return }
        lastAnswerWasCorrect = isCorrect
        submittedAnswerText = submitted
        wrongAnswerManager.recordAttempt(problem, answeredCorrectly: isCorrect)
        if isCorrect {
            score += pointsPerQuestion
            advance()
        } else {
            awaitingNext = true
        }
    }

    /// Moves past a wrongly answered problem after reviewing the solution.
    func moveToNext() {
        guard awaitingNext else { return }
        awaitingNext = false
        advance()
    }

    private func advance() {
        if currentIndex < totalQuestions - 1 {
            currentIndex += 1
            readCurrentQuestion()
        } else {
            endGame()
        }
    }

    // MARK: - Lifecycle

    func endGame() {
        timerActive = false
        gameCompleted = true
    }

    func decrementTimer() {
        guard !gameCompleted else { return }
        if timeRemaining > 0 {
            timeRemaining -= 1
        } else {
            endGame()
        }
    }

    /// Regenerates a fresh round with the same identity/grade/preference settings.
    func retry() {
        problems = QuizGenerator.generate(identity: identity, gradeId: gradeId, preference: preference, count: questionCount)
        currentIndex = 0
        score = 0
        timeRemaining = totalTimeInSeconds
        awaitingNext = false
        lastAnswerWasCorrect = false
        submittedAnswerText = ""
        gameCompleted = false
        start()
    }

    /// Star rating tiers mirror ``GameState/getPerformanceRating()``.
    func performanceRating() -> (String, String) {
        guard maxScore > 0 else {
            return ("result.needimprove".localized, "💪")
        }
        let percentage = score * 100 / maxScore
        switch percentage {
        case 90...100:
            return ("result.excellent".localized, "⭐⭐⭐")
        case 80..<90:
            return ("result.good".localized, "⭐⭐")
        case 70..<80:
            return ("result.pass".localized, "⭐")
        default:
            return ("result.needimprove".localized, "💪")
        }
    }

    // MARK: - Private

    private func readCurrentQuestion() {
        guard UserDefaults.standard.bool(forKey: "isTtsEnabled") else { return }
        guard let problem = currentProblem else { return }
        TTSHelper.shared.speakMathExpression(problem.questionText, language: LocalizationManager.shared.currentLanguage)
    }
}
