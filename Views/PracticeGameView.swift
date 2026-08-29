import SwiftUI

/// Full-screen practice session for junior/senior students.
///
/// Renders the three quiz kinds (choice grid, 对/错 buttons, numeric keypad entry),
/// shows explanations after wrong answers, and ends with a star-rated summary.
struct PracticeGameView: View {
    @ObservedObject var viewModel: PracticeViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var calculationInput: String = ""
    @State private var isNegativeInput: Bool = false

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // MARK: - Body
    var body: some View {
        Group {
            if viewModel.gameCompleted {
                summaryView
            } else if let problem = viewModel.currentProblem {
                gameBody(for: problem)
            } else {
                // No problems could be generated; back out gracefully.
                Color(UIColor.systemGroupedBackground)
                    .onAppear { dismiss() }
            }
        }
        .background(Color(UIColor.systemGroupedBackground))
        .onAppear { viewModel.start() }
        .onReceive(timer) { _ in viewModel.decrementTimer() }
        .onChange(of: viewModel.currentIndex) { _ in clearInputs() }
    }

    // MARK: - Game Body

    private func gameBody(for problem: QuizProblem) -> some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(spacing: .adaptivePadding) {
                    questionCard(for: problem)
                    inputSection(for: problem)

                    if viewModel.awaitingNext {
                        feedbackPanel(for: problem)
                    }

                    Spacer(minLength: .adaptivePadding)
                }
                .padding(.adaptivePadding)
            }
        }
    }

    private var header: some View {
        HStack {
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.down")
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.primary)
                    .padding(8)
            }
            .accessibilityIdentifier("practiceExitButton")
            .buttonStyle(.plain)

            Spacer()

            Text(viewModel.progressText)
                .font(.adaptiveBody())
                .foregroundStyle(.secondary)

            Spacer()

            Text(viewModel.scoreText)
                .font(.adaptiveBody())
                .foregroundStyle(Color.primaryBlue)

            Text(timeString(viewModel.timeRemaining))
                .font(.adaptiveBody())
                .foregroundStyle(viewModel.timeRemaining <= 60 ? Color.error : .secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, .adaptivePadding)
        .padding(.vertical, 8)
        .background(Color(UIColor.secondarySystemGroupedBackground))
    }

    private func questionCard(for problem: QuizProblem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(problem.kind.localizedName)
                .font(.adaptiveCaption())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.primaryBlue)
                .cornerRadius(.adaptiveCornerRadius)

            Text(problem.questionText)
                .font(.adaptiveTitle())
                .foregroundStyle(Color.adaptiveText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.adaptivePadding)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(.adaptiveCornerRadius * 1.5)
    }

    // MARK: - Input Sections

    @ViewBuilder
    private func inputSection(for problem: QuizProblem) -> some View {
        switch problem.kind {
        case .choice:
            choiceGrid(for: problem)
        case .judge:
            judgeButtons
        case .calculation:
            calculationEntry
        }
    }

    private func choiceGrid(for problem: QuizProblem) -> some View {
        let choices = problem.choices ?? []
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(choices.indices, id: \.self) { index in
                Button(action: { viewModel.submitChoice(index) }) {
                    Text(choices[index])
                        .font(.adaptiveBody())
                        .foregroundStyle(Color.adaptiveText)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(.adaptiveCornerRadius)
                        .overlay(
                            RoundedRectangle(cornerRadius: .adaptiveCornerRadius)
                                .stroke(Color.primaryBlue.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.awaitingNext)
                .accessibilityIdentifier("practiceChoiceButton_\(index)")
            }
        }
    }

    private var judgeButtons: some View {
        HStack(spacing: 16) {
            Button(action: { viewModel.submitJudge(true) }) {
                Label("practice.true".localized, systemImage: "checkmark.circle.fill")
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.success)
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.awaitingNext)
            .accessibilityIdentifier("practiceJudgeTrueButton")

            Button(action: { viewModel.submitJudge(false) }) {
                Label("practice.false".localized, systemImage: "xmark.circle.fill")
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.error)
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.awaitingNext)
            .accessibilityIdentifier("practiceJudgeFalseButton")
        }
    }

    private var calculationEntry: some View {
        HStack(spacing: 12) {
            Button(action: { isNegativeInput.toggle() }) {
                Text(isNegativeInput ? "-1" : "+/-")
                    .font(.adaptiveHeadline())
                    .foregroundStyle(Color.primaryBlue)
                    .frame(width: 56)
                    .frame(minHeight: 52)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("practice.negative_toggle".localized)
            .accessibilityIdentifier("practiceNegativeButton")

            TextField("", text: $calculationInput)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.adaptiveTitle())
                .foregroundStyle(Color.adaptiveText)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(.adaptiveCornerRadius)
                .disabled(viewModel.awaitingNext)
                .accessibilityIdentifier("practiceCalculationField")

            Button(action: submitCalculation) {
                Text("practice.submit".localized)
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 52)
                    .background(canSubmitCalculation ? Color.primaryBlue : Color.gray)
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .disabled(!canSubmitCalculation || viewModel.awaitingNext)
            .accessibilityIdentifier("practiceSubmitButton")
        }
    }

    private var canSubmitCalculation: Bool {
        return !calculationInput.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func submitCalculation() {
        let signedInput = (isNegativeInput && !calculationInput.hasPrefix("-") ? "-" : "") + calculationInput
        viewModel.submitCalculation(signedInput)
        clearInputs()
    }

    private func clearInputs() {
        calculationInput = ""
        isNegativeInput = false
    }

    // MARK: - Feedback

    private func feedbackPanel(for problem: QuizProblem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(viewModel.lastAnswerWasCorrect
                  ? "practice.correct".localized
                  : "practice.wrong".localized,
                  systemImage: viewModel.lastAnswerWasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.adaptiveHeadline())
                .foregroundStyle(viewModel.lastAnswerWasCorrect ? Color.success : Color.error)

            HStack {
                Text("practice.your_answer".localized)
                    .foregroundStyle(.secondary)
                Text(viewModel.submittedAnswerText.isEmpty ? "—" : viewModel.submittedAnswerText)
                    .fontWeight(.semibold)
            }
            .font(.adaptiveBody())

            HStack {
                Text("practice.correct_answer".localized)
                    .foregroundStyle(.secondary)
                Text(problem.answerDisplayText)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.success)
            }
            .font(.adaptiveBody())

            Divider()

            Text(problem.explanation)
                .font(.adaptiveBody())
                .foregroundStyle(Color.adaptiveText)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: { viewModel.moveToNext() }) {
                Text("practice.next".localized)
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.primaryBlue)
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("practiceNextButton")
        }
        .padding(.adaptivePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(.adaptiveCornerRadius)
    }

    // MARK: - Summary

    private var summaryView: some View {
        let rating = viewModel.performanceRating()
        return VStack(spacing: .adaptivePadding) {
            Spacer()

            Text("practice.summary_title".localized)
                .font(.adaptiveTitle())

            Text("\(viewModel.score)")
                .font(.adaptiveTitle())
                .fontWeight(.bold)
                .foregroundStyle(Color.primaryBlue)

            Text("practice.max_score".localizedFormat(viewModel.maxScore))
                .font(.adaptiveBody())
                .foregroundStyle(.secondary)

            Text(rating.1)
                .font(.system(size: 44))

            Text(rating.0)
                .font(.adaptiveHeadline())
                .foregroundStyle(.secondary)

            Spacer()

            Button(action: { viewModel.retry() }) {
                Text("practice.retry".localized)
                    .font(.adaptiveHeadline())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.primaryBlue)
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("practiceRetryButton")

            Button(action: { dismiss() }) {
                Text("practice.back".localized)
                    .font(.adaptiveHeadline())
                    .foregroundStyle(Color.primaryBlue)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(.adaptiveCornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("practiceDoneButton")
        }
        .padding(.adaptivePadding)
    }

    // MARK: - Helpers

    private func timeString(_ seconds: Int) -> String {
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
