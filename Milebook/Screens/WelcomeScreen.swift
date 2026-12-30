import SwiftUI

/// The first thing anyone sees: what this is, what happens to your data, and one button.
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
                    VStack(alignment: .leading, spacing: -11) {
                        ForEach(["Where", "have you", "been?"], id: \.self) { Text($0).mbType(.welcomeQuestion, maxLines: 1) }
                    }
                        .foregroundStyle(MB.Colors.textPrimary)
                        .padding(.top, 16)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Where have you been?")
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: MB.Spacing.tight) {
                    Text("See everywhere you've been, and how many miles you've traveled.").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                    Text("Private: your travels stay on this iPhone, with no account.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    Button("Get started", action: start)
                        .buttonStyle(.strong)
                        .padding(.top, MB.Spacing.row)
                        .accessibilityIdentifier("get-started")
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, MB.Spacing.margin)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The globe sinks behind the words, so they are easy to read.
                .background { MB.Colors.background.ignoresSafeArea(edges: .bottom) }
                .background(alignment: .top) { LinearGradient(colors: [MB.Colors.background.opacity(0), MB.Colors.background], startPoint: .top, endPoint: .bottom).frame(height: 70).offset(y: -70) }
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
