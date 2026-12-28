import LocalAuthentication
import Observation
import SwiftUI

/// Face ID, Touch ID or the passcode before the travels are shown.
@MainActor @Observable final class Lock {
    private(set) var isClosed = AppSettings.shared.isLocked
    private var isAsking = false

    func close() { if AppSettings.shared.isLocked { isClosed = true } }

    func open() async {
        guard isClosed, !isAsking else { return }
        guard AppSettings.shared.isLocked else { isClosed = false; return }
        isAsking = true
        defer { isAsking = false }
        if await Self.ask("Open your travels") { withAnimation(.easeOut(duration: 0.2)) { isClosed = false } }
    }

    static func ask(_ reason: String) async -> Bool {
        #if DEBUG
        // The simulator would show a passcode page that a test can't answer.
        if AppSettings.shared.isTesting { return true }
        #endif
        let context = LAContext()
        // A phone without a passcode has nothing to ask for, and must not lock its owner out.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    /// "Face ID", "Touch ID" or "passcode".
    static var name: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch context.biometryType {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        default: "Passcode"
        }
    }
}

struct LockScreen: View {
    let lock: Lock

    var body: some View {
        VStack(spacing: MB.Spacing.section) {
            Spacer()
            Text("MILEBOOK").mbType(.welcomeWordmark).foregroundStyle(MB.Colors.textPrimary)
            Text("Your travels are locked.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            Spacer()
            Button("Unlock") { Task { await lock.open() } }.buttonStyle(.strong)
        }
        .padding(MB.Spacing.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.Colors.background)
    }
}
