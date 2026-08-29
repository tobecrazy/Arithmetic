import SwiftUI
import CoreData

// MARK: - Enhanced Color Extensions
extension Color {
    static let primaryBlue = Color.accentColor
    static let secondaryOrange = Color.orange
    static let accentGreen = Color.green
    static let backgroundSecondary = Color(UIColor.systemGray5)
    static let cardShadow = Color.black.opacity(0.05)
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary
}

// MARK: - Enhanced Gradients
extension LinearGradient {
    static let primaryGradient = LinearGradient(
        colors: [Color.primaryBlue, Color.primaryBlue.opacity(0.8)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let orangeGradient = LinearGradient(
        colors: [Color.secondaryOrange, Color.secondaryOrange.opacity(0.8)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let greenGradient = LinearGradient(
        colors: [Color.accentGreen, Color.accentGreen.opacity(0.8)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let backgroundGradient = LinearGradient(
        colors: [Color(UIColor.systemGroupedBackground), Color(UIColor.systemGroupedBackground).opacity(0.8)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Enhanced ContentView
struct ContentView: View {
    @State private var selectedDifficulty: DifficultyLevel = .level1
    @State private var selectedGradeId: String = "junior1"
    @State private var selectedTypePreference: QuestionTypePreference = .mixed
    @State private var timeInMinutes: Int = 5
    @State private var refreshTrigger = UUID()
    @State private var isAnimating = false
    @State private var isStartingGame = false
    @State private var gameViewModel: GameViewModel? = nil
    @State private var practiceViewModel: PracticeViewModel? = nil
    @State private var showGameView = false
    @State private var showPracticeView = false
    @State private var showWrongQuestionsView = false
    @State private var showOtherOptionsView = false
    @State private var showSettingsView = false
    @State private var pendingIdentity: UserIdentity?

    // Resume Game Banner (elementary only; junior/senior progress is not persisted)
    @State private var hasResumableGame: Bool = false
    @State private var savedGameInfo: (difficultyLevel: DifficultyLevel, progress: String, savedAt: Date)? = nil
    @State private var showResumeBanner: Bool = true

    // Quick Stats
    @State private var wrongQuestionStats: (total: Int, byLevel: [DifficultyLevel: Int]) = (0, [:])
    @State private var quizWrongStats: (total: Int, byGrade: [String: Int]) = (0, [:])

    @AppStorage("isDarkMode") private var isDarkMode = false
    @AppStorage("followSystem") private var followSystem = true
    @AppStorage("HasLaunchedBefore") private var hasLaunchedBefore: Bool = false
    @AppStorage("userIdentity") private var userIdentityRaw: String = ""

    /// Legacy installs have no stored identity and silently default to elementary.
    private var currentIdentity: UserIdentity {
        return UserIdentity(rawValue: userIdentityRaw) ?? .elementary
    }

    private var availableGrades: [GradeInfo] {
        return GradeCatalog.grades(for: currentIdentity) ?? []
    }

    /// The dropdown's current selection label across identities.
    private var selectedLevelLabel: String {
        if let grade = availableGrades.first(where: { $0.id == selectedGradeId }) {
            return grade.localizedName
        }
        return currentIdentity == .elementary ? selectedDifficulty.elementaryGradeName : selectedDifficulty.localizedName
    }

    private var startSubtitle: String {
        if isStartingGame {
            return "game.loading".localized
        }
        return "\(selectedLevelLabel) • \(timeInMinutes) \("settings.minutes".localized)"
    }

    private var showWelcome: Bool {
        return !hasLaunchedBefore
    }
    @EnvironmentObject var localizationManager: LocalizationManager

    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass

    var body: some View {
        Group {
            if !hasLaunchedBefore && userIdentityRaw.isEmpty {
                // First launch: pick an identity before onboarding.
                IdentityPickerView(onPick: { picked in
                    userIdentityRaw = picked.rawValue
                    selectedGradeId = GradeCatalog.grades(for: picked)?.first?.id ?? selectedGradeId
                })
            } else if showWelcome {
                WelcomeView(onDismiss: {
                    hasLaunchedBefore = true
                    refreshTrigger = UUID()
                })
            } else {
                mainContentView
            }
        }
        .preferredColorScheme(followSystem ? nil : (isDarkMode ? .dark : .light))
    }

    var mainContentView: some View {
        NavigationStack {
            Group {
                if DeviceUtils.isIPad && DeviceUtils.isLandscape(with: (horizontalSizeClass, verticalSizeClass)) {
                    enhancedIPadLandscapeLayout
                } else {
                    enhancedDefaultLayout
                }
            }
            .background(
                Color(UIColor.systemGroupedBackground)
                    .ignoresSafeArea()
            )
        }
        .onAppear {
            isStartingGame = false
            gameViewModel = nil
            showGameView = false
            practiceViewModel = nil
            showPracticeView = false
            showWrongQuestionsView = false
            showOtherOptionsView = false
            showSettingsView = false

            loadDashboardData()

            withAnimation(.easeInOut(duration: 0.6)) {
                isAnimating = true
            }
        }
        // Shared by both layouts so identity/type changes react everywhere.
        .onChange(of: selectedDifficulty) { _ in
            wrongQuestionStats = WrongQuestionManager().getWrongQuestionStats(for: nil)
        }
        .onChange(of: selectedGradeId) { _ in
            if currentIdentity != .elementary {
                loadDashboardData()
            }
        }
        .onChange(of: userIdentityRaw) { rawValue in
            let identity = UserIdentity(rawValue: rawValue) ?? .elementary
            let maximum = identity == .elementary ? 60 : 120
            timeInMinutes = min(timeInMinutes, maximum)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("LanguageChanged"))) { _ in
            refreshTrigger = UUID()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("identityChanged"))) { notification in
            // Soft restart for the new identity: reset pickers and reload all data.
            let identity = notification.object as? UserIdentity ?? currentIdentity
            userIdentityRaw = identity.rawValue
            selectedGradeId = GradeCatalog.grades(for: identity)?.first?.id ?? selectedGradeId
            if identity == .elementary {
                selectedDifficulty = .level1
            }
            selectedTypePreference = .mixed
            timeInMinutes = min(timeInMinutes, identity == .elementary ? 60 : 120)
            practiceViewModel = nil
            showPracticeView = false
            refreshTrigger = UUID()
            loadDashboardData()
        }
        .alert(
            "settings.identity.confirm_title".localized,
            isPresented: Binding(
                get: { pendingIdentity != nil },
                set: { if !$0 { pendingIdentity = nil } }
            )
        ) {
            Button("settings.identity.confirm".localized) {
                confirmIdentitySwitch()
            }
            Button("settings.identity.cancel".localized, role: .cancel) {
                pendingIdentity = nil
            }
        } message: {
            Text("settings.identity.confirm_message".localized)
        }
    }

    // MARK: - Data Loading

    private func loadDashboardData() {
        if currentIdentity == .elementary {
            hasResumableGame = GameViewModel.hasSavedProgress()
            if hasResumableGame {
                savedGameInfo = GameViewModel.getSavedGameInfo()
                showResumeBanner = true
            } else {
                showResumeBanner = false
            }
            wrongQuestionStats = WrongQuestionManager().getWrongQuestionStats(for: nil)
        } else {
            // Junior/senior: no saved game resume, stats come from the quiz stack.
            hasResumableGame = false
            showResumeBanner = false
            quizWrongStats = QuizWrongAnswerManager().getStats(for: currentIdentity)
        }
    }

    // MARK: - Helper Functions
    private func progressRatio(from progressString: String) -> Double {
        let parts = progressString.split(separator: "/")
        guard parts.count == 2,
              let current = Double(parts[0]),
              let total = Double(parts[1]),
              total > 0 else { return 0 }
        return current / total
    }

    // MARK: - Enhanced Components
    @ViewBuilder
    private func enhancedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.adaptivePadding)
            .background(
                RoundedRectangle(cornerRadius: .adaptiveCornerRadius * 1.5)
                    .fill(.regularMaterial)
                    .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 4)
            )
    }

    // MARK: - Resume Game Banner
    @ViewBuilder
    private func resumeGameBanner() -> some View {
        if hasResumableGame && showResumeBanner, let info = savedGameInfo {
            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    Image(systemName: "pause.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentGreen)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("resume.title".localized)
                            .font(.adaptiveHeadline())
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.textPrimary)

                        Text("\(info.difficultyLevel.localizedName) • \(info.progress) \("resume.questions".localized)")
                            .font(.adaptiveCaption())
                            .foregroundStyle(Color.textSecondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showResumeBanner = false
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.textSecondary.opacity(0.6))
                    }
                }

                // Progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.backgroundSecondary)
                            .frame(height: 6)

                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.accentGreen)
                            .frame(width: geo.size.width * progressRatio(from: info.progress), height: 6)
                    }
                }
                .frame(height: 6)

                Button {
                    resumeSavedGame()
                } label: {
                    Text("resume.continue".localized)
                        .font(.adaptiveBody())
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: .adaptiveCornerRadius)
                                .fill(Color.accentGreen)
                        )
                }
            }
            .padding(.adaptivePadding)
            .background(
                RoundedRectangle(cornerRadius: .adaptiveCornerRadius * 1.5)
                    .fill(.regularMaterial)
                    .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: .adaptiveCornerRadius * 1.5)
                    .stroke(Color.accentGreen.opacity(0.3), lineWidth: 1)
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func resumeSavedGame() {
        if let vm = GameViewModel.loadSavedGame() {
            gameViewModel = vm
            showGameView = true
        }
    }

    /// Wrong-question total for the current identity's engine.
    private var wrongTotal: Int {
        return currentIdentity == .elementary ? wrongQuestionStats.total : quizWrongStats.total
    }

    /// Wrong-question count for whichever level/grade is currently selected.
    private var currentSelectionWrongCount: Int {
        if currentIdentity == .elementary {
            return wrongQuestionStats.byLevel[selectedDifficulty] ?? 0
        }
        return quizWrongStats.byGrade[selectedGradeId] ?? 0
    }

    /// Round size for the current identity's engine.
    private var questionsPerRound: Int {
        return currentIdentity == .elementary ? selectedDifficulty.questionCount : PracticeViewModel.questionsPerRound(for: timeInMinutes)
    }

    private var maximumTimeInMinutes: Int {
        currentIdentity == .elementary ? 60 : 120
    }

    // MARK: - Quick Stats Card
    @ViewBuilder
    private func quickStatsCard() -> some View {
        enhancedCard {
            HStack(spacing: 0) {
                statItem(
                    icon: "exclamationmark.triangle.fill",
                    iconColor: .secondaryOrange,
                    value: "\(wrongTotal)",
                    label: "stats.total_wrong".localized
                )

                Divider().frame(height: 40)

                statItem(
                    icon: "star.fill",
                    iconColor: .primaryBlue,
                    value: "\(currentSelectionWrongCount)",
                    label: "stats.this_level".localized
                )

                Divider().frame(height: 40)

                statItem(
                    icon: "number.circle.fill",
                    iconColor: .accentGreen,
                    value: "\(questionsPerRound)",
                    label: "stats.questions_count".localized
                )
            }
        }
    }

    @ViewBuilder
    private func statItem(icon: String, iconColor: Color, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .foregroundStyle(iconColor)
                .font(.adaptiveCaption())
            Text(value)
                .font(.adaptiveHeadline())
                .fontWeight(.bold)
                .foregroundStyle(Color.textPrimary)
            Text(label)
                .font(.adaptiveCaption())
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Current Role Card
    @ViewBuilder
    private func currentRoleCard() -> some View {
        Menu {
            ForEach(UserIdentity.allCases) { identity in
                Button {
                    guard identity != currentIdentity else { return }
                    pendingIdentity = identity
                } label: {
                    Label {
                        HStack {
                            Text(identity.localizedName)
                            if identity == currentIdentity {
                                Image(systemName: "checkmark")
                            }
                        }
                    } icon: {
                        Image(systemName: identity.iconName)
                    }
                }
            }
        } label: {
            enhancedCard {
                HStack(spacing: 14) {
                    Image(systemName: currentIdentity.iconName)
                        .font(.title2)
                        .foregroundStyle(Color.primaryBlue)
                        .frame(width: 42, height: 42)
                        .background(Color.primaryBlue.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text("settings.identity".localized)
                            .font(.adaptiveCaption())
                            .foregroundStyle(Color.textSecondary)

                        Text(currentIdentity.localizedName)
                            .font(.adaptiveHeadline())
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.textPrimary)
                    }

                    Spacer()

                    Image(systemName: "person.crop.circle.fill")
                        .foregroundStyle(Color.primaryBlue.opacity(0.7))
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("settings.identity".localized)
        .accessibilityValue(currentIdentity.localizedName)
        .accessibilityIdentifier("currentRoleCard")
    }

    private func confirmIdentitySwitch() {
        guard let identity = pendingIdentity else { return }
        _ = UserIdentity.switchCurrent(to: identity)
        pendingIdentity = nil
    }

    // MARK: - Improved Difficulty Picker
    @ViewBuilder
    private func enhancedDifficultyPicker() -> some View {
        enhancedCard {
            Menu {
                if currentIdentity == .elementary {
                    ForEach(DifficultyLevel.elementaryLevels, id: \.self) { level in
                        Button {
                            selectedDifficulty = level
                        } label: {
                            HStack {
                                Text(level.elementaryGradeName)
                                if selectedDifficulty == level {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } else {
                    ForEach(availableGrades) { grade in
                        Button {
                            selectedGradeId = grade.id
                        } label: {
                            HStack {
                                Text(grade.localizedName)
                                if selectedGradeId == grade.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "star.fill")
                        .foregroundStyle(Color.primaryBlue)
                        .font(.adaptiveBody())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("difficulty.level".localized)
                            .font(.adaptiveCaption())
                            .foregroundStyle(Color.textSecondary)

                        Text(selectedLevelLabel)
                            .font(.adaptiveBody())
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.primaryBlue)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.primaryBlue)
                }
            }
            .accessibilityLabel("difficulty.level".localized)
            .accessibilityValue(selectedLevelLabel)
            .accessibilityIdentifier("difficultyMenu")
        }
    }

    // MARK: - Question Type Picker (junior/senior only)
    @ViewBuilder
    private func typeSelectorCard() -> some View {
        if currentIdentity != .elementary {
            enhancedCard {
                Menu {
                    ForEach(QuestionTypePreference.allCases) { pref in
                        Button {
                            selectedTypePreference = pref
                        } label: {
                            HStack {
                                Text(pref.localizedName)
                                if selectedTypePreference == pref {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(Color.primaryBlue)
                            .font(.adaptiveBody())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("quiztype.label".localized)
                                .font(.adaptiveCaption())
                                .foregroundStyle(Color.textSecondary)

                            Text(selectedTypePreference.localizedName)
                                .font(.adaptiveBody())
                                .fontWeight(.semibold)
                                .foregroundStyle(Color.primaryBlue)
                        }

                        Spacer()

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.primaryBlue)
                    }
                }
                .accessibilityLabel("quiztype.label".localized)
                .accessibilityValue(selectedTypePreference.localizedName)
                .accessibilityIdentifier("typeMenu")
            }
        }
    }

    // MARK: - Time Slider Picker
    @ViewBuilder
    private func enhancedTimePicker() -> some View {
        enhancedCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "clock.fill")
                        .foregroundStyle(Color.primaryBlue)
                        .font(.adaptiveBody())

                    Text("settings.time".localized)
                        .font(.adaptiveHeadline())
                        .foregroundStyle(Color.textPrimary)
                        .fontWeight(.semibold)

                    Spacer()

                    Text("\(timeInMinutes) \("settings.minutes_short".localized)")
                        .font(.adaptiveBody())
                        .fontWeight(.medium)
                        .foregroundStyle(Color.primaryBlue)
                }

                Slider(
                    value: Binding(
                        get: { Double(timeInMinutes) },
                        set: { timeInMinutes = Int($0) }
                    ),
                    in: 1...Double(maximumTimeInMinutes),
                    step: 1
                )
                .accessibilityLabel("settings.time".localized)
                .accessibilityValue("\(timeInMinutes) \("settings.minutes_short".localized)")

                HStack {
                    Text("1")
                    Spacer()
                    Text("\(maximumTimeInMinutes) \("settings.minutes_short".localized)")
                }
                .font(.adaptiveCaption())
                .foregroundStyle(Color.textSecondary)
            }
        }
    }

    // MARK: - Action Buttons
    @ViewBuilder
    private func enhancedActionButton(
        title: String,
        subtitle: String,
        iconName: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: iconName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(tint.opacity(0.12)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.adaptiveHeadline())
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .font(.adaptiveCaption())
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: .adaptiveCornerRadius * 1.5)
                    .fill(.regularMaterial)
                    .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(.plain)
    }

    private var wrongQuestionsSubtitle: String {
        wrongTotal > 0
            ? "\(wrongTotal) \("stats.questions_to_review".localized)"
            : "review.past.mistakes".localized
    }

    // MARK: - Enhanced iPad Layout
    var enhancedIPadLandscapeLayout: some View {
        HStack(spacing: 20) {
            // Left side: Settings
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        Image(systemName: "textbook.fill")
                            .font(.largeTitle)
                            .foregroundStyle(Color.primaryBlue)
                            .opacity(isAnimating ? 1 : 0)
                            .scaleEffect(isAnimating ? 1 : 0.5)
                            .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.2), value: isAnimating)

                        Text("app.title".localized)
                            .font(.adaptiveTitle())
                            .fontWeight(.bold)
                            .foregroundStyle(Color.textPrimary)
                            .opacity(isAnimating ? 1 : 0)
                            .animation(.easeInOut(duration: 0.6).delay(0.3), value: isAnimating)
                    }
                    .padding(.top, 20)

                    resumeGameBanner()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.3), value: isAnimating)

                    quickStatsCard()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.4), value: isAnimating)

                    currentRoleCard()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.45), value: isAnimating)

                    enhancedDifficultyPicker()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.5), value: isAnimating)

                    typeSelectorCard()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.55), value: isAnimating)

                    enhancedTimePicker()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(x: isAnimating ? 0 : -50)
                        .animation(.easeInOut(duration: 0.6).delay(0.6), value: isAnimating)

                    enhancedCard {
                        LanguageSelectorView()
                    }
                    .opacity(isAnimating ? 1 : 0)
                    .offset(x: isAnimating ? 0 : -50)
                    .animation(.easeInOut(duration: 0.6).delay(0.7), value: isAnimating)
                }
                .padding(.horizontal, 30)
            }
            .frame(maxWidth: .infinity)

            // Right side: Action buttons
            VStack(spacing: 20) {
                Spacer()

                VStack(spacing: 16) {
                     enhancedActionButton(
                        title: isStartingGame ? "button.starting".localized : "button.start".localized,
                        subtitle: startSubtitle,
                        iconName: isStartingGame ? "hourglass" : "play.fill",
                        tint: .blue
                    ) {
                        startGame()
                    }
                    .opacity(isAnimating ? 1 : 0)
                    .offset(x: isAnimating ? 0 : 50)
                    .animation(.easeInOut(duration: 0.6).delay(0.7), value: isAnimating)
                    .disabled(isStartingGame)
                    .accessibilityIdentifier("startGameButton")

                    enhancedActionButton(
                        title: "button.wrong_questions".localized,
                        subtitle: wrongQuestionsSubtitle,
                        iconName: "exclamationmark.triangle.fill",
                        tint: .orange
                    ) {
                        showWrongQuestionsView = true
                    }
                    .accessibilityIdentifier("wrongQuestionsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(x: isAnimating ? 0 : 50)
                    .animation(.easeInOut(duration: 0.6).delay(0.8), value: isAnimating)

                    enhancedActionButton(
                        title: "button.other_options".localized,
                        subtitle: "explore.more.features".localized,
                        iconName: "ellipsis.circle.fill",
                        tint: .mint
                    ) {
                        showOtherOptionsView = true
                    }
                    .accessibilityIdentifier("otherOptionsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(x: isAnimating ? 0 : 50)
                    .animation(.easeInOut(duration: 0.6).delay(0.9), value: isAnimating)

                    enhancedActionButton(
                        title: "button.settings".localized,
                        subtitle: "settings.title".localized,
                        iconName: "gear",
                        tint: .indigo
                    ) {
                        showSettingsView = true
                    }
                    .accessibilityIdentifier("settingsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(x: isAnimating ? 0 : 50)
                    .animation(.easeInOut(duration: 0.6).delay(1.0), value: isAnimating)
                }

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 30)

            .fullScreenCover(isPresented: $showGameView, onDismiss: {
                gameViewModel = nil
                isStartingGame = false
                loadDashboardData()
            }) {
                if let vm = gameViewModel {
                    GameView(viewModel: vm) {
                        showGameView = false
                    }
                    .environmentObject(localizationManager)
                } else {
                    ProgressView("common.loading".localized)
                }
            }
            .fullScreenCover(isPresented: $showPracticeView, onDismiss: {
                practiceViewModel = nil
                isStartingGame = false
                loadDashboardData()
            }) {
                if let vm = practiceViewModel {
                    PracticeGameView(viewModel: vm)
                        .environmentObject(localizationManager)
                } else {
                    ProgressView("common.loading".localized)
                }
            }
            .sheet(isPresented: $showWrongQuestionsView, onDismiss: {
                loadDashboardData()
            }) {
                NavigationView {
                    WrongQuestionsView()
                        .environmentObject(localizationManager)
                }
            }
            .sheet(isPresented: $showOtherOptionsView) {
                NavigationView {
                    OtherOptionsView()
                        .environmentObject(localizationManager)
                }
            }
            .sheet(isPresented: $showSettingsView) {
                SettingsView()
                    .environmentObject(localizationManager)
            }
        }
        .navigationBarHidden(true)
    }

    // MARK: - Enhanced Default Layout
    var enhancedDefaultLayout: some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                // App Title with Icon
                VStack(spacing: 16) {
                    Image(systemName: "textbook.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color.primaryBlue)
                        .opacity(isAnimating ? 1 : 0)
                        .scaleEffect(isAnimating ? 1 : 0.5)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.2), value: isAnimating)

                    Text("app.title".localized)
                        .font(.adaptiveTitle())
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textPrimary)
                        .opacity(isAnimating ? 1 : 0)
                        .animation(.easeInOut(duration: 0.6).delay(0.3), value: isAnimating)
                }
                .padding(.top, 20)

                // Resume Game Banner
                resumeGameBanner()
                    .padding(.horizontal, 20)
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 20)
                    .animation(.easeInOut(duration: 0.6).delay(0.35), value: isAnimating)

                // Quick Stats
                quickStatsCard()
                    .padding(.horizontal, 20)
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(0.4), value: isAnimating)

                currentRoleCard()
                    .padding(.horizontal, 20)
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(0.45), value: isAnimating)

                // Settings Section
                VStack(spacing: 16) {
                    enhancedDifficultyPicker()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(y: isAnimating ? 0 : 30)
                        .animation(.easeInOut(duration: 0.6).delay(0.5), value: isAnimating)

                    typeSelectorCard()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(y: isAnimating ? 0 : 30)
                        .animation(.easeInOut(duration: 0.6).delay(0.55), value: isAnimating)

                    enhancedTimePicker()
                        .opacity(isAnimating ? 1 : 0)
                        .offset(y: isAnimating ? 0 : 30)
                        .animation(.easeInOut(duration: 0.6).delay(0.6), value: isAnimating)

                    enhancedCard {
                        LanguageSelectorView()
                    }
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(0.7), value: isAnimating)
                }
                .padding(.horizontal, 20)

                // Action Buttons Section
                VStack(spacing: 16) {
                    enhancedActionButton(
                        title: isStartingGame ? "button.starting".localized : "button.start".localized,
                        subtitle: startSubtitle,
                        iconName: isStartingGame ? "hourglass" : "play.fill",
                        tint: .blue
                    ) {
                        startGame()
                    }
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(0.8), value: isAnimating)
                    .disabled(isStartingGame)
                    .accessibilityIdentifier("startGameButton")

                    enhancedActionButton(
                        title: "button.wrong_questions".localized,
                        subtitle: wrongQuestionsSubtitle,
                        iconName: "exclamationmark.triangle.fill",
                        tint: .orange
                    ) {
                        showWrongQuestionsView = true
                    }
                    .accessibilityIdentifier("wrongQuestionsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(0.9), value: isAnimating)

                    enhancedActionButton(
                        title: "button.other_options".localized,
                        subtitle: "explore.more.features".localized,
                        iconName: "ellipsis.circle.fill",
                        tint: .mint
                    ) {
                        showOtherOptionsView = true
                    }
                    .accessibilityIdentifier("otherOptionsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(1.0), value: isAnimating)

                    enhancedActionButton(
                        title: "button.settings".localized,
                        subtitle: "settings.title".localized,
                        iconName: "gear",
                        tint: .indigo
                    ) {
                        showSettingsView = true
                    }
                    .accessibilityIdentifier("settingsButton")
                    .opacity(isAnimating ? 1 : 0)
                    .offset(y: isAnimating ? 0 : 30)
                    .animation(.easeInOut(duration: 0.6).delay(1.1), value: isAnimating)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .navigationBarHidden(true)
        .id(refreshTrigger)
        .fullScreenCover(isPresented: $showGameView, onDismiss: {
            gameViewModel = nil
            isStartingGame = false
            loadDashboardData()
        }) {
            if let vm = gameViewModel {
                GameView(viewModel: vm) {
                    showGameView = false
                }
                .environmentObject(localizationManager)
            } else {
                ProgressView("common.loading".localized)
            }
        }
        .fullScreenCover(isPresented: $showPracticeView, onDismiss: {
            practiceViewModel = nil
            isStartingGame = false
            loadDashboardData()
        }) {
            if let vm = practiceViewModel {
                PracticeGameView(viewModel: vm)
                    .environmentObject(localizationManager)
            } else {
                ProgressView("common.loading".localized)
            }
        }
        .sheet(isPresented: $showWrongQuestionsView, onDismiss: {
            loadDashboardData()
        }) {
            NavigationView {
                WrongQuestionsView()
                    .environmentObject(localizationManager)
            }
        }
        .sheet(isPresented: $showOtherOptionsView) {
            NavigationView {
                OtherOptionsView()
                    .environmentObject(localizationManager)
            }
        }
        .sheet(isPresented: $showSettingsView) {
            SettingsView()
                .environmentObject(localizationManager)
        }
    }

    private func startGame() {
        guard !isStartingGame else { return }

        isStartingGame = true

        if currentIdentity == .elementary {
            let viewModel = GameViewModel(difficultyLevel: selectedDifficulty, timeInMinutes: timeInMinutes)

            guard viewModel.gameState.questions.count > 0 else {
                isStartingGame = false
                return
            }

            gameViewModel = viewModel
            showGameView = true
        } else {
            let viewModel = PracticeViewModel(
                identity: currentIdentity,
                gradeId: selectedGradeId,
                preference: selectedTypePreference,
                timeInMinutes: timeInMinutes
            )

            guard viewModel.totalQuestions > 0 else {
                isStartingGame = false
                return
            }

            practiceViewModel = viewModel
            showPracticeView = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            isStartingGame = false
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(LocalizationManager())
    }
}
