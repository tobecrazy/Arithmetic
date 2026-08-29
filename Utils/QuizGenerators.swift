import Foundation

/// How much of the student's identity context a topic generator needs.
struct QuizBase {
    let identity: UserIdentity
    let gradeId: String
    let topicId: String
}

/// Question-type filter selected on the dashboard.
enum QuestionTypePreference: String, CaseIterable, Identifiable {
    case mixed
    case calculation
    case choice
    case judge

    var id: String { rawValue }

    var localizedName: String {
        return "quizpref.\(rawValue)".localized
    }
}

/// Generates `QuizProblem`s for junior/senior grades from the `QuizCatalog` registry.
///
/// All calculation answers are plain integers (verified per generator) so the
/// game screen only ever needs a numeric keypad for the calculation kind.
enum QuizGenerator {

    // MARK: - Entry point

    static func generate(identity: UserIdentity, gradeId: String, preference: QuestionTypePreference, count: Int) -> [QuizProblem] {
        guard identity != .elementary, count > 0 else { return [] }
        let topics = QuizCatalog.topics(forGrade: gradeId)
        guard !topics.isEmpty else { return [] }

        var usedTexts = Set<String>()
        var problems: [QuizProblem] = []
        for kind in plannedKinds(preference: preference, count: count) {
            if let problem = makeUnique(topics: topics, kind: kind, usedTexts: &usedTexts) {
                problems.append(problem)
            }
        }
        // Relax the type restriction to top up slots whose topic space ran dry.
        var attempts = 0
        while problems.count < count && attempts < count * 12 {
            attempts += 1
            guard let kind = QuizProblem.Kind.allCases.randomElement(),
                  let problem = makeUnique(topics: topics, kind: kind, usedTexts: &usedTexts) else { continue }
            problems.append(problem)
        }
        return problems
    }

    /// mixed ≈ 40% calculation / 30% choice / 30% judge.
    private static func plannedKinds(preference: QuestionTypePreference, count: Int) -> [QuizProblem.Kind] {
        switch preference {
        case .mixed:
            var kinds: [QuizProblem.Kind] = []
            kinds.append(contentsOf: repeatElement(QuizProblem.Kind.calculation, count: Int((Double(count) * 0.4).rounded())))
            kinds.append(contentsOf: repeatElement(QuizProblem.Kind.choice, count: Int((Double(count) * 0.3).rounded())))
            kinds.append(contentsOf: repeatElement(QuizProblem.Kind.judge, count: Int((Double(count) * 0.3).rounded())))
            while kinds.count < count {
                kinds.append(.choice)
            }
            kinds.shuffle()
            return kinds
        case .calculation:
            return Array(repeating: .calculation, count: count)
        case .choice:
            return Array(repeating: .choice, count: count)
        case .judge:
            return Array(repeating: .judge, count: count)
        }
    }

    private static func makeUnique(topics: [QuizTopic], kind: QuizProblem.Kind, usedTexts: inout Set<String>) -> QuizProblem? {
        let supporting = topics.filter { $0.supportedKinds.contains(kind) }
        guard !supporting.isEmpty else { return nil }
        for _ in 0..<6 {
            guard let topic = supporting.randomElement() else { continue }
            let problem = topic.make(kind)
            if !usedTexts.contains(problem.questionText) {
                usedTexts.insert(problem.questionText)
                return problem
            }
        }
        return nil
    }

    // MARK: - Shared helpers

    /// Wraps negative operands in parentheses so chains read like textbooks: (-4) + 9.
    private static func signed(_ value: Int) -> String {
        return value < 0 ? "(\(value))" : "\(value)"
    }

    /// Joins polynomial terms into "2x² - 3x + 1"; zero terms are dropped.
    private static func joinTerms(_ terms: [(coefficient: Int, symbol: String)]) -> String {
        var result = ""
        for term in terms where term.coefficient != 0 {
            let magnitude = abs(term.coefficient)
            let body: String
            if term.symbol.isEmpty {
                body = "\(magnitude)"
            } else if magnitude == 1 {
                body = term.symbol
            } else {
                body = "\(magnitude)\(term.symbol)"
            }
            if result.isEmpty {
                result = term.coefficient < 0 ? "-\(body)" : body
            } else {
                result += term.coefficient < 0 ? " - \(body)" : " + \(body)"
            }
        }
        return result.isEmpty ? "0" : result
    }

    private static func powInt(_ base: Int, _ exponent: Int) -> Int {
        return (0..<exponent).reduce(1) { acc, _ in acc * base }
    }

    private static func combinations(_ n: Int, _ k: Int) -> Int {
        var result = 1
        for i in 1...k {
            result = result * (n - k + i) / i
        }
        return result
    }

    /// Formats doubles without trailing ".0": 35.0 → "35", 3.5 → "3.5".
    private static func fmt(_ value: Double) -> String {
        return value == value.rounded() ? "\(Int(value))" : "\(value)"
    }

    private static let superDigits = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
    private static let subDigits = ["₀", "₁", "₂", "₃", "₄", "₅", "₆", "₇", "₈", "₉"]

    private static func script(_ digits: [String], _ n: Int) -> String {
        return String(n).map { digits[$0.wholeNumberValue ?? 0] }.joined()
    }

    private static func sup(_ n: Int) -> String {
        return script(superDigits, n)
    }

    private static func sub(_ n: Int) -> String {
        return script(subDigits, n)
    }

    /// Three unique numeric distractor strings near the correct answer.
    private static func numericDistractors(correct: Int) -> [String] {
        var candidates: [Int] = [correct + 1, correct - 1, correct + 2, correct - 2, correct + 10, correct - 10]
        if let last = candidates.last, candidates.count < 6 {
            candidates.append(last + 1)
        }
        var picked: [Int] = []
        for candidate in candidates where candidate != correct && !picked.contains(candidate) {
            picked.append(candidate)
        }
        var filler = correct + 1
        while picked.count < 3 {
            if !picked.contains(filler) {
                picked.append(filler)
            }
            filler += 1
        }
        return Array(picked.prefix(3)).map(String.init)
    }

    /// Picks up to three unique distractor strings; callers must supply enough candidates (tests verify).
    private static func stringDistractors(from candidates: [String], avoiding correct: String) -> [String] {
        var picked: [String] = []
        for candidate in candidates where candidate != correct && !picked.contains(candidate) {
            picked.append(candidate)
        }
        return Array(picked.prefix(3))
    }

    private static func build(_ base: QuizBase,
                              _ kind: QuizProblem.Kind,
                              text: String,
                              choices: [String]? = nil,
                              correctChoiceIndex: Int? = nil,
                              judgeAnswer: Bool? = nil,
                              calcAnswer: String? = nil,
                              steps: String) -> QuizProblem {
        return QuizProblem(identity: base.identity,
                           gradeId: base.gradeId,
                           topicId: base.topicId,
                           kind: kind,
                           questionText: text,
                           choices: choices,
                           correctChoiceIndex: correctChoiceIndex,
                           judgeAnswer: judgeAnswer,
                           calcAnswer: calcAnswer,
                           explanation: steps)
    }

    private static func choiceProblem(_ base: QuizBase, text: String, correct: String, distractors: [String], steps: String) -> QuizProblem {
        var options = distractors + [correct]
        options.shuffle()
        let index = options.firstIndex(of: correct) ?? 0
        return build(base, .choice, text: text, choices: options, correctChoiceIndex: index, steps: steps)
    }

    /// Shows the true claim ~50% of the time and a false variant otherwise.
    private static func judgeProblem(_ base: QuizBase, trueClaim: String, falseClaim: String, steps: String) -> QuizProblem {
        let showTrue = Bool.random()
        return build(base, .judge,
                     text: "quiz.judge.template".localizedFormat(showTrue ? trueClaim : falseClaim),
                     judgeAnswer: showTrue,
                     steps: steps)
    }

    // MARK: - 初一 (junior1)

    /// 有理数加减混合运算：a + b - c
    static func rationalMix(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var a = 0, b = 0, c = 0
        while a == 0 { a = Int.random(in: -15...15) }
        while b == 0 || b == a { b = Int.random(in: -15...15) }
        while c == 0 || c == b { c = Int.random(in: -15...15) }
        let expr = "\(signed(a)) + \(signed(b)) - \(signed(c))"
        let answer = a + b - c
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.junior.rational_mix.steps".localizedFormat(expr, signed(answer))
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2, -2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(signed(answer))",
                                falseClaim: "\(expr) = \(signed(answer + delta))",
                                steps: steps)
        }
    }

    /// 有理数乘除运算：(±quotient×divisor) × (±mid) ÷ divisor — 除法保证整除。
    static func rationalMulDiv(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let quotient = Int.random(in: 2...9)
        let divisor = Int.random(in: 2...9)
        let mid = Int.random(in: 2...9)
        let s1 = Bool.random() ? 1 : -1
        let s2 = Bool.random() ? 1 : -1
        let first = s1 * quotient * divisor
        let second = s2 * mid
        let answer = s1 * s2 * quotient * mid
        let expr = "\(signed(first)) × \(signed(second)) ÷ \(signed(divisor))"
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.junior.rational_muldiv.steps".localizedFormat(expr, signed(answer))
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2, -2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(signed(answer))",
                                falseClaim: "\(expr) = \(signed(answer + delta))",
                                steps: steps)
        }
    }

    /// 绝对值求值：|a| + |b| 或 |a - b|
    static func absoluteValue(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let a = Int.random(in: -12...12)
        var b = Int.random(in: -12...12)
        while b == 0 { b = Int.random(in: -12...12) }
        let useSum = Bool.random()
        let expr = useSum ? "|\(a)| + |\(b)|" : "|\(a) - \(b)|"
        let answer = useSum ? abs(a) + abs(b) : abs(a - b)
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.junior.abs_value.steps".localizedFormat(expr, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            // answer can be 0 (|a - b| with a == b), where a -1 delta would land back
            // on 0 and duplicate the true claim — force a distinct value instead.
            var claimed = max(answer + ([1, -1, 2].randomElement() ?? 1), 0)
            if claimed == answer { claimed = answer + 1 }
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(answer)",
                                falseClaim: "\(expr) = \(claimed)",
                                steps: steps)
        }
    }

    /// 相反数与倒数。计算题型只出相反数（数字键盘可输入）；选择/判断两种都出。
    static func oppositeReciprocal(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        if kind == .calculation || Bool.random() {
            let n = Int.random(in: -20...20)
            var value = n
            while value == 0 { value = Int.random(in: -20...20) }
            let answer = -value
            let text = "quiz.junior.opposite_reciprocal.text".localizedFormat("\(value)")
            let steps = "quiz.junior.opposite_reciprocal.steps".localizedFormat("\(value)", signed(answer))
            switch kind {
            case .calculation:
                return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
            case .choice:
                return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
            case .judge:
                let delta = [1, -1, 2].randomElement() ?? 1
                return judgeProblem(base,
                                    trueClaim: "quiz.junior.opposite_reciprocal.judge_opp".localizedFormat("\(value)", signed(answer)),
                                    falseClaim: "quiz.junior.opposite_reciprocal.judge_opp".localizedFormat("\(value)", signed(answer + delta)),
                                    steps: steps)
            }
        } else {
            let p = Int.random(in: 1...9)
            var q = Int.random(in: 2...9)
            while q == p { q = Int.random(in: 2...9) }
            let original = "\(p)/\(q)"
            let reciprocal = "\(q)/\(p)"
            let text = "quiz.junior.opposite_reciprocal.reciprocal_text".localizedFormat(original)
            let steps = "quiz.junior.opposite_reciprocal.recip_steps".localizedFormat(original, reciprocal)
            let wrongs = stringDistractors(from: ["-\(q)/\(p)", original, "-\(p)/\(q)", "\(q)/\(max(p - 1, 1))"], avoiding: reciprocal)
            switch kind {
            case .choice:
                return choiceProblem(base, text: text, correct: reciprocal, distractors: wrongs, steps: steps)
            default:
                return judgeProblem(base,
                                    trueClaim: "quiz.junior.opposite_reciprocal.judge_rec".localizedFormat(original, reciprocal),
                                    falseClaim: "quiz.junior.opposite_reciprocal.judge_rec".localizedFormat(original, original),
                                    steps: steps)
            }
        }
    }

    /// 科学记数法：计算方向求值（可键入），选择/判断方向考查标准表示。
    static func scientificNotation(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let k = Int.random(in: 3...7)
        let significand = Double(Int.random(in: 11...95)) / 10.0
        let value = Int((significand * pow(10.0, Double(k))).rounded())
        if kind == .calculation {
            let expr = "\(fmt(significand))×10\(sup(k))"
            let text = "quiz.calc.template".localizedFormat(expr)
            let steps = "quiz.junior.sci_notation.steps".localizedFormat("\(value)", "\(fmt(significand))×10\(sup(k))")
            return build(base, kind, text: text, calcAnswer: "\(value)", steps: steps)
        }
        let standard = "\(fmt(significand))×10\(sup(k))"
        let text = "quiz.junior.sci_notation.text".localizedFormat("\(value)")
        let steps = "quiz.junior.sci_notation.steps".localizedFormat("\(value)", standard)
        let wrongs = stringDistractors(from: [
            "\(fmt(significand * 10))×10\(sup(k - 1))",
            "\(fmt(significand))×10\(sup(k - 1))",
            "\(fmt(significand / 10))×10\(sup(k + 1))",
            "\(fmt(significand))×10\(sup(k + 1))"
        ], avoiding: standard)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: standard, distractors: wrongs, steps: steps)
        default:
            let delta = [-1, 1].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "\(value) = \(standard)",
                                falseClaim: "\(value) = \(fmt(significand))×10\(sup(k + delta))",
                                steps: steps)
        }
    }

    /// 一元一次方程 ax + b = c，求 x。
    static func linearEquation(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let x = Int.random(in: -9...9)
        var root = x
        while root == 0 { root = Int.random(in: -9...9) }
        let coefficientA = Int.random(in: 2...9)
        var constantB = 0
        while constantB == 0 { constantB = Int.random(in: -30...30) }
        let constantC = coefficientA * root + constantB
        let bTerm = constantB >= 0 ? "+ \(constantB)" : "- \(abs(constantB))"
        let expr = "\(coefficientA)x \(bTerm) = \(constantC)"
        let text = "quiz.junior.linear_eq.text".localizedFormat(expr)
        let steps = "quiz.junior.linear_eq.steps".localizedFormat(expr, "x = \(root)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(root)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(root)", distractors: numericDistractors(correct: root), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.linear_eq.judge".localizedFormat(expr, "x = \(root)"),
                                falseClaim: "quiz.junior.linear_eq.judge".localizedFormat(expr, "x = \(root + delta)"),
                                steps: steps)
        }
    }

    // MARK: - 初二 (junior2)

    /// 幂的运算法则：同底数幂乘除、幂的乘方；判断题直接考法则本身。
    static func powerRules(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let chosenBase = [2, 3, 5].randomElement() ?? 2
        let law = ["mul", "div", "pow"].randomElement() ?? "mul"
        var m = 2, n = 2, exponent = 2, wrongExponent = 2
        var expr = ""
        switch law {
        case "div":
            m = Int.random(in: 3...6)
            n = Int.random(in: 2...(m - 1))
            exponent = m - n
            wrongExponent = m + n
            expr = "\(chosenBase)\(sup(m)) ÷ \(chosenBase)\(sup(n))"
        case "pow":
            m = Int.random(in: 2...3)
            n = Int.random(in: 2...(chosenBase == 5 ? 2 : 3))
            exponent = m * n
            wrongExponent = m + n
            expr = "(\(chosenBase)\(sup(m)))\(sup(n))"
        default:
            m = Int.random(in: 2...4)
            n = Int.random(in: 2...4)
            while m + n > (chosenBase == 5 ? 6 : 8) {
                m = Int.random(in: 2...4)
                n = Int.random(in: 2...4)
            }
            exponent = m + n
            wrongExponent = m * n
            expr = "\(chosenBase)\(sup(m)) × \(chosenBase)\(sup(n))"
        }
        let value = powInt(chosenBase, exponent)
        // At (m, n) = (2, 2) the classic wrong-exponent mix-ups coincide with the
        // true exponent (m+n == m*n == 4); bump so the "wrong" variant stays wrong.
        let distinctWrongExponent = wrongExponent == exponent ? exponent + 1 : wrongExponent
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.junior.power_rules.steps".localizedFormat(expr, "\(value)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(value)", steps: steps)
        case .choice:
            let distractors = numericDistractors(correct: value)
            var enriched = distractors
            enriched[0] = "\(powInt(chosenBase, distinctWrongExponent))"
            if Set(enriched).contains("\(value)") || Set(enriched).count < 3 {
                enriched = distractors
            }
            return choiceProblem(base, text: text, correct: "\(value)", distractors: enriched, steps: steps)
        case .judge:
            let isMulLike = law != "div"
            return judgeProblem(base,
                                trueClaim: "\(chosenBase)\(sup(m)) \(law == "div" ? "÷" : "×") \(chosenBase)\(sup(n)) = \(chosenBase)\(sup(isMulLike ? m + n : m - n))",
                                falseClaim: "\(chosenBase)\(sup(m)) \(law == "div" ? "÷" : "×") \(chosenBase)\(sup(n)) = \(chosenBase)\(sup(distinctWrongExponent))",
                                steps: steps)
        }
    }

    /// 平方差与完全平方公式（数值代入）。
    static func squareFormulas(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let x = Int.random(in: 5...15)
        let a = Int.random(in: 2...9)
        let useDifference = Bool.random()
        let expr = useDifference ? "(\(x) + \(a))(\(x) - \(a))" : "(\(x) + \(a))²"
        let answer = useDifference ? x * x - a * a : (x + a) * (x + a)
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.junior.square_formulas.steps".localizedFormat(expr, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = useDifference ? [1, -1, 2].randomElement() ?? 1 : 2 * a * x
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(answer)",
                                falseClaim: "\(expr) = \(answer + max(delta, 1))",
                                steps: steps)
        }
    }

    /// 因式分解：选择/判断考查公式分解，计算题考配方系数 k。
    static func factorization(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        if kind == .calculation {
            let p = Int.random(in: 2...9)
            let linearCoef = 2 * p * (Bool.random() ? 1 : -1)
            let lhs = "x² \(linearCoef >= 0 ? "+" : "-") \(abs(linearCoef))x + k"
            let rhs = "(x \(linearCoef >= 0 ? "+" : "-") \(p))²"
            let answer = p * p
            let text = "quiz.junior.factorization.recipe_text".localizedFormat(lhs, rhs)
            let steps = "quiz.junior.factorization.recipe_steps".localizedFormat(rhs, "\(answer)")
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        }
        let p = Int.random(in: 2...9)
        let usePerfectSquare = Bool.random()
        let polynomial = usePerfectSquare ? "x² + \(2 * p)x + \(p * p)" : "x² - \(p * p)"
        let correct = usePerfectSquare ? "(x + \(p))²" : "(x + \(p))(x - \(p))"
        let text = "quiz.junior.factorization.mcq_text".localizedFormat(polynomial)
        let steps = "quiz.junior.factorization.steps".localizedFormat(polynomial, correct)
        let wrongs = stringDistractors(from: [
            "(x - \(p))²",
            "(x + \(p))²",
            "(x + \(p))(x - \(p))",
            "x(x - \(p * p))"
        ], avoiding: correct)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            let flipped = usePerfectSquare ? "(x - \(p))²" : "(x - \(p))²"
            return judgeProblem(base,
                                trueClaim: "\(polynomial) = \(correct)",
                                falseClaim: "\(polynomial) = \(flipped == correct ? "x(x - \(p * p))" : flipped)",
                                steps: steps)
        }
    }

    /// 三角形内角和与外角。
    static func triangleAngles(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let exterior = Bool.random()
        var a = Int.random(in: exterior ? 30...70 : 25...115)
        var b = Int.random(in: exterior ? 30...70 : 25...115)
        var third = 180 - a - b
        while third < 10 || a == b {
            a = Int.random(in: exterior ? 30...70 : 25...115)
            b = Int.random(in: exterior ? 30...70 : 25...115)
            third = 180 - a - b
        }
        let answer = exterior ? a + b : third
        let key = exterior ? "quiz.junior.triangle_angles.ext_text" : "quiz.junior.triangle_angles.int_text"
        let text = key.localizedFormat(a, b)
        let steps = "quiz.junior.triangle_angles.steps".localizedFormat(a, b, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [5, -5, 10].randomElement() ?? 5
            return judgeProblem(base,
                                trueClaim: "quiz.junior.triangle_angles.judge".localizedFormat(a, b, answer),
                                falseClaim: "quiz.junior.triangle_angles.judge".localizedFormat(a, b, max(answer + delta, 1)),
                                steps: steps)
        }
    }

    /// 一次函数求值 y = kx + b。
    static func linearFunctionEval(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let k = Int.random(in: -6...6)
        var slope = k
        while slope == 0 { slope = Int.random(in: -6...6) }
        let intercept = Int.random(in: -20...20)
        let input = Int.random(in: -6...6)
        let output = slope * input + intercept
        let bTerm = intercept >= 0 ? "+ \(intercept)" : "- \(abs(intercept))"
        let expr = "y = \(slope)x \(bTerm)"
        let text = "quiz.junior.linear_func_eval.text".localizedFormat(expr, input)
        let steps = "quiz.junior.linear_func_eval.steps".localizedFormat(expr, "\(input)", "\(output)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(output)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(output)", distractors: numericDistractors(correct: output), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.linear_func_eval.judge".localizedFormat(expr, input, output),
                                falseClaim: "quiz.junior.linear_func_eval.judge".localizedFormat(expr, input, output + delta),
                                steps: steps)
        }
    }

    /// 整式化简求值：Ax² + Bx + C 在整数点的值。
    static func polynomialEval(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let quadCoef = Int.random(in: 2...5)
        var linearCoef = Int.random(in: -9...9)
        while linearCoef == 0 { linearCoef = Int.random(in: -9...9) }
        let constant = Int.random(in: 1...20)
        let input = Int.random(in: -5...5)
        let answer = quadCoef * input * input + linearCoef * input + constant
        let expr = joinTerms([
            (coefficient: quadCoef, symbol: "x²"),
            (coefficient: linearCoef, symbol: "x"),
            (coefficient: constant, symbol: "")
        ])
        let text = "quiz.junior.polynomial_eval.text".localizedFormat(expr, input)
        let steps = "quiz.junior.polynomial_eval.steps".localizedFormat(expr, "\(input)", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.polynomial_eval.judge".localizedFormat(input, expr, answer),
                                falseClaim: "quiz.junior.polynomial_eval.judge".localizedFormat(input, expr, answer + delta),
                                steps: steps)
        }
    }

    // MARK: - 初三 (junior3)

    /// 二次根式化简 √(a²·b)。计算题考根号外系数（可键入）。
    static func radicalSimplify(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let outside = Int.random(in: 2...6)
        let inside = [2, 3, 5, 6, 7, 10].randomElement() ?? 2
        let radicand = outside * outside * inside
        let simplified = "\(outside)√\(inside)"
        if kind == .calculation {
            let text = "quiz.junior.radical_simplify.coeff_text".localizedFormat("√\(radicand)")
            let steps = "quiz.junior.radical_simplify.steps".localizedFormat("√\(radicand)", simplified)
            return build(base, kind, text: text, calcAnswer: "\(outside)", steps: steps)
        }
        let text = "quiz.junior.radical_simplify.mcq_text".localizedFormat("√\(radicand)")
        let steps = "quiz.junior.radical_simplify.steps".localizedFormat("√\(radicand)", simplified)
        let wrongs = stringDistractors(from: [
            "\(outside * outside)√\(inside)",
            "\(outside)√\(outside * inside)",
            "\(outside * inside)√\(inside)",
            "\(outside + 1)√\(inside)"
        ], avoiding: simplified)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: simplified, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "√\(radicand) = \(simplified)",
                                falseClaim: "√\(radicand) = \(outside * outside)√\(inside)",
                                steps: steps)
        }
    }

    /// 一元二次方程 ax² + bx + c = 0（构造整数根），求较大的根。
    static func quadraticRoots(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var larger = Int.random(in: -7...7)
        var smaller = Int.random(in: -7...7)
        while larger == 0 || smaller == 0 || larger == smaller {
            larger = Int.random(in: -7...7)
            smaller = Int.random(in: -7...7)
        }
        if larger < smaller { swap(&larger, &smaller) }
        let leading = Int.random(in: 1...3)
        let linearCoef = -leading * (larger + smaller)
        let constant = leading * larger * smaller
        let equation = "\(joinTerms([(coefficient: leading, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")])) = 0"
        let text = "quiz.junior.quadratic_roots.text".localizedFormat(equation)
        let steps = "quiz.junior.quadratic_roots.steps".localizedFormat(equation, "x₁ = \(larger)，x₂ = \(smaller)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(larger)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(larger)", distractors: numericDistractors(correct: larger), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.quadratic_roots.judge".localizedFormat(equation, larger),
                                falseClaim: "quiz.junior.quadratic_roots.judge".localizedFormat(equation, larger + delta),
                                steps: steps)
        }
    }

    /// 根的判别式 Δ = b² - 4ac。
    static func discriminantValue(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var leading = Int.random(in: 1...3)
        var linearCoef = Int.random(in: -12...12)
        var constant = Int.random(in: -12...12)
        while linearCoef == 0 || constant == 0 || leading * constant * 4 == linearCoef * linearCoef {
            leading = Int.random(in: 1...3)
            linearCoef = Int.random(in: -12...12)
            constant = Int.random(in: -12...12)
        }
        let discriminant = linearCoef * linearCoef - 4 * leading * constant
        let equation = "\(joinTerms([(coefficient: leading, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")])) = 0"
        let steps = "quiz.junior.discriminant.steps".localizedFormat(equation, "\(discriminant)")
        if kind == .judge {
            return judgeProblem(base,
                                trueClaim: "quiz.junior.discriminant.judge_two_distinct".localizedFormat(equation),
                                falseClaim: "quiz.junior.discriminant.judge_no_root".localizedFormat(equation),
                                steps: steps)
        }
        let text = "quiz.junior.discriminant.text".localizedFormat(equation)
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(discriminant)", steps: steps)
        default:
            return choiceProblem(base, text: text, correct: "\(discriminant)", distractors: numericDistractors(correct: discriminant), steps: steps)
        }
    }

    /// 韦达定理：x₁+x₂ 或 x₁·x₂。
    static func vietaFormulas(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var larger = Int.random(in: -7...7)
        var smaller = Int.random(in: -7...7)
        while larger == 0 || smaller == 0 || larger == smaller {
            larger = Int.random(in: -7...7)
            smaller = Int.random(in: -7...7)
        }
        let leading = Int.random(in: 1...3)
        let linearCoef = -leading * (larger + smaller)
        let constant = leading * larger * smaller
        let askSum = Bool.random()
        let answer = askSum ? larger + smaller : larger * smaller
        let target = askSum ? "x₁ + x₂" : "x₁ · x₂"
        let equation = "\(joinTerms([(coefficient: leading, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")])) = 0"
        let text = "quiz.junior.vieta.text".localizedFormat(equation, target)
        let steps = "quiz.junior.vieta.steps".localizedFormat(target, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.vieta.judge".localizedFormat(equation, target, answer),
                                falseClaim: "quiz.junior.vieta.judge".localizedFormat(equation, target, answer + delta),
                                steps: steps)
        }
    }

    /// 二次函数对称轴：y = ax² + bx + c（b 为偶数保证 x = h 为整数）。
    static func parabolaAxis(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var axis = Int.random(in: -6...6)
        while axis == 0 { axis = Int.random(in: -6...6) }
        let magnitude = Int.random(in: 1...3)
        let sign = Bool.random() ? 1 : -1
        let leading = sign * magnitude
        let linearCoef = -2 * leading * axis
        let constant = Int.random(in: -10...10)
        let expr = joinTerms([(coefficient: leading, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")])
        let text = "quiz.junior.parabola_axis.text".localizedFormat(expr)
        let steps = "quiz.junior.parabola_axis.steps".localizedFormat(expr, "x = \(axis)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(axis)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(axis)", distractors: numericDistractors(correct: axis), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.junior.parabola_axis.judge".localizedFormat(expr, "x = \(axis)"),
                                falseClaim: "quiz.junior.parabola_axis.judge".localizedFormat(expr, "x = \(axis + delta)"),
                                steps: steps)
        }
    }

    /// 弧长与扇形面积（以弧长的 π 系数呈现）。计算题反向求半径。
    static func arcLengthSector(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let angles = [30, 60, 90, 120, 135, 150, 180, 240, 270]
        var angle = 180
        var radius = Int.random(in: 2...12)
        var coeff = radius
        for _ in 0..<100 {
            angle = angles.randomElement() ?? 180
            radius = Int.random(in: 2...12)
            if (angle * radius) % 180 == 0 {
                coeff = angle * radius / 180
                break
            }
        }
        if kind == .calculation {
            let text = "quiz.junior.arc_sector.inverse_text".localizedFormat(coeff, angle)
            let steps = "quiz.junior.arc_sector.steps".localizedFormat("\(coeff)π", "\(angle)", "\(radius)")
            return build(base, kind, text: text, calcAnswer: "\(radius)", steps: steps)
        }
        let text = "quiz.junior.arc_sector.forward_text".localizedFormat(radius, angle)
        let correct = "\(coeff)π"
        let steps = "quiz.junior.arc_sector.steps".localizedFormat(correct, "\(angle)", "\(radius)")
        let wrongs = stringDistractors(from: [
            "\(coeff + 1)π",
            "\(coeff * 2)π",
            "\(max(coeff - 1, 1))π",
            "\(radius)π"
        ], avoiding: correct)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "quiz.junior.arc_sector.judge".localizedFormat(radius, angle, correct),
                                falseClaim: "quiz.junior.arc_sector.judge".localizedFormat(radius, angle, "\(coeff * 2)π"),
                                steps: steps)
        }
    }

    // MARK: - 高一 (senior1)

    /// 集合交并运算。
    static func setOperations(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let pool = Array(1...9).shuffled()
        let sharedCount = Int.random(in: 1...2)
        let shared = Array(pool.prefix(sharedCount))
        let rest = Array(pool.dropFirst(sharedCount))
        let aOnly = Array(rest.prefix(2))
        let bOnly = Array(rest.dropFirst(2).prefix(2))
        let setA = (shared + aOnly).sorted()
        let setB = (shared + bOnly).sorted()
        let intersection = shared.sorted()
        let unionSet = (shared + aOnly + bOnly).sorted()

        let isIntersection = Bool.random()
        let result = isIntersection ? intersection : unionSet
        let opSymbol = isIntersection ? "A∩B" : "A∪B"

        func setString(_ values: [Int]) -> String {
            return "{" + values.map(String.init).joined(separator: ", ") + "}"
        }

        let steps = "quiz.senior.set_ops.steps".localizedFormat(setString(setA), setString(setB), opSymbol, setString(result))

        if kind == .calculation {
            let text = "quiz.senior.set_ops.count_text".localizedFormat(setString(setA), setString(setB), opSymbol)
            return build(base, kind, text: text, calcAnswer: "\(result.count)", steps: steps)
        }

        var mutated = result
        mutated.removeLast()
        if let extra = (1...9).first(where: { !mutated.contains($0) }) {
            mutated.append(extra)
            mutated.sort()
        }
        let correct = setString(result)
        let wrongs = stringDistractors(from: [
            setString(isIntersection ? unionSet : intersection),
            setString(mutated),
            setString(result.map { $0 }),
            setString(Array((result.dropFirst()) ).sorted())
        ], avoiding: correct)
        let text = "quiz.senior.set_ops.text".localizedFormat("A = \(setString(setA))", "B = \(setString(setB))", opSymbol)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "\(opSymbol) = \(correct)",
                                falseClaim: "\(opSymbol) = \(wrongs.first ?? setString(mutated))",
                                steps: steps)
        }
    }

    /// 函数定义域：√(x−a) 与 1/(x−a) 两种模型。
    static func functionDomain(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let sqrtModel = Bool.random()
        let bound = Int.random(in: 1...9)
        let expr = sqrtModel ? "f(x) = √(x - \(bound))" : "f(x) = 1/(x - \(bound))"
        let steps = "quiz.senior.domain.steps".localizedFormat(expr, "\(bound)")

        if kind == .calculation {
            // √ 模型问定义域最小值，分式模型问取不到的值 —— 都是 bound 本身。
            let text = "quiz.senior.domain.boundary_text".localizedFormat(expr)
            return build(base, kind, text: text, calcAnswer: "\(bound)", steps: steps)
        }

        let text = "quiz.senior.domain.text".localizedFormat(expr)
        if sqrtModel {
            let correct = "[\(bound), +∞)"
            let wrongs = stringDistractors(from: [
                "(-∞, \(bound)]",
                "(\(bound), +∞)",
                "[-\(bound), +∞)",
                "[0, +∞)"
            ], avoiding: correct)
            switch kind {
            case .choice:
                return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
            default:
                return judgeProblem(base,
                                    trueClaim: "quiz.senior.domain.judge_sqrt".localizedFormat(expr, correct),
                                    falseClaim: "quiz.senior.domain.judge_sqrt".localizedFormat(expr, "(-∞, \(bound)]"),
                                    steps: steps)
            }
        } else {
            let correct = "x ≠ \(bound)"
            let wrongs = stringDistractors(from: [
                "x ≠ -\(bound)",
                "x ≠ \(bound + 1)",
                "x ≥ \(bound)",
                "x ≤ \(bound)"
            ], avoiding: correct)
            switch kind {
            case .choice:
                return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
            default:
                return judgeProblem(base,
                                    trueClaim: "quiz.senior.domain.judge_fraction".localizedFormat(expr, correct),
                                    falseClaim: "quiz.senior.domain.judge_fraction".localizedFormat(expr, "x ≠ -\(bound)"),
                                    steps: steps)
            }
        }
    }

    /// 函数求值 f(x) = Ax² + Bx + C。
    static func functionEvaluation(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let quadCoef = Int.random(in: 1...4)
        var linearCoef = Int.random(in: -9...9)
        while linearCoef == 0 { linearCoef = Int.random(in: -9...9) }
        let constant = Int.random(in: -9...9)
        let input = Int.random(in: -4...4)
        let answer = quadCoef * input * input + linearCoef * input + constant
        let expr = "f(x) = \(joinTerms([(coefficient: quadCoef, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")]))"
        let text = "quiz.senior.func_eval.text".localizedFormat(expr, input)
        let steps = "quiz.senior.func_eval.steps".localizedFormat(expr, "\(input)", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.func_eval.judge".localizedFormat(expr, input, answer),
                                falseClaim: "quiz.senior.func_eval.judge".localizedFormat(expr, input, answer + delta),
                                steps: steps)
        }
    }

    /// 指数运算：同底数幂乘除链或幂的乘方。
    static func exponentRules(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let chosenBase = Bool.random() ? 2 : 3
        let chain = Bool.random()
        var m = 2, n = 2, p = 2
        var exponent = 2
        var expr = ""
        if chain {
            m = Int.random(in: 2...5)
            n = Int.random(in: 2...5)
            p = Int.random(in: 2...5)
            exponent = m + n - p
            while exponent < 1 || exponent > 8 {
                m = Int.random(in: 2...5)
                n = Int.random(in: 2...5)
                p = Int.random(in: 2...5)
                exponent = m + n - p
            }
            expr = "\(chosenBase)\(sup(m)) × \(chosenBase)\(sup(n)) ÷ \(chosenBase)\(sup(p))"
        } else {
            m = Int.random(in: 2...3)
            n = Int.random(in: 2...3)
            while m * n > 8 {
                m = Int.random(in: 2...3)
                n = Int.random(in: 2...3)
            }
            exponent = m * n
            expr = "(\(chosenBase)\(sup(m)))\(sup(n))"
        }
        let value = powInt(chosenBase, exponent)
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.senior.exponent_rules.steps".localizedFormat(expr, "\(value)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(value)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(value)", distractors: numericDistractors(correct: value), steps: steps)
        case .judge:
            // Non-chain collides at (m, n) = (2, 2) where m*n == m+n == 4; bump so
            // the "wrong" claim can never coincide with the true exponent.
            var wrongExp = chain ? m * n : m + n
            let claimExp = chain ? m + n : m * n
            if wrongExp == claimExp { wrongExp = claimExp + 1 }
            let core = chain ? "\(chosenBase)\(sup(m)) × \(chosenBase)\(sup(n)) ÷ \(chosenBase)\(sup(p))" : "(\(chosenBase)\(sup(m)))\(sup(n))"
            return judgeProblem(base,
                                trueClaim: "\(core) = \(chosenBase)\(sup(max(claimExp - (chain ? p : 0), 1)))",
                                falseClaim: "\(core) = \(chosenBase)\(sup(max(wrongExp, 2)))",
                                steps: steps)
        }
    }

    /// 对数运算：单值或 log_a(M) + log_a(N)。
    static func logarithmRules(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var table: [(baseValue: Int, argument: Int, exponent: Int)] = []
        for logBase in [2, 3, 4, 5] {
            for e in 2...6 {
                let value = powInt(logBase, e)
                if value <= 1000 {
                    table.append((logBase, value, e))
                }
            }
        }
        let row = table.randomElement() ?? (2, 8, 3)
        let useSum = Bool.random()
        var expr = ""
        var answer = row.exponent
        if useSum {
            let e1 = Int.random(in: 1...(max(row.exponent - 1, 1)))
            let e2 = row.exponent - e1
            let u = powInt(row.baseValue, e1)
            let w = powInt(row.baseValue, e2)
            expr = "log\(sub(row.baseValue))\(u) + log\(sub(row.baseValue))\(w)"
        } else {
            expr = "log\(sub(row.baseValue))\(row.argument)"
        }
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.senior.log_rules.steps".localizedFormat(expr, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(answer)",
                                falseClaim: "\(expr) = \(max(answer + delta, 1))",
                                steps: steps)
        }
    }

    /// 特殊角三角函数值（仅选择/判断：分数答案无法用数字键盘录入）。
    static func specialTrigValues(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let facts: [(label: String, value: String)] = [
            ("sin30°", "1/2"), ("cos30°", "√3/2"), ("tan30°", "√3/3"),
            ("sin45°", "√2/2"), ("cos45°", "√2/2"), ("tan45°", "1"),
            ("sin60°", "√3/2"), ("cos60°", "1/2"), ("tan60°", "√3")
        ]
        let pool = ["1/2", "√2/2", "√3/2", "√3/3", "√3", "1", "2"]
        let fact = facts.randomElement() ?? facts[0]
        let text = "quiz.senior.trig_special.text".localizedFormat(fact.label)
        let steps = "quiz.senior.trig_special.steps".localizedFormat(fact.label, fact.value)
        let wrongPool = pool.filter { $0 != fact.value }.shuffled()
        switch kind {
        case .choice:
            let distractors = stringDistractors(from: wrongPool, avoiding: fact.value)
            return choiceProblem(base, text: text, correct: fact.value, distractors: distractors, steps: steps)
        default:
            let wrong = wrongPool.first ?? "1"
            return judgeProblem(base,
                                trueClaim: "\(fact.label) = \(fact.value)",
                                falseClaim: "\(fact.label) = \(wrong)",
                                steps: steps)
        }
    }

    // MARK: - 高二 (senior2)

    /// 等差数列通项 an 或前 n 项和 Sn。
    static func arithmeticSequence(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let firstTerm = Int.random(in: 1...10)
        let difference = Int.random(in: 2...9)
        let n = Int.random(in: 5...12)
        let nth = firstTerm + (n - 1) * difference
        let sum = n * (2 * firstTerm + (n - 1) * difference) / 2
        let askSum = Bool.random()
        let answer = askSum ? sum : nth
        let key = askSum ? "quiz.senior.ap_sum.sum_text" : "quiz.senior.ap_sum.term_text"
        let text = key.localizedFormat(firstTerm, difference, n)
        let steps = "quiz.senior.ap_sum.steps".localizedFormat("\(firstTerm)", "\(difference)", "\(n)", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, difference].randomElement() ?? 1
            let claimKey = askSum ? "quiz.senior.ap_sum.judge_sum" : "quiz.senior.ap_sum.judge_term"
            return judgeProblem(base,
                                trueClaim: claimKey.localizedFormat(firstTerm, difference, n, answer),
                                falseClaim: claimKey.localizedFormat(firstTerm, difference, n, answer + delta),
                                steps: steps)
        }
    }

    /// 等比数列通项 an 或前 n 项和 Sn。
    static func geometricSequence(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let firstTerm = Int.random(in: 1...5)
        let ratio = Int.random(in: 2...3)
        let n = Int.random(in: 3...7)
        let nth = firstTerm * powInt(ratio, n - 1)
        let sum = firstTerm * (powInt(ratio, n) - 1) / (ratio - 1)
        let askSum = Bool.random()
        let answer = askSum ? sum : nth
        let key = askSum ? "quiz.senior.gp_sum.sum_text" : "quiz.senior.gp_sum.term_text"
        let text = key.localizedFormat(firstTerm, ratio, n)
        let steps = "quiz.senior.gp_sum.steps".localizedFormat("\(firstTerm)", "\(ratio)", "\(n)", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [firstTerm, ratio, 1].randomElement() ?? 1
            let claimKey = askSum ? "quiz.senior.gp_sum.judge_sum" : "quiz.senior.gp_sum.judge_term"
            return judgeProblem(base,
                                trueClaim: claimKey.localizedFormat(firstTerm, ratio, n, answer),
                                falseClaim: claimKey.localizedFormat(firstTerm, ratio, n, answer + delta),
                                steps: steps)
        }
    }

    /// 复数四则运算。计算题问结果实部/虚部（可键入），选择/判断给完整复数。
    static func complexNumbers(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        func complexStr(_ re: Int, _ im: Int) -> String {
            let imPart = im < 0 ? " - \(abs(im))i" : " + \(im)i"
            return "\(re)\(imPart)"
        }

        if kind == .calculation {
            let isAddition = Bool.random()
            let a = Int.random(in: 1...5)
            let b = Int.random(in: 1...5)
            let c = Int.random(in: 1...5)
            var d = Int.random(in: 1...5)
            var real = isAddition ? a + c : a - c
            var imag = isAddition ? b + d : b - d
            while imag == 0 {
                d = Int.random(in: 1...5)
                imag = isAddition ? b + d : b - d
            }
            let z1 = complexStr(a, b)
            let z2 = complexStr(c, d)
            let askReal = Bool.random()
            real = isAddition ? a + c : a - c
            let answer = askReal ? real : imag
            let partLabel = askReal ? "quiz.senior.complex_calc.real_part".localized : "quiz.senior.complex_calc.imag_part".localized
            let op = isAddition ? "+" : "-"
            let text = "quiz.senior.complex_calc.part_text".localizedFormat(z1, z2, op, partLabel)
            let steps = "quiz.senior.complex_calc.steps".localizedFormat("\(z1)", "\(z2)", "\(op)", complexStr(real, imag))
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        }

        let isMultiplication = Bool.random()
        var a = 1, b = 1, c = 1, d = 1
        var real = 0, imag = 0
        for _ in 0..<50 {
            a = Int.random(in: 1...3)
            b = Int.random(in: 1...3)
            c = Int.random(in: 1...3)
            d = Int.random(in: 1...3)
            if isMultiplication {
                real = a * c - b * d
                imag = a * d + b * c
            } else {
                real = a + c
                imag = b + d
            }
            if real > 0 && imag > 0 { break }
        }
        let z1 = complexStr(a, b)
        let z2 = complexStr(c, d)
        let op = isMultiplication ? "×" : "+"
        let correct = complexStr(real, imag)
        let expr = "(\(z1)) \(op) (\(z2))"
        let text = "quiz.calc.template".localizedFormat(expr)
        let steps = "quiz.senior.complex_calc.steps".localizedFormat("\(z1)", "\(z2)", "\(op)", correct)
        let wrongs = stringDistractors(from: [
            complexStr(imag, real),
            complexStr(real + 1, imag),
            complexStr(real, imag + 1),
            complexStr(real, -imag)
        ], avoiding: correct)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "\(expr) = \(correct)",
                                falseClaim: "\(expr) = \(complexStr(imag, real))",
                                steps: steps)
        }
    }

    /// 平面向量数量积与模。
    static func vectorDotProduct(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let modulusPairs = [(3, 4), (6, 8), (5, 12), (9, 12), (8, 15), (7, 24)]
        let askModulus = kind == .calculation ? Bool.random() : false
        if askModulus {
            let pair = modulusPairs.randomElement() ?? (3, 4)
            let hypotenuse = Int(Double(pair.0 * pair.0 + pair.1 * pair.1).squareRoot().rounded())
            let vec = "a = (\(pair.0), \(pair.1))"
            let text = "quiz.senior.dot_product.mod_text".localizedFormat(vec)
            let steps = "quiz.senior.dot_product.mod_steps".localizedFormat(vec, "\(hypotenuse)")
            switch kind {
            case .calculation:
                return build(base, kind, text: text, calcAnswer: "\(hypotenuse)", steps: steps)
            case .choice:
                return choiceProblem(base, text: text, correct: "\(hypotenuse)", distractors: numericDistractors(correct: hypotenuse), steps: steps)
            default:
                return judgeProblem(base,
                                    trueClaim: "|a| = \(hypotenuse)",
                                    falseClaim: "|a| = \(pair.0 + pair.1)",
                                    steps: steps)
            }
        }

        let x1 = Int.random(in: -6...6)
        var y1 = Int.random(in: -6...6)
        let x2 = Int.random(in: -6...6)
        var y2 = Int.random(in: -6...6)
        while y1 == 0 || y2 == 0 {
            y1 = Int.random(in: -6...6)
            y2 = Int.random(in: -6...6)
        }
        let answer = x1 * x2 + y1 * y2
        let va = "a = (\(x1), \(y1))"
        let vb = "b = (\(x2), \(y2))"
        let text = "quiz.senior.dot_product.dot_text".localizedFormat(va, vb)
        let steps = "quiz.senior.dot_product.dot_steps".localizedFormat(va, vb, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.dot_product.judge".localizedFormat(va, vb, answer),
                                falseClaim: "quiz.senior.dot_product.judge".localizedFormat(va, vb, answer + delta),
                                steps: steps)
        }
    }

    /// 古典概型概率（分数答案无法键入，仅选择/判断）。
    static func classicalProbability(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        struct Scenario {
            let description: String
            let rawNumerator: Int
            let rawDenominator: Int
            let reducedNumerator: Int
            let reducedDenominator: Int
        }
        func gcd(_ a: Int, _ b: Int) -> Int {
            return b == 0 ? a : gcd(b, a % b)
        }
        func scenario(_ description: String, numerator: Int, denominator: Int) -> Scenario {
            let divisor = gcd(numerator, denominator)
            return Scenario(description: description,
                            rawNumerator: numerator,
                            rawDenominator: denominator,
                            reducedNumerator: numerator / divisor,
                            reducedDenominator: denominator / divisor)
        }
        let scenarios: [Scenario]
        let bagRed = Int.random(in: 1...5)
        let bagWhite = Int.random(in: 1...5)
        scenarios = [
            scenario("quiz.senior.classical_prob.dice_even".localized, numerator: 3, denominator: 6),
            scenario("quiz.senior.classical_prob.dice_gt4".localized, numerator: 2, denominator: 6),
            scenario("quiz.senior.classical_prob.bag_red".localizedFormat(bagRed, bagWhite), numerator: bagRed, denominator: bagRed + bagWhite)
        ]
        let picked = scenarios.randomElement() ?? scenarios[0]
        let correct = "\(picked.reducedNumerator)/\(picked.reducedDenominator)"
        let text = "quiz.senior.classical_prob.text".localizedFormat(picked.description)
        let steps = "quiz.senior.classical_prob.steps".localizedFormat(picked.description, "\(picked.rawNumerator)", "\(picked.rawDenominator)", correct)
        let wrongs = stringDistractors(from: [
            "\(picked.rawNumerator)/\(picked.rawDenominator)",
            "\(picked.reducedNumerator + 1)/\(picked.reducedDenominator)",
            "\(picked.reducedDenominator - picked.reducedNumerator)/\(picked.reducedDenominator)",
            "\(picked.reducedNumerator)/\(picked.reducedDenominator + 1)"
        ], avoiding: correct)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "quiz.senior.classical_prob.judge".localizedFormat(picked.description, correct),
                                falseClaim: "quiz.senior.classical_prob.judge".localizedFormat(picked.description, wrongs.first ?? "1/2"),
                                steps: steps)
        }
    }

    /// 导数值：(xⁿ)' 在整数点。
    static func derivativePowerRule(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let power = Int.random(in: 2...5)
        let point = Int.random(in: 1...5)
        let answer = power * powInt(point, power - 1)
        let expr = point == 1 ? "x" : "x\(sup(power))"
        let text = "quiz.senior.derivative_value.text".localizedFormat(expr, point)
        let steps = "quiz.senior.derivative_value.steps".localizedFormat("f(x) = \(expr)", "\(point)", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, point].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.derivative_value.judge".localizedFormat(expr, point, answer),
                                falseClaim: "quiz.senior.derivative_value.judge".localizedFormat(expr, point, max(answer + delta, 1)),
                                steps: steps)
        }
    }

    // MARK: - 高三 (senior3)

    /// 排列数 A(n,m) 与组合数 C(n,m)。
    static func permutationCombination(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let n = Int.random(in: 5...9)
        let k = Int.random(in: 2...min(4, n - 2))
        let askPermutation = Bool.random()
        var answer = 1
        if askPermutation {
            for i in 0..<k {
                answer *= (n - i)
            }
        } else {
            answer = combinations(n, k)
        }
        let key = askPermutation ? "quiz.senior.perm_combo.perm_text" : "quiz.senior.perm_combo.combo_text"
        let text = key.localizedFormat(n, k)
        let steps = "quiz.senior.perm_combo.steps".localizedFormat("\(n)", "\(k)", askPermutation ? "A" : "C", "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let other = askPermutation ? combinations(n, k) : {
                var result = 1
                for i in 0..<k { result *= (n - i) }
                return result
            }()
        let claimKey = askPermutation ? "quiz.senior.perm_combo.judge_perm" : "quiz.senior.perm_combo.judge_combo"
        return judgeProblem(base,
                            trueClaim: claimKey.localizedFormat(n, k, answer),
                            falseClaim: claimKey.localizedFormat(n, k, other),
                            steps: steps)
        }
    }

    /// 二项式系数：(x+y)ⁿ 展开式中指定项系数。
    static func binomialCoefficient(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let n = Int.random(in: 4...8)
        let k = Int.random(in: 1...(n - 1))
        let answer = combinations(n, k)
        let expr = "(x + y)\(sup(n))"
        let term = "x\(sup(n - k))y\(sup(k))"
        let text = "quiz.senior.binomial_coeff.text".localizedFormat(expr, term)
        let steps = "quiz.senior.binomial_coeff.steps".localizedFormat(expr, term, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.binomial_coeff.judge".localizedFormat(expr, term, answer),
                                falseClaim: "quiz.senior.binomial_coeff.judge".localizedFormat(expr, term, answer + delta),
                                steps: steps)
        }
    }

    /// 正弦/余弦定理解三角形：已知两边及夹角余弦（特殊值），求第三边。
    static func cosineRule(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        var sideB = 0, sideC = 0, sideA = 0
        var cosLabel = "1/2"
        for _ in 0..<200 {
            sideB = Int.random(in: 2...12)
            sideC = Int.random(in: 2...12)
            let option = [(1.0, "1/2"), (-1.0, "-1/2"), (0.0, "0")].randomElement() ?? (1.0, "1/2")
            let squared = Double(sideB * sideB + sideC * sideC) - 2.0 * Double(sideB * sideC) * option.0
            let root = Int(squared.rounded())
            if squared == Double(root * root), root >= 1 {
                sideA = root
                cosLabel = option.1
                break
            }
        }
        if sideA == 0 {
            sideB = 5
            sideC = 5
            sideA = 5
            cosLabel = "1/2"
        }
        let text = "quiz.senior.cosine_rule.text".localizedFormat(sideB, sideC, cosLabel)
        let steps = "quiz.senior.cosine_rule.steps".localizedFormat("\(sideB)", "\(sideC)", cosLabel, "\(sideA)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(sideA)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(sideA)", distractors: numericDistractors(correct: sideA), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.cosine_rule.judge".localizedFormat(sideB, sideC, cosLabel, sideA),
                                falseClaim: "quiz.senior.cosine_rule.judge".localizedFormat(sideB, sideC, cosLabel, max(sideA + delta, 1)),
                                steps: steps)
        }
    }

    /// 圆的标准方程：圆心与半径。计算题求半径。
    static func circleEquation(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let centerX = (Bool.random() ? 1 : -1) * Int.random(in: 1...6)
        let centerY = (Bool.random() ? 1 : -1) * Int.random(in: 1...6)
        let radius = Int.random(in: 2...9)

        func eqString(_ h: Int, _ k: Int, _ r: Int) -> String {
            let xTerm = h >= 0 ? "(x - \(h))²" : "(x + \(abs(h)))²"
            let yTerm = k >= 0 ? "(y - \(k))²" : "(y + \(abs(k)))²"
            return "\(xTerm) + \(yTerm) = \(r * r)"
        }

        let equation = eqString(centerX, centerY, radius)
        let centerLabel = "(\(centerX), \(centerY))"
        let steps = "quiz.senior.circle_eq.steps".localizedFormat(equation, centerLabel, "\(radius)")

        if kind == .calculation {
            let text = "quiz.senior.circle_eq.radius_text".localizedFormat(equation)
            return build(base, kind, text: text, calcAnswer: "\(radius)", steps: steps)
        }

        let text = "quiz.senior.circle_eq.mcq_text".localizedFormat(equation)
        func centerRadius(_ cx: Int, _ cy: Int, _ r: Int) -> String {
            return "quiz.senior.circle_eq.center_radius".localizedFormat("(\(cx), \(cy))", r)
        }
        let correct = centerRadius(centerX, centerY, radius)
        let wrongs = stringDistractors(from: [
            centerRadius(centerY, centerX, radius),
            centerRadius(-centerX, centerY, radius),
            centerRadius(centerX, centerY, max(radius - 1, 1)),
            centerRadius(centerX, centerY, radius + 1)
        ], avoiding: correct)
        switch kind {
        case .choice:
            return choiceProblem(base, text: text, correct: correct, distractors: wrongs, steps: steps)
        default:
            return judgeProblem(base,
                                trueClaim: "quiz.senior.circle_eq.judge".localizedFormat(equation, centerLabel, radius),
                                falseClaim: "quiz.senior.circle_eq.judge".localizedFormat(equation, "(\(-centerX), \(centerY))", radius),
                                steps: steps)
        }
    }

    /// 切线斜率（导数几何意义）：抛物线在某点的切线斜率。
    static func tangentSlope(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let quadCoef = Int.random(in: 1...4)
        var linearCoef = Int.random(in: -8...8)
        while linearCoef == 0 { linearCoef = Int.random(in: -8...8) }
        let constant = Int.random(in: -9...9)
        let point = Int.random(in: -4...4)
        let slope = 2 * quadCoef * point + linearCoef
        let expr = joinTerms([(coefficient: quadCoef, symbol: "x²"), (coefficient: linearCoef, symbol: "x"), (coefficient: constant, symbol: "")])
        let text = "quiz.senior.tangent_slope.text".localizedFormat(expr, point)
        let steps = "quiz.senior.tangent_slope.steps".localizedFormat(expr, "\(point)", "\(slope)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(slope)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(slope)", distractors: numericDistractors(correct: slope), steps: steps)
        case .judge:
            let delta = [1, -1, 2].randomElement() ?? 1
            return judgeProblem(base,
                                trueClaim: "quiz.senior.tangent_slope.judge".localizedFormat(expr, point, slope),
                                falseClaim: "quiz.senior.tangent_slope.judge".localizedFormat(expr, point, slope + delta),
                                steps: steps)
        }
    }

    /// 二项分布期望 E(X) = np（保证 np 为整数）。
    static func binomialExpectation(_ base: QuizBase, _ kind: QuizProblem.Kind) -> QuizProblem {
        let denominator = [2, 4, 5].randomElement() ?? 2
        let numerator = Int.random(in: 1..<(denominator))
        let multiplier = Int.random(in: 1...3)
        let trials = denominator * multiplier
        let answer = numerator * multiplier
        let probability = "\(numerator)/\(denominator)"
        let text = "quiz.senior.binomial_expectation.text".localizedFormat(trials, probability)
        let steps = "quiz.senior.binomial_expectation.steps".localizedFormat("\(trials)", probability, "\(answer)")
        switch kind {
        case .calculation:
            return build(base, kind, text: text, calcAnswer: "\(answer)", steps: steps)
        case .choice:
            return choiceProblem(base, text: text, correct: "\(answer)", distractors: numericDistractors(correct: answer), steps: steps)
        case .judge:
            // answer == 1 with a -1 delta would land back on 1 via the clamp —
            // force a distinct value so the false claim is never the truth.
            var wrongValue = max(answer + ([1, -1].randomElement() ?? 1), 1)
            if wrongValue == answer { wrongValue = answer + 1 }
            return judgeProblem(base,
                                trueClaim: "quiz.senior.binomial_expectation.judge".localizedFormat(trials, probability, answer),
                                falseClaim: "quiz.senior.binomial_expectation.judge".localizedFormat(trials, probability, wrongValue),
                                steps: steps)
        }
    }
}
