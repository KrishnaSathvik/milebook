import SwiftUI

/// The first thing anyone sees. One question, one button.
struct WelcomeScreen: View {
    let start: () -> Void

    var body: some View {
        GeometryReader { space in
            let scale = max(space.size.width / 393, 0.8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("MILEBOOK").mbType(.welcomeWordmark).foregroundStyle(MB.Colors.textPrimary)
                    Text("Your life in miles").mbType(.body).foregroundStyle(MB.Colors.textSecondary)
                        .padding(.top, 2)
                    Text("Where\nhave you\nbeen?").mbType(.welcomeQuestion).foregroundStyle(MB.Colors.textPrimary)
                        .lineSpacing(-4)
                        .padding(.top, 18)
                        .accessibilityLabel("Where have you been?")
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                Button("Get started", action: start)
                    .buttonStyle(.strong)
                    .padding(.horizontal, MB.Spacing.margin)
                    .padding(.bottom, 24)
                    .accessibilityIdentifier("get-started")
            }
            .background(alignment: .topTrailing) {
                ZStack(alignment: .topLeading) {
                    Image(.globe).resizable()
                        .frame(width: 263 * scale, height: 690 * scale)
                        .foregroundStyle(MB.Colors.accent)
                    Circle().fill(MB.Colors.stopFill).frame(width: 15, height: 15)
                        .overlay { Circle().fill(MB.Colors.selected).frame(width: 12, height: 12) }
                        .position(x: 128.9 * scale, y: 174.6 * scale)
                }
                .frame(width: 263 * scale, height: 690 * scale)
                .offset(y: 73 * scale)
                .accessibilityHidden(true)
            }
        }
        .background(MB.Colors.background.ignoresSafeArea())
    }
}
