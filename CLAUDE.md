# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Arithmetic is an iOS math quiz app designed for children to practice arithmetic operations with increasing difficulty levels. The app features text-to-speech support, adaptive learning through wrong question tracking, and a comprehensive multi-language system. Built with SwiftUI and MVVM architecture, it integrates Firebase Crashlytics and supports 7 progressive difficulty levels (including fraction operations) with 8 pedagogical solution methods grounded in Chinese elementary math education.

## Development Commands

### Build and Test
```bash
# Build from command line
xcodebuild -project Arithmetic.xcodeproj -scheme Arithmetic build

# Build for a specific simulator
xcodebuild -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17' build

# Run all tests
xcodebuild test -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17'

# Run specific test file
xcodebuild test -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:ArithmeticTests/UtilsTests

# Run specific test class
xcodebuild test -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:ArithmeticTests/UtilsTests/QuestionGeneratorTests

# Run specific test method
xcodebuild test -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:ArithmeticTests/UtilsTests/QuestionGeneratorTests/testGenerateNonRepetitiveQuestions

# Clean build
xcodebuild clean -project Arithmetic.xcodeproj -scheme Arithmetic

# Run static analyzer
xcodebuild analyze -project Arithmetic.xcodeproj -scheme Arithmetic

# List available simulators (if the above fail with "Unable to find device")
xcrun simctl list devices available | grep iPhone
```

### Test Scripts
```bash
# Fast unit-test-only pass for quick feedback
./scripts/quick_test.sh

# Full suite: build, unit + UI tests, localization checks, static analysis
./scripts/run_all_tests.sh            # all checks
./scripts/run_all_tests.sh --skip-ui  # skip slow UI tests
```

### Localization and Build Scripts
```bash
# Check localization consistency and embed Git info
./scripts/check_localizations.sh
```

**Note**: This script validates that both `en.lproj` and `zh-Hans.lproj` contain identical keys, and also embeds Git commit information into the app bundle.

### Code Review
Use the **swift-code-reviewer agent** after implementing or modifying Swift code. This is especially important for:
- New SwiftUI views or ViewModels
- Core logic changes (GameViewModel, question generation)
- Division operations and mathematical calculations
- CoreData integration changes

## Architecture Overview

### MVVM with Reactive State Management

The app strictly follows **MVVM (Model-View-ViewModel)** pattern with reactive data flow via Combine. This separation enables testability, maintainability, and clear responsibility boundaries:

```
Views (SwiftUI)
    ↓ (bind to @Published properties)
ViewModels (GameViewModel, reactive state)
    ↓ (call methods, access state)
Business Logic (QuestionGenerator, TTSHelper, Managers)
    ↓ (read/write)
Models & Data Layer (Question, GameState, Core Data)
```

### Key Architectural Components

#### 1. Models Layer (`/Models/`)
- **Question**: Core mathematical problem with calculation methods and validation
  - `correctAnswer`: Respects PEMDAS for multi-number operations
  - `isValid()`: Guarantees all division operations produce integers
  - `SolutionMethod`: 8 pedagogical approaches (凑十法, 破十法, etc.)
- **GameState**: Complete game session state container
  - Tracks current question index, score, timer, user answers
  - Manages 30% wrong question integration into question set
- **DifficultyLevel**: Enum defining 7 levels with distinct ranges and operations
- **Fraction**: Struct for fraction representation with automatic simplification, arithmetic operations, and improper/mixed number conversion (Level 7 only)
- **UserIdentity**: Enum (`elementary` / `junior` / `senior`) persisted in `UserDefaults("userIdentity")`; drives which question stack runs
- **QuizProblem**: Localized problem value type for junior/senior practice (calculation / choice / judge kinds), generated at runtime

#### 2. ViewModel Layer (`/ViewModels/`)
- **GameViewModel**: Single central controller for all game logic
  - Uses `@Published` properties for reactive updates
  - Implements timer, TTS, solution display, progress persistence
  - Listens to language change notifications for real-time UI sync
  - Manages game lifecycle (start, pause, resume, end)
- **PracticeViewModel**: Drives junior/senior quiz sessions on the parallel `QuizProblem` stack (mirrors GameViewModel's timer/TTS/wrong-answer patterns; wrong answers go to `QuizWrongAnswerManager`)

#### 3. Views Layer (`/Views/`)
Core screens:
- **ContentView**: Main dashboard with resume-game banner, quick stats, inline difficulty picker, time chips, and action buttons. Identity-aware: elementary shows DifficultyLevel picker; junior/senior show grade dropdown plus a question-type selector (综合/choice/judge/calculation)
- **IdentityPickerView**: First-launch identity selection (elementary/junior/senior cards)
- **PracticeGameView**: Junior/senior practice interface fed by `PracticeViewModel`
- **GameView**: Question display, answer input, timer, TTS button
- **ResultView**: Post-game analytics and streak tracking
- **WrongQuestionsView**: Error tracking with filtering and deletion
- **SettingsView**: Configuration hub (dark mode, TTS, language, system info)
- **MultiplicationTableView**: 9×9 interactive reference
- **MathBankView**: PDF generation with custom difficulty selection
- **QrCodeToolView**: QR code scanning and generation
- **FormulaGuideView**: Elementary math formulas reference

Supplementary views:
- WelcomeView, LanguageSelectorView, SystemInfoView, AboutMeView, CachedAsyncImageView, ConfettiCelebrationView, OtherOptionsView

#### 4. Core Data Layer (`/CoreData/`)
Three persistent entities with programmatic model (no `.xcdatamodel` file):
- **WrongQuestionEntity**: Stores incorrect arithmetic answers with statistics (elementary only; rows carry `userIdentity`, legacy rows default to `"elementary"`)
  - Tracked via `combinationKey` to prevent duplicates
  - Updated with view count and wrong count for analytics
- **GameProgressEntity**: Serializes complete game state for resume functionality (carries `userIdentity`; progress only resumes when the identity matches)
- **QuizWrongAnswerEntity**: Junior/senior wrong quiz problems, deduplicated by `questionText`, scoped by identity + gradeId

Managers enforce singleton pattern:
- **CoreDataManager**: Controls persistence stack with automatic migration
- **WrongQuestionManager**: CRUD operations on wrong questions
- **QuizWrongAnswerManager**: Record/fetch/delete for junior/senior wrong problems
- **GameProgressManager**: Game save/load operations

#### 5. Utilities Layer (`/Utils/`)
Core business logic services:
- **QuestionGenerator**: Intelligent question factory
  - Generates non-repetitive questions with 30% from wrong collection
  - Respects difficulty-specific probability distributions
  - Validates all division operations for integer results
- **QuizCatalog / QuizGenerators**: Junior/senior quiz registry — `GradeCatalog.grades(for:)` returns the grade list per identity (nil for elementary); `QuizGenerator.generate(identity:gradeId:preference:count:)` builds a mixed round (≈40% calculation / 30% choice / 30% judge) from 6 topics per grade. All question/explanation text comes from parameterized `quiz.*` localization templates.
- **TTSHelper**: Text-to-speech synthesis
  - Converts operators to spoken words (÷ → "divided by")
  - Adapts pronunciation to current language
  - Integrated with AVSpeechSynthesizer
- **LocalizationManager**: Runtime language switching
  - Posts LanguageChanged notifications for reactive UI updates
  - Manages current language state globally
- **MathBankPDFGenerator**: PDF generation for offline practice
  - Prioritizes wrong questions in output
  - Supports bilingual content
  - Optimized A4 layout with compact formatting
- **SystemInfoManager**: Device monitoring (CPU, memory, disk, battery, network)
- **ImageCacheManager**: Two-level caching (memory + disk)
- **HapticFeedbackHelper, SoundEffectsHelper**: User feedback generation
- **DeviceUtils, NavigationUtil, ProgressViewUtils**: Helper utilities

#### 6. Extensions (`/Extensions/`)
- **String+Localized**: `.localized` and `.localizedFormat()` convenience methods
- **Font+Adaptive, CGFloat+Adaptive**: Responsive sizing for iPhone/iPad
- **Color+Theme**: Dark/light mode color constants
- **View+Navigation**: Custom navigation modifiers

### Data Flow Example

```
User submits answer
    ↓
GameView calls gameViewModel.submitAnswer()
    ↓
GameViewModel validates via Question.isValid()
    ↓
Updates @Published properties (score, showSolution, etc.)
    ↓
View automatically re-renders
    ↓
GameProgressManager saves state to CoreData
    ↓
If answer wrong → WrongQuestionManager persists to CoreData
```

## Student Identity System

The app serves three identities; the identity picks the question stack:

| Identity | Grades | Question source | Game flow | Wrong answers |
|----------|--------|-----------------|-----------|---------------|
| 小学生 (elementary) | DifficultyLevel 1–7 | `QuestionGenerator` (existing) | `GameViewModel` + `GameView` | `WrongQuestionEntity` |
| 初中生/高中生 (junior/senior) | junior1–3 / senior1–3 | `QuizGenerator` (36 topics, 6 per grade) | `PracticeViewModel` + `PracticeGameView` | `QuizWrongAnswerEntity` |

Key mechanics:
- Identity persists in `UserDefaults("userIdentity")`; first launch shows `IdentityPickerView`
- Switching in Settings posts `Notification("identityChanged")`; ContentView resets its selection and reloads. In-progress elementary progress is deleted on switch
- Quiz problems support three kinds (`calculation`, `choice`, `judge`) selected by a type preference (综合 ≈ 40/30/30)
- Quiz text/steps must come from parameterized `quiz.*` localization keys — no hardcoded Chinese in generators



### Question Generation Algorithm

The `QuestionGenerator` uses a sophisticated approach to ensure mathematical correctness and pedagogical value:

1. **Collect wrong questions** (up to 30% of requested count)
   - Filter by difficulty level
   - Validate each with `Question.isValid()`
   - Track in Set to prevent duplicates

2. **Generate new questions** to fill remaining count
   - Two-number operations: 60-100% depending on level
   - Three-number operations: 0-90% depending on level
   - Each operation respects PEMDAS precedence
   - All divisions guaranteed to produce integers

3. **Fallback** to simple addition if generation stalls

4. **Shuffle** result before returning

**Difficulty Distribution**:
| Level | Operations | Range | Questions | Two-Num % | Three-Num % | Special Features |
|-------|------------|-------|-----------|-----------|------------|------------------|
| 1 | +/- | 1-10 | 20 | 100% | 0% | Basic addition/subtraction |
| 2 | +/- | 1-20 | 25 | 60% | 40% | Making/breaking ten methods |
| 3 | +/- | 1-50 | 50 | 40% | 60% | Larger range practice |
| 4 | ×÷ | 1-10 | 20 | 100% | 0% | Multiplication table |
| 5 | ×÷ | 1-50 | 30 | 100% | 0% | Extended multiplication/division |
| 6 | +/-×÷ | 1-1000 | 100 | 10% | 90% | Mixed operations, PEMDAS |
| 7 | +/-×÷ with fractions | 1-100 | 100 | ~50% | ~50% | Fraction operations, improper/mixed conversion |

### Division Safety Guarantee

**Critical Pattern**: All division operations must result in integers. This is enforced via **reverse generation**:

```swift
// ✅ CORRECT: Ensure divisibility before creating question
let quotient = Int.random(in: 1...10)
let divisor = Int.random(in: 1...10)
let dividend = quotient * divisor  // 100% guaranteed to divide evenly
let question = Question(num1: dividend, op1: .divide, num2: divisor)

// ❌ WRONG: Random dividend ÷ random divisor may not divide evenly
let num1 = Int.random(in: 1...10)
let num2 = Int.random(in: 1...10)
if num1 % num2 != 0 { return nil }  // Unnecessarily restrictive
```

### PEMDAS Compliance for Three-Number Operations

For expressions like `2 + 3 × 4`, the app strictly respects mathematical precedence:

- **Precedence Levels**: Addition/Subtraction = 1, Multiplication/Division = 2
- **Evaluation**: Higher precedence operations calculated first
- **Validation**: All intermediate divisions produce integers

```swift
// Example: 2 + 3 × 4
// Step 1: Identify precedence: + has precedence 1, × has precedence 2
// Step 2: Calculate × first: 3 × 4 = 12
// Step 3: Calculate +: 2 + 12 = 14 (NOT 20)
```

### Solution Methods System

The app implements 8 pedagogical solution methods grounded in Chinese elementary math education:

| Method | Levels | Operations | Example |
|--------|--------|------------|---------|
| 凑十法 (Making Ten) | 2 | Addition (< 20) | 7 + 8 = 7 + 3 + 5 = 15 |
| 破十法 (Breaking Ten) | 2 | Subtraction | 15 - 8 = 10 - 8 + 5 = 7 |
| 借十法 (Borrowing Ten) | 2 | Subtraction | 13 - 6 = 3 + 7 - 6 = 4 |
| 平十法 (Leveling Ten) | 2 | Subtraction | 16 - 8 = 6 - 8 + 10 = 8 |
| 乘法口诀法 (Multiplication Table) | 4-5 | Multiplication | 6 × 7 = 42 (memorized) |
| 分解乘法 (Decomposition) | 5 | Multiplication | 12 × 15 = 12 × (10 + 5) |
| 除法验算法 (Division Verification) | 4-5 | Division | 36 ÷ 6 = 6 (verify: 6 × 6 = 36) |
| 分组除法 (Grouping Division) | 4-5 | Division | 15 ÷ 3 = 5 (15 = 3+3+3+3+3) |

Each method generates localized step-by-step solution text in both Chinese and English.

### Level 7 Fraction Operations

**New in Version 1.0.9**: Level 7 introduces fraction arithmetic, the most advanced difficulty level:

**Key Features**:
- Supports all four operations with fractions: addition, subtraction, multiplication, division
- Automatic fraction simplification via GCD algorithm
- Improper fraction to mixed number conversion (e.g., 7/4 → 1 3/4)
- Mixed number to improper fraction conversion for calculations
- Stacked fraction display format for better readability
- TTS support for fractions (e.g., "one and three fourths")
- Integer results can be expressed as whole numbers or fractions (e.g., 2 = 2/1)

**Fraction Model (`Fraction.swift`)**:
```swift
struct Fraction {
    let numerator: Int
    let denominator: Int

    // Automatic simplification
    var simplified: Fraction { ... }

    // Conversion utilities
    var asImproper: Fraction { ... }
    var mixedNumber: (whole: Int, fraction: Fraction)? { ... }

    // Arithmetic operations
    static func + (lhs: Fraction, rhs: Fraction) -> Fraction
    static func - (lhs: Fraction, rhs: Fraction) -> Fraction
    static func * (lhs: Fraction, rhs: Fraction) -> Fraction
    static func / (lhs: Fraction, rhs: Fraction) -> Fraction
}
```

**Input Interface**:
- `FractionInputView`: Separate fields for whole number, numerator, denominator
- Real-time validation to prevent zero denominators
- Support for pure integers (denominator = 1)

**Display Component**:
- `FractionView`: Stacked numerator/denominator with dividing line
- Handles improper fractions, mixed numbers, and whole numbers
- Responsive sizing for different screen sizes

**Critical Validation**:
- All fraction operations must result in valid fractions (denominator ≠ 0)
- Division by zero fractions is prevented
- Negative denominators are normalized to positive with negative numerator

### Multi-Language System

**Architecture**:
- Strings stored in `Resources/en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings`
- `LocalizationManager` manages current language and posts notifications
- All UI strings use `String+Localized` extension
- Solution methods have dual-language explanations

**Usage Pattern**:
```swift
// Simple localization
Text("difficulty.level1".localized)

// Localization with format strings
Text("score_label".localizedFormat(finalScore))

// Listening for language changes
.onReceive(NotificationCenter.default.publisher(for: Notification.Name("LanguageChanged"))) { _ in
    // View re-renders with new language
}
```

### Text-to-Speech (TTS)

**TTSHelper** converts mathematical expressions to natural speech:

```
Input:  "15 + 8 = 23"
        ↓ (operator conversion)
"fifteen plus eight equals twenty-three"
        ↓ (language-specific voice selection)
AVSpeechUtterance sent to AVSpeechSynthesizer
        ↓
Audio output
```

**Key Features**:
- Operator conversion: +, -, ×, ÷ → spoken words
- Language adaptation: Detects current language for voice selection
- Global toggle: Users can disable TTS in Settings (stored in UserDefaults)
- Number formatting: Converts digits to spelled-out words

### Core Data Persistence

**Programmatic Model** (no `.xcdatamodel` file):
- Model defined in `ArithmeticModel.swift`
- Automatic migration: `shouldMigrateStoreAutomatically = true`
- Automatic inference: `shouldInferMappingModelAutomatically = true`
- Auto-recovery: Resets store if migration fails

**Singleton Access Pattern**:
```swift
// Correct usage
let context = CoreDataManager.shared.context
let manager = WrongQuestionManager.shared

// Never create contexts directly
```

## Project Structure and Key Files

```
Arithmetic/
├── App/
│   └── ArithmeticApp.swift          # Firebase init via AppDelegate, CoreData context injection
├── Models/
│   ├── Question.swift               # Math problem with PEMDAS calculation and validation
│   ├── GameState.swift              # Game session state container
│   ├── DifficultyLevel.swift        # 7-level enum with ranges and operations
│   ├── Fraction.swift               # Fraction arithmetic with simplification (Level 7)
│   ├── UserIdentity.swift           # elementary/junior/senior identity enum
│   └── QuizProblem.swift            # Junior/senior problem model (calc/choice/judge)
├── ViewModels/
│   ├── GameViewModel.swift          # Central business logic, reactive state management
│   └── PracticeViewModel.swift      # Junior/senior practice session controller
├── Views/
│   ├── ContentView.swift            # Main dashboard: resume banner, stats, difficulty picker, actions
│   ├── IdentityPickerView.swift     # First-launch identity selection
│   ├── PracticeGameView.swift       # Junior/senior practice interface
│   ├── GameView.swift               # Core game interface
│   ├── ResultView.swift             # Post-game analytics
│   ├── WrongQuestionsView.swift     # Error tracking and management
│   ├── SettingsView.swift           # Configuration hub
│   ├── MultiplicationTableView.swift # 9×9 reference table
│   ├── MathBankView.swift           # PDF generation
│   ├── QrCodeToolView.swift         # QR code scanning/generation
│   ├── FormulaGuideView.swift       # Math formulas reference
│   ├── FractionInputView.swift      # Fraction input interface (Level 7)
│   ├── SystemInfoView.swift         # Device monitoring
│   ├── SystemInfoComponents.swift   # Reusable system-info UI pieces
│   ├── QuestionDisplayView.swift    # Question rendering (incl. fractions) — COMPILED
│   ├── AnswerInputView.swift        # Answer entry (incl. fraction input) — COMPILED
│   ├── AnswerFeedbackView.swift     # Right/wrong feedback overlay — COMPILED
│   ├── SolutionPanelView.swift      # Step-by-step solution display — COMPILED
│   ├── GameInfoHeaderView.swift     # Progress/score/timer header — COMPILED
│   ├── GameControlButtonsView.swift # Pause/submit/TTS buttons — COMPILED
│   └── Components/
│       ├── FractionView.swift             # Stacked fraction display — COMPILED
│       └── QuestionWithFractionView.swift # Question with inline fraction display — COMPILED
│   └── [other views]
├── CoreData/
│   ├── CoreDataManager.swift        # Persistence stack singleton
│   ├── WrongQuestionEntity.swift    # Wrong question data model
│   ├── WrongQuestionManager.swift   # Wrong question CRUD
│   ├── QuizWrongAnswerManager.swift # Junior/senior wrong quiz CRUD (incl. entity)
│   ├── GameProgressEntity.swift     # Game save data model
│   ├── GameProgressManager.swift    # Game progress CRUD
│   └── ArithmeticModel.swift        # Programmatic Core Data model definition
├── Utils/
│   ├── QuestionGenerator.swift      # Smart question factory
│   ├── QuestionGenerator+ThreeNumber.swift  # Three-number (PEMDAS) generation
│   ├── QuizCatalog.swift            # Grade list + 36-topic registry
│   ├── QuizGenerators.swift         # Per-topic quiz problem generators
│   ├── TTSHelper.swift              # Text-to-speech synthesis
│   ├── LocalizationManager.swift    # Runtime language switching
│   ├── MathBankPDFGenerator.swift   # PDF generation
│   ├── SystemInfoManager.swift      # Device monitoring
│   ├── ImageCacheManager.swift      # Two-level image caching
│   ├── HapticFeedbackHelper.swift   # Haptic feedback
│   ├── SoundEffectsHelper.swift     # Audio feedback
│   ├── DeviceUtils.swift            # Device characteristics detection
│   ├── NavigationUtil.swift         # Navigation management
│   └── ProgressViewUtils.swift      # Progress visualization
├── Extensions/
│   ├── String+Localized.swift       # Localization convenience methods
│   ├── Font+Adaptive.swift          # Responsive font sizing
│   ├── CGFloat+Adaptive.swift       # Responsive size utilities
│   ├── Color+Theme.swift            # Theme colors
│   ├── View+Navigation.swift        # Navigation modifiers
│   └── View+ViewBuilder.swift       # Conditional view-builder helpers
├── Resources/
│   ├── en.lproj/Localizable.strings
│   ├── zh-Hans.lproj/Localizable.strings
│   └── [app icons, assets]
├── Tests/
│   ├── UtilsTests.swift             # Utility class unit tests
│   ├── GameViewModelTests.swift     # ViewModel tests
│   ├── QuestionTests.swift          # Question model tests
│   ├── DifficultyLevelTests.swift   # Difficulty tests
│   ├── GameStateTests.swift         # Game state tests
│   ├── FractionTests.swift          # Fraction arithmetic tests
│   ├── CoreDataTests.swift          # Persistence tests
│   ├── LocalizationTests.swift      # Localization validation
│   ├── ExtensionsTests.swift        # Extension tests
│   ├── ContentViewEnhancementsTests.swift # Dashboard, stats, resume game tests
│   ├── QuizGeneratorTests.swift           # Quiz catalog shape + generator structure
│   ├── MathBankPDFGeneratorTests.swift    # PDF generation tests
│   └── ArithmeticUITests.swift      # Full app UI tests
├── scripts/
│   ├── check_localizations.sh       # Validate language files + embed Git info
│   ├── quick_test.sh                # Fast unit-test-only pass
│   ├── run_all_tests.sh             # Full test suite automation
│   ├── upload_dsyms.sh              # Firebase symbol upload
│   └── embed_git_info.sh            # Git commit injection
├── Arithmetic.xcodeproj             # Xcode project configuration
├── Info.plist                       # App metadata
├── GoogleService-Info.plist         # Firebase configuration (DO NOT COMMIT changes)
├── CLAUDE.md                        # This file
├── README.md                        # Project overview
├── TESTING_INSTRUCTIONS.md          # Test suite guide
└── ChangeLogs.md                    # Version history
```

**⚠️ Duplicate component files**: Stale copies of `QuestionDisplayView`, `AnswerInputView`, `AnswerFeedbackView`, `SolutionPanelView`, `GameInfoHeaderView`, and `GameControlButtonsView` also exist under `Views/Components/` — they are NOT in the Xcode target. Only the top-level `Views/` versions compile (and the two copies of `AnswerFeedbackView` have diverged). Edit the files marked COMPILED above; editing a `Views/Components/` copy has no effect on the app.

## Common Patterns and Anti-Patterns

### ✅ Correct Patterns

1. **Division Validation**:
   ```swift
   // Always use reverse generation for division
   let quotient = Int.random(in: 1...10)
   let divisor = Int.random(in: 1...10)
   let dividend = quotient * divisor
   ```

2. **Optional Binding**:
   ```swift
   guard let value = optionalValue else { return }
   // Use value safely
   ```

3. **Localization**:
   ```swift
   Text("level_title".localized)
   Text("score_label".localizedFormat(score))
   ```

4. **CoreData Access**:
   ```swift
   let context = CoreDataManager.shared.context
   let manager = WrongQuestionManager.shared
   ```

5. **Reactive State**:
   ```swift
   @Published var currentScore: Int = 0
   // View automatically updates when changed
   ```

6. **Singleton Usage**:
   ```swift
   TTSHelper.shared.speakMathExpression(question.text)
   LocalizationManager.shared.currentLanguage = .chinese
   ```

7. **Fraction Creation (Level 7)**:
   ```swift
   // Always validate and simplify
   let fraction = Fraction(numerator: 6, denominator: 8).simplified  // Returns 3/4

   // Convert improper to mixed
   let improper = Fraction(numerator: 7, denominator: 4)
   if let mixed = improper.mixedNumber {
       print("\(mixed.whole) \(mixed.fraction)")  // "1 3/4"
   }
   ```

8. **SwiftUI Color in Views**:
   ```swift
   // System colors — no prefix needed
   .foregroundStyle(.primary)
   .foregroundStyle(.blue)
   
   // Custom Color extensions — must use Color. prefix
   .foregroundStyle(Color.primaryBlue)
   .foregroundStyle(Color.adaptiveText)
   ```

### ❌ Anti-Patterns to Avoid

1. **Division without validation**: Generating "9 ÷ 2" (non-integer result) in Levels 1-6
2. **Force unwrapping**: `let value = optional!`
3. **Hardcoded ranges**: `if level == "hard" { max = 100 }`
4. **String literals for UI**: `Text("Score: \(score)")` instead of localized strings
5. **Direct CoreData context creation**: Creating new `NSManagedObjectContext` instances
6. **Multiple CoreData managers**: Each utility should use `CoreDataManager.shared`
7. **Ignoring PEMDAS**: Not respecting operation precedence in multi-number expressions
8. **Modifying GoogleService-Info.plist**: Never commit Firebase config changes
9. **Zero denominator fractions**: Always validate `denominator != 0` before creating Fraction instances
10. **Not simplifying fractions**: Always call `.simplified` on fraction results for Level 7
11. **Negative denominators**: Normalize to positive denominator with negative numerator instead
12. **Using `.foregroundColor()`**: Use `.foregroundStyle()` instead (project-wide convention)
13. **Using `NavigationStack`**: Not available — deployment target is iOS 15.6, use `NavigationView`

## SwiftUI Conventions

The codebase uses modern SwiftUI APIs while maintaining iOS 15.6 compatibility:

### Use `.foregroundStyle()` (NOT `.foregroundColor()`)
```swift
// ✅ Correct - system colors work directly
Text("Hello").foregroundStyle(.primary)
Image(systemName: "star").foregroundStyle(.blue)

// ✅ Correct - custom Color extensions need explicit Color. prefix
Text("Title").foregroundStyle(Color.textPrimary)
Text("Value").foregroundStyle(Color.adaptiveText)
Image(systemName: "star").foregroundStyle(Color.primaryBlue)

// ❌ Wrong - custom extensions without prefix fail (ShapeStyle has no member)
Text("Title").foregroundStyle(.textPrimary)  // Compile error
Text("Title").foregroundColor(.blue)         // Deprecated
```

**Rule**: System colors (`.blue`, `.primary`, `.secondary`, `.white`, `.red`, etc.) work without prefix. Custom `Color` extensions (`.primaryBlue`, `.textPrimary`, `.adaptiveText`, `.success`, `.error`, `.warning`, `.accent`) require `Color.` prefix.

### Button Styles
```swift
// ✅ Correct
.buttonStyle(.plain)

// ❌ Deprecated
.buttonStyle(PlainButtonStyle())
```

### Navigation
The app uses `NavigationView` with `.navigationViewStyle(StackNavigationViewStyle())` because the deployment target is iOS 15.6. Do NOT replace with `NavigationStack` (requires iOS 16+).

### Adaptive Sizing
Use the project's adaptive extensions for iPhone/iPad responsive layouts:
```swift
.font(.adaptiveTitle())     // .largeTitle on iPad, .title on iPhone
.font(.adaptiveHeadline())  // .title on iPad, .headline on iPhone
.font(.adaptiveBody())      // .title3 on iPad, .body on iPhone
.font(.adaptiveCaption())   // .body on iPad, .caption on iPhone
.padding(.adaptivePadding)  // 24 on iPad, 16 on iPhone
.cornerRadius(.adaptiveCornerRadius)  // 12 on iPad, 8 on iPhone
```

## Testing Strategy

### Test Files Overview

| File | Scope |
|------|-------|
| `UtilsTests.swift` | DeviceUtils, ImageCacheManager, LocalizationManager, QuestionGenerator, SystemInfoManager, TTSHelper, NavigationUtil, ProgressViewUtils |
| `GameViewModelTests.swift` | ViewModel initialization, game flow, timer, answer submission, state transitions |
| `QuestionTests.swift` | Question validation, correctAnswer calculation, solution methods |
| `FractionTests.swift` | Fraction arithmetic, simplification, improper/mixed conversion, zero denominator handling |
| `DifficultyLevelTests.swift` | Level properties, operation support |
| `GameStateTests.swift` | Question generation, answer checking, score tracking |
| `CoreDataTests.swift` | Entity CRUD, migration validation |
| `LocalizationTests.swift` | Key existence in both languages, format string validation |
| `ExtensionsTests.swift` | Font/color/size adaptation |
| `ContentViewEnhancementsTests.swift` | Resume game, wrong question stats, difficulty level properties, new localization keys, progress parsing, time presets |
| `MathBankPDFGeneratorTests.swift` | PDF generation logic |
| `ArithmeticUITests.swift` | Full app workflows, navigation, settings, language switching |

### Test Coverage Focus

- **Question Generation**: Uniqueness, mathematical correctness, integer division guarantee
- **Fraction Arithmetic**: Simplification, improper/mixed conversion, four operations, zero denominator prevention
- **Game Flow**: Pause/resume, answer submission, timer accuracy
- **CoreData**: Migration, CRUD operations, data integrity
- **Localization**: Key coverage, format strings, language switching
- **UI**: Navigation, state persistence, accessibility, fraction input validation

## Pre-Commit Verification

Before committing changes:

```bash
# 1. Run all tests
xcodebuild test -project Arithmetic.xcodeproj -scheme Arithmetic -destination 'platform=iOS Simulator,name=iPhone 17'

# 2. Build successfully
xcodebuild -project Arithmetic.xcodeproj -scheme Arithmetic build

# 3. Check localizations
./scripts/check_localizations.sh

# 4. Review with swift-code-reviewer agent (for Swift changes)
```

**Critical Verifications**:
- ✅ All tests pass
- ✅ No build warnings
- ✅ Localization keys exist in both languages
- ✅ Division operations guaranteed to produce integers (Levels 1-6)
- ✅ Fraction operations produce valid results (Level 7)
- ✅ No hardcoded UI strings (use localization)
- ✅ CoreData access only via singleton managers
- ✅ PEMDAS respected for multi-number operations
- ✅ No force unwrapping of optionals
- ✅ Fraction denominators never zero

## File Creation Guidelines

### Documentation Files

**IMPORTANT**: Do not proactively create summary, report, or documentation markdown files unless explicitly requested by the user.

**Prohibited unless requested**:
- Summary files (e.g., `SUMMARY.md`, `REPORT.md`)
- Test result files (e.g., `TEST_RESULTS_*.md`)
- Enhancement tracking files (e.g., `ENHANCEMENTS.md`)
- Analysis reports (e.g., `CODE_ANALYSIS.md`)
- Any other documentation markdown files

**Exceptions** (these files should be updated when relevant):
- `README.md` - Update when explicitly requested or for significant feature changes
- `ChangeLogs.md` - Update when explicitly requested or for version releases
- `CLAUDE.md` - This file, only update when project structure or guidelines change

**Rationale**: Summary files clutter the repository and become outdated quickly. Code and existing documentation should be self-explanatory.

## Firebase Configuration

The project integrates Firebase for Crashlytics and Analytics:

- **Project ID**: `mobaimaster-fb0c8`
- **Bundle ID**: `com.dbyl.Arithmetic`
- **Configuration File**: `GoogleService-Info.plist`

**Important**: Never commit changes to `GoogleService-Info.plist`. For local development or testing with a different Firebase project, create a local override and add it to `.gitignore`.

## iOS Deployment Target

- **Minimum**: iOS 15.6
- **Supported Orientations**:
  - iPhone: Portrait, Landscape Left/Right
  - iPad: All 4 orientations

## Dependencies

Firebase is integrated via Swift Package Manager as a **local package reference** at `../firebase-ios-sdk` (relative to the repo). Products used: FirebaseCore, FirebaseAnalytics, FirebaseCrashlytics.

- **Local builds require a checkout of firebase-ios-sdk at `/Users/<you>/XcodeProject/firebase-ios-sdk`**. If missing:
  ```bash
  git clone --depth 1 --branch 12.12.1 https://github.com/firebase/firebase-ios-sdk.git ../firebase-ios-sdk
  ```
- A `Pods/` directory exists with AMap pods but is **not linked** in the Xcode project — legacy leftovers, ignore them.
- `Package.resolved` lives at `Arithmetic.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

## CI

GitHub Actions workflows (`.github/workflows/swift.yml`, `ios.yml`) run build + tests on push/PR to `main`/`develop`. Both clone firebase-ios-sdk 12.12.1 into `../firebase-ios-sdk` before resolving packages — the same setup local builds need.

**Build Scripts**:
- `check_localizations.sh`: Validates localization consistency and embeds Git information
- `upload_dsyms.sh`: Uploads debug symbols to Firebase
- `embed_git_info.sh`: Injects Git commit info into app bundle
