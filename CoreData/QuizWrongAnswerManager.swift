import Foundation
import CoreData

/// Stores a wrong `QuizProblem` from junior/senior practice.
///
/// Elementary wrong questions live in `WrongQuestionEntity`; this entity keeps
/// junior/senior wrong questions isolated per identity and grade.
@objc(QuizWrongAnswerEntity)
public class QuizWrongAnswerEntity: NSManagedObject {
    @NSManaged public var id: UUID
    @NSManaged public var identity: String
    @NSManaged public var gradeId: String
    @NSManaged public var topicId: String
    @NSManaged public var kind: String
    @NSManaged public var questionText: String
    @NSManaged public var answerText: String?
    @NSManaged public var explanation: String
    @NSManaged public var createdAt: Date
    @NSManaged public var lastShownAt: Date?
    @NSManaged public var timesShown: Int16
    @NSManaged public var timesWrong: Int16
}

extension QuizWrongAnswerEntity {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<QuizWrongAnswerEntity> {
        return NSFetchRequest<QuizWrongAnswerEntity>(entityName: ArithmeticModelEntities.quizWrongAnswer)
    }
}

class QuizWrongAnswerManager {
    private enum Constants {
        static let masteryCorrectRate = 0.7
        static let masteryMinAttempts = 3
        static let autoRemovalAttempts = 3
    }

    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext = CoreDataManager.shared.context) {
        self.context = context
    }

    // Record an attempt on a problem: upserts on wrong answers, applies mastery removal on correct ones.
    func recordAttempt(_ problem: QuizProblem, answeredCorrectly: Bool) {
        let fetchRequest: NSFetchRequest<QuizWrongAnswerEntity> = QuizWrongAnswerEntity.fetchRequest()
        // ponytail: dedupe keys on localized questionText, so switching app language
        // can create a second row for the same logical problem. If that ever bites,
        // add a raw-expression column and key on topicId + it instead.
        fetchRequest.predicate = NSPredicate(format: "identity == %@ AND questionText == %@",
                                             problem.identity.rawValue, problem.questionText)

        do {
            let existing = try context.fetch(fetchRequest)
            if let entity = existing.first {
                entity.timesShown += 1
                entity.lastShownAt = Date()
                if !answeredCorrectly {
                    entity.timesWrong += 1
                } else if entity.timesShown > Constants.autoRemovalAttempts {
                    let correctRate = Double(entity.timesShown - entity.timesWrong) / Double(entity.timesShown)
                    if correctRate >= Constants.masteryCorrectRate {
                        context.delete(entity)
                    }
                }
                saveContext()
            } else if !answeredCorrectly {
                let entity = QuizWrongAnswerEntity(context: context)
                entity.id = UUID()
                entity.identity = problem.identity.rawValue
                entity.gradeId = problem.gradeId
                entity.topicId = problem.topicId
                entity.kind = problem.kind.rawValue
                entity.questionText = problem.questionText
                entity.answerText = problem.answerDisplayText
                entity.explanation = problem.explanation
                entity.createdAt = Date()
                entity.lastShownAt = Date()
                entity.timesShown = 1
                entity.timesWrong = 1
                saveContext()
            }
        } catch {
            print("Error recording quiz wrong answer: \(error)")
        }
    }

    // Get wrong problems for an identity, optionally narrowed to one grade.
    func getWrongProblems(for identity: UserIdentity, gradeId: String? = nil, limit: Int? = nil) -> [QuizWrongAnswerEntity] {
        let fetchRequest: NSFetchRequest<QuizWrongAnswerEntity> = QuizWrongAnswerEntity.fetchRequest()
        var predicates = [NSPredicate(format: "identity == %@", identity.rawValue)]
        if let gradeId = gradeId {
            predicates.append(NSPredicate(format: "gradeId == %@", gradeId))
        }
        fetchRequest.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        fetchRequest.sortDescriptors = [
            NSSortDescriptor(key: "timesWrong", ascending: false),
            NSSortDescriptor(key: "lastShownAt", ascending: true)
        ]
        fetchRequest.fetchLimit = limit ?? 0

        do {
            return try context.fetch(fetchRequest)
        } catch {
            print("Error fetching quiz wrong answers: \(error)")
            return []
        }
    }

    // Get statistics for an identity: total plus per-grade counts.
    func getStats(for identity: UserIdentity) -> (total: Int, byGrade: [String: Int]) {
        var byGrade: [String: Int] = [:]
        for grade in GradeCatalog.grades(for: identity) ?? [] {
            byGrade[grade.id] = count(identity: identity, gradeId: grade.id)
        }
        return (byGrade.values.reduce(0, +), byGrade)
    }

    private func count(identity: UserIdentity, gradeId: String?) -> Int {
        let fetchRequest: NSFetchRequest<QuizWrongAnswerEntity> = QuizWrongAnswerEntity.fetchRequest()
        if let gradeId = gradeId {
            fetchRequest.predicate = NSPredicate(format: "identity == %@ AND gradeId == %@", identity.rawValue, gradeId)
        } else {
            fetchRequest.predicate = NSPredicate(format: "identity == %@", identity.rawValue)
        }
        do {
            return try context.count(for: fetchRequest)
        } catch {
            print("Error counting quiz wrong answers: \(error)")
            return 0
        }
    }

    // Delete one entry.
    func delete(with id: UUID) {
        let fetchRequest: NSFetchRequest<QuizWrongAnswerEntity> = QuizWrongAnswerEntity.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        do {
            for entity in try context.fetch(fetchRequest) {
                context.delete(entity)
            }
            saveContext()
        } catch {
            print("Error deleting quiz wrong answer: \(error)")
        }
    }

    // Delete all entries for an identity (used when switching identities clears state).
    func deleteAll(for identity: UserIdentity) {
        let fetchRequest: NSFetchRequest<QuizWrongAnswerEntity> = QuizWrongAnswerEntity.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "identity == %@", identity.rawValue)
        do {
            for entity in try context.fetch(fetchRequest) {
                context.delete(entity)
            }
            saveContext()
        } catch {
            print("Error batch deleting quiz wrong answers: \(error)")
        }
    }

    private func saveContext() {
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                print("Error saving context: \(error)")
            }
        }
    }
}
