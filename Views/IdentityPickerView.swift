import SwiftUI

/// First-launch screen where the student picks an identity (小学/初中/高中).
///
/// Shown before `WelcomeView` when no identity has been stored yet. Legacy
/// installs skip this screen entirely and default to `.elementary`.
struct IdentityPickerView: View {
    let onPick: (UserIdentity) -> Void

    @State private var animateCards = false

    var body: some View {
        ZStack {
            LinearGradient.backgroundGradient
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        Image(systemName: "graduationcap.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(Color.primaryBlue)

                        Text("identity.picker.title".localized)
                            .font(.adaptiveTitle())
                            .fontWeight(.bold)
                            .foregroundStyle(Color.textPrimary)

                        Text("identity.picker.subtitle".localized)
                            .font(.adaptiveBody())
                            .foregroundStyle(Color.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 40)

                    ForEach(Array(UserIdentity.allCases.enumerated()), id: \.element.id) { index, identity in
                        Button(action: { onPick(identity) }) {
                            HStack(spacing: 16) {
                                Image(systemName: identity.iconName)
                                    .font(.title2)
                                    .foregroundStyle(Color.primaryBlue)
                                    .frame(width: 52, height: 52)
                                    .background(Circle().fill(Color.primaryBlue.opacity(0.12)))

                                Text(identity.localizedName)
                                    .font(.adaptiveHeadline())
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.primary)

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: .adaptiveCornerRadius * 1.5)
                                    .fill(.regularMaterial)
                                    .shadow(color: Color.cardShadow, radius: 8, x: 0, y: 4)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("identityOption_\(identity.rawValue)")
                        .opacity(animateCards ? 1 : 0)
                        .offset(y: animateCards ? 0 : 24)
                        .animation(.easeInOut(duration: 0.5).delay(Double(index) * 0.15), value: animateCards)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) {
                animateCards = true
            }
        }
    }
}

struct IdentityPickerView_Previews: PreviewProvider {
    static var previews: some View {
        IdentityPickerView(onPick: { _ in })
            .environmentObject(LocalizationManager())
    }
}
