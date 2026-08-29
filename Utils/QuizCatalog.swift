import Foundation

/// A grade level available to a non-elementary student identity.
struct GradeInfo: Identifiable, Hashable {
    let id: String
    let identity: UserIdentity

    var localizedName: String {
        return "grade.\(id)".localized
    }
}

/// Grade lists per identity. Elementary students keep using `DifficultyLevel`,
/// so `grades(for:)` returns nil for `.elementary`.
enum GradeCatalog {
    static func grades(for identity: UserIdentity) -> [GradeInfo]? {
        switch identity {
        case .elementary:
            return nil
        case .junior:
            return (1...3).map { GradeInfo(id: "junior\($0)", identity: .junior) }
        case .senior:
            return (1...3).map { GradeInfo(id: "senior\($0)", identity: .senior) }
        }
    }
}

/// One auto-generatable knowledge point (考点) belonging to a grade.
struct QuizTopic {
    let id: String
    let gradeId: String
    let supportedKinds: Set<QuizProblem.Kind>
    let make: (QuizProblem.Kind) -> QuizProblem
}

/// Registry of practice knowledge points. Six topics per grade in v1;
/// add new entries to `specs` to extend coverage.
enum QuizCatalog {
    static func topics(forGrade gradeId: String) -> [QuizTopic] {
        return specs.filter { $0.gradeId == gradeId }.map { spec in
            let identity: UserIdentity = spec.gradeId.hasPrefix("junior") ? .junior : .senior
            return QuizTopic(id: spec.id, gradeId: spec.gradeId, supportedKinds: spec.kinds) { kind in
                return spec.make(QuizBase(identity: identity, gradeId: spec.gradeId, topicId: spec.id), kind)
            }
        }
    }

    private typealias Spec = (id: String, gradeId: String, kinds: Set<QuizProblem.Kind>, make: (QuizBase, QuizProblem.Kind) -> QuizProblem)

    private static let specs: [Spec] = [
        // MARK: 初一 (junior1)
        (id: "junior.rational_mix", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.rationalMix),
        (id: "junior.rational_muldiv", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.rationalMulDiv),
        (id: "junior.abs_value", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.absoluteValue),
        (id: "junior.opposite_reciprocal", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.oppositeReciprocal),
        (id: "junior.sci_notation", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.scientificNotation),
        (id: "junior.linear_eq", gradeId: "junior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.linearEquation),

        // MARK: 初二 (junior2)
        (id: "junior.power_rules", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.powerRules),
        (id: "junior.square_formulas", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.squareFormulas),
        (id: "junior.factorization", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.factorization),
        (id: "junior.triangle_angles", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.triangleAngles),
        (id: "junior.linear_func_eval", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.linearFunctionEval),
        (id: "junior.polynomial_eval", gradeId: "junior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.polynomialEval),

        // MARK: 初三 (junior3)
        (id: "junior.radical_simplify", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.radicalSimplify),
        (id: "junior.quadratic_roots", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.quadraticRoots),
        (id: "junior.discriminant", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.discriminantValue),
        (id: "junior.vieta", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.vietaFormulas),
        (id: "junior.parabola_axis", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.parabolaAxis),
        (id: "junior.arc_sector", gradeId: "junior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.arcLengthSector),

        // MARK: 高一 (senior1)
        (id: "senior.set_ops", gradeId: "senior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.setOperations),
        (id: "senior.domain", gradeId: "senior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.functionDomain),
        (id: "senior.func_eval", gradeId: "senior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.functionEvaluation),
        (id: "senior.exponent_rules", gradeId: "senior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.exponentRules),
        (id: "senior.log_rules", gradeId: "senior1", kinds: [.calculation, .choice, .judge], make: QuizGenerator.logarithmRules),
        (id: "senior.trig_special", gradeId: "senior1", kinds: [.choice, .judge], make: QuizGenerator.specialTrigValues),

        // MARK: 高二 (senior2)
        (id: "senior.ap_sum", gradeId: "senior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.arithmeticSequence),
        (id: "senior.gp_sum", gradeId: "senior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.geometricSequence),
        (id: "senior.complex_calc", gradeId: "senior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.complexNumbers),
        (id: "senior.dot_product", gradeId: "senior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.vectorDotProduct),
        (id: "senior.classical_prob", gradeId: "senior2", kinds: [.choice, .judge], make: QuizGenerator.classicalProbability),
        (id: "senior.derivative_value", gradeId: "senior2", kinds: [.calculation, .choice, .judge], make: QuizGenerator.derivativePowerRule),

        // MARK: 高三 (senior3)
        (id: "senior.perm_combo", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.permutationCombination),
        (id: "senior.binomial_coeff", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.binomialCoefficient),
        (id: "senior.cosine_rule", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.cosineRule),
        (id: "senior.circle_eq", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.circleEquation),
        (id: "senior.tangent_slope", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.tangentSlope),
        (id: "senior.binomial_expectation", gradeId: "senior3", kinds: [.calculation, .choice, .judge], make: QuizGenerator.binomialExpectation)
    ]
}
