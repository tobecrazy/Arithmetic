import SwiftUI

struct OtherOptionsView: View {
    @EnvironmentObject var localizationManager: LocalizationManager
    @Environment(\.presentationMode) var presentationMode
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    
    @State private var navigateToMultiplicationTable = false
    @State private var navigateToFormulaGuide = false
    @State private var navigateToMathBank = false
    @AppStorage("userIdentity") private var userIdentityRaw: String = ""

    private var currentIdentity: UserIdentity {
        UserIdentity(rawValue: userIdentityRaw) ?? .elementary
    }
    
    // Computed properties for navigation destinations
    private var multiplicationTableDestination: some View {
        MultiplicationTableView()
            .environmentObject(localizationManager)
    }
    
    private var formulaGuideDestination: some View {
        FormulaGuideView()
            .environmentObject(localizationManager)
    }

    private var mathBankDestination: some View {
        MathBankView()
            .environmentObject(localizationManager)
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("other_options.title".localized)
                    .font(.adaptiveTitle())
                    .padding()
                
                // 9×9乘法表仅面向小学生
                if currentIdentity == .elementary {
                    Button(action: {
                        navigateToMultiplicationTable = true
                    }) {
                        HStack {
                            Image(systemName: "grid.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("button.multiplication_table".localized)
                                    .font(.adaptiveHeadline())
                                    .foregroundStyle(.white)

                                Text("multiplication_table.instructions".localized)
                                    .font(.adaptiveBody())
                                    .foregroundStyle(.white.opacity(0.8))
                                    .multilineTextAlignment(.leading)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .padding()
                        .background(Color.green)
                        .cornerRadius(.adaptiveCornerRadius)
                    }
                    .padding(.horizontal)
                }

                // 生成数学题库按钮
                Button(action: {
                    navigateToMathBank = true
                }) {
                    HStack {
                        Image(systemName: "doc.text.fill")
                            .font(.title2)
                            .foregroundStyle(.white)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("math_bank.button_title".localized)
                                .font(.adaptiveHeadline())
                                .foregroundStyle(.white)

                            Text("math_bank.button_description".localized)
                                .font(.adaptiveBody())
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding()
                    .background(Color.orange)
                    .cornerRadius(.adaptiveCornerRadius)
                }
                .padding(.horizontal)

                // 公式大全按钮
                Button(action: {
                    navigateToFormulaGuide = true
                }) {
                    HStack {
                        Image(systemName: "function")
                            .font(.title2)
                            .foregroundStyle(.white)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("button.formula_guide".localized)
                                .font(.adaptiveHeadline())
                                .foregroundStyle(.white)

                            Text("formula_guide_desc".localized)
                                .font(.adaptiveBody())
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(.adaptiveCornerRadius)
                }
                .padding(.horizontal)

                Spacer(minLength: 50)
                
                // 返回主页按钮
                Button(action: {
                    presentationMode.wrappedValue.dismiss()
                }) {
                    Text("other_options.back".localized)
                        .font(.adaptiveBody())
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.gray.opacity(0.2))
                        .foregroundStyle(.primary)
                        .cornerRadius(.adaptiveCornerRadius)
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
                

                // Navigation Links via sheets
            }
            .sheet(isPresented: $navigateToMultiplicationTable) {
                NavigationView { // Wrap in NavigationView if the destination view needs a navigation bar
                    multiplicationTableDestination
                }
            }
            .sheet(isPresented: $navigateToFormulaGuide) {
                NavigationView { // Wrap in NavigationView if the destination view needs a navigation bar
                    formulaGuideDestination
                }
            }
            .sheet(isPresented: $navigateToMathBank) {
                NavigationView { // Wrap in NavigationView if the destination view needs a navigation bar
                    mathBankDestination
                }
            }
        }
        .navigationTitle("other_options.title".localized)
        .navigationBarTitleDisplayMode(.large)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    presentationMode.wrappedValue.dismiss()
                }) {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text("button.back".localized)
                    }
                    .foregroundStyle(.blue)
                }
            }
        }
    }
}

struct OtherOptionsView_Previews: PreviewProvider {
    static var previews: some View {
        OtherOptionsView()
            .environmentObject(LocalizationManager())
    }
}
