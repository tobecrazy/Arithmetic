import Foundation

/// The student identity selected at first launch (or in Settings).
///
/// The identity determines which question engine and difficulty list the app uses:
/// - `.elementary`: the original arithmetic pipeline (`DifficultyLevel` 1-7, `Question` model)
/// - `.junior` / `.senior`: grade-based practice powered by `QuizProblem` generators
enum UserIdentity: String, CaseIterable, Identifiable {
    case elementary
    case junior
    case senior

    var id: String { rawValue }

    var localizedName: String {
        return "identity.\(rawValue)".localized
    }

    var iconName: String {
        switch self {
        case .elementary: return "person.fill"
        case .junior: return "book.fill"
        case .senior: return "graduationcap.fill"
        }
    }

    /// Reads the persisted identity. Falls back to `.elementary` for legacy installs
    /// that never went through identity selection.
    static var current: UserIdentity {
        return UserIdentity(rawValue: UserDefaults.standard.string(forKey: "userIdentity") ?? "") ?? .elementary
    }

    @discardableResult
    static func switchCurrent(to identity: UserIdentity) -> Bool {
        let previous = current
        guard previous != identity else { return false }

        UserDefaults.standard.set(identity.rawValue, forKey: "userIdentity")
        if previous == .elementary || identity == .elementary {
            GameProgressManager().deleteGameProgress()
        }
        NotificationCenter.default.post(name: Notification.Name("identityChanged"), object: identity)
        return true
    }
}
