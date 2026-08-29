import XCTest
@testable import Arithmetic

/// Coverage for the junior/senior quiz stack: catalog shape, generator output
/// structure, type-preference filtering and Core Data wrong-answer tracking.
final class QuizGeneratorTests: XCTestCase {

    // MARK: - Catalog Consistency

    func testCatalogHasSixTopicsPerGrade() {
        for grade in ["junior1", "junior2", "junior3", "senior1", "senior2", "senior3"] {
            XCTAssertEqual(QuizCatalog.topics(forGrade: grade).count, 6,
                           "Grade \(grade) must expose exactly 6 topics")
        }
    }

    func testTopicIdsAreGloballyUnique() {
        let allIds = GradeCatalog.grades(for: .junior)! + GradeCatalog.grades(for: .senior)!
        let topics = allIds.flatMap { QuizCatalog.topics(forGrade: $0.id).map(\.id) }
        XCTAssertEqual(topics.count, Set(topics).count, "topicIds must be globally unique")
    }

    func testGradesNilForElementary() {
        XCTAssertNil(GradeCatalog.grades(for: .elementary))
        XCTAssertEqual(GradeCatalog.grades(for: .junior)?.map(\.id), ["junior1", "junior2", "junior3"])
        XCTAssertEqual(GradeCatalog.grades(for: .senior)?.map(\.id), ["senior1", "senior2", "senior3"])
    }

    // MARK: - Generation Structure

    private let gradeIds = ["junior1", "junior2", "junior3", "senior1", "senior2", "senior3"]

    func testMixedGenerationPerGradeProducesValidProblems() {
        for identity in [UserIdentity.junior, .senior] {
            guard let grades = GradeCatalog.grades(for: identity) else {
                return XCTFail("No grades for \(identity)")
            }
            for grade in grades {
                let problems = QuizGenerator.generate(identity: identity,
                                                      gradeId: grade.id,
                                                      preference: .mixed,
                                                      count: 50)
                XCTAssertEqual(problems.count, 50, "\(grade.id) must produce full round")

                for problem in problems {
                    XCTAssertEqual(problem.identity, identity)
                    XCTAssertEqual(problem.gradeId, grade.id)
                    XCTAssertFalse(problem.questionText.isEmpty)
                    XCTAssertFalse(problem.explanation.isEmpty)

                    switch problem.kind {
                    case .choice:
                        let choices = problem.choices ?? []
                        XCTAssertTrue(choices.count >= 4, "\(grade.id) choice needs ≥4 options")
                        XCTAssertEqual(Set(choices).count, choices.count, "Options must be unique")
                        if let index = problem.correctChoiceIndex {
                            XCTAssertTrue(choices.indices.contains(index))
                        } else {
                            XCTFail("Choice problem missing correctChoiceIndex")
                        }
                    case .judge:
                        XCTAssertNotNil(problem.judgeAnswer)
                        XCTAssertNil(problem.choices)
                    case .calculation:
                        XCTAssertNotNil(problem.calcAnswer)
                        XCTAssertFalse(problem.calcAnswer?.isEmpty ?? true)
                        XCTAssertNil(problem.choices)
                    }
                }
            }
        }
    }

    func testGeneratedTextsAreUniqueWithinRound() {
        for gradeId in gradeIds {
            let problems = QuizGenerator.generate(identity: gradeId.hasPrefix("junior") ? .junior : .senior,
                                                  gradeId: gradeId,
                                                  preference: .mixed,
                                                  count: 30)
            let texts = problems.map(\.questionText)
            XCTAssertEqual(texts.count, Set(texts).count, "\(gradeId) had duplicate question texts")
        }
    }

    func testTypePreferenceFiltersKinds() {
        let cases: [(QuestionTypePreference, QuizProblem.Kind)] = [
            (.choice, .choice), (.judge, .judge), (.calculation, .calculation)
        ]
        for (preference, expectedKind) in cases {
            let problems = QuizGenerator.generate(identity: .junior,
                                                  gradeId: "junior1",
                                                  preference: preference,
                                                  count: 12)
            XCTAssertTrue(problems.allSatisfy { $0.kind == expectedKind },
                          "preference \(preference.rawValue) leaked other kinds")
        }
    }

    func testPracticeQuestionCountGrowsWithTime() {
        XCTAssertEqual(PracticeViewModel.questionsPerRound(for: 10), 20)
        XCTAssertEqual(PracticeViewModel.questionsPerRound(for: 120), 240)
    }

    // MARK: - Wrong Answer Persistence

    func testWrongAnswerRecordAndIsolation() throws {
        let manager = QuizWrongAnswerManager()

        var juniorProblem = QuizGenerator.generate(identity: .junior,
                                                   gradeId: "junior1",
                                                   preference: .mixed,
                                                   count: 1)[0]
        juniorProblem = QuizProblem(id: UUID(), identity: .junior, gradeId: "junior1",
                                    topicId: juniorProblem.topicId, kind: juniorProblem.kind,
                                    questionText: "TEST_ISOLATION_JUNIOR",
                                    choices: juniorProblem.choices,
                                    correctChoiceIndex: juniorProblem.correctChoiceIndex,
                                    judgeAnswer: juniorProblem.judgeAnswer,
                                    calcAnswer: juniorProblem.calcAnswer,
                                    explanation: "test")
        manager.recordAttempt(juniorProblem, answeredCorrectly: false)

        var seniorProblem = QuizGenerator.generate(identity: .senior,
                                                   gradeId: "senior1",
                                                   preference: .mixed,
                                                   count: 1)[0]
        seniorProblem = QuizProblem(id: UUID(), identity: .senior, gradeId: "senior1",
                                    topicId: seniorProblem.topicId, kind: seniorProblem.kind,
                                    questionText: "TEST_ISOLATION_SENIOR",
                                    choices: seniorProblem.choices,
                                    correctChoiceIndex: seniorProblem.correctChoiceIndex,
                                    judgeAnswer: seniorProblem.judgeAnswer,
                                    calcAnswer: seniorProblem.calcAnswer,
                                    explanation: "test")
        manager.recordAttempt(seniorProblem, answeredCorrectly: false)

        defer { manager.deleteAll(for: .junior); manager.deleteAll(for: .senior) }

        let juniorWrongs = manager.getWrongProblems(for: .junior)
        let seniorWrongs = manager.getWrongProblems(for: .senior)

        XCTAssertTrue(juniorWrongs.contains { $0.questionText == "TEST_ISOLATION_JUNIOR" })
        XCTAssertTrue(seniorWrongs.contains { $0.questionText == "TEST_ISOLATION_SENIOR" })
        // Identity isolation: neither store sees the other's rows.
        XCTAssertFalse(juniorWrongs.contains { $0.questionText == "TEST_ISOLATION_SENIOR" })
        XCTAssertFalse(seniorWrongs.contains { $0.questionText == "TEST_ISOLATION_JUNIOR" })

        // Delete by id works.
        if let stored = juniorWrongs.first(where: { $0.questionText == "TEST_ISOLATION_JUNIOR" }) {
            manager.delete(with: stored.id)
            XCTAssertFalse(manager.getWrongProblems(for: .junior).contains { $0.questionText == "TEST_ISOLATION_JUNIOR" })
        } else {
            XCTFail("Stored junior wrong answer not found")
        }

        manager.deleteAll(for: .senior)
        XCTAssertTrue(manager.getWrongProblems(for: .senior).filter { $0.questionText == "TEST_ISOLATION_SENIOR" }.isEmpty)
    }
}
