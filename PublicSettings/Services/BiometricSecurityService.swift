import Foundation
import LocalAuthentication

/// Protects interactive account management. Background consumers use the Keychain
/// policy documented by SharedSettingsKit; this UI check is not an inter-app ACL.
@MainActor
final class BiometricSecurityService {
    enum AuthenticationError: LocalizedError {
        case unavailable, cancelled, failed

        var errorDescription: String? {
            switch self {
            case .unavailable: return String(localized: "Set a device passcode to manage shared credentials.")
            case .cancelled: return String(localized: "Authentication was cancelled. No changes were made.")
            case .failed: return String(localized: "Authentication failed. Please try again.")
            }
        }
    }

    var displayName: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return String(localized: "Device Passcode")
        }
    }

    func authenticate() async throws {
        let context = LAContext()
        context.localizedCancelTitle = String(localized: "Cancel")
        context.touchIDAuthenticationAllowableReuseDuration = 0
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw AuthenticationError.unavailable
        }
        do {
            let accepted = try await withTaskCancellationHandler {
                try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: String(localized: "Verify your identity to view or change shared credentials.")
                )
            } onCancel: {
                // LAContext's async callback does not itself follow Swift task
                // cancellation. Dismiss an outstanding prompt when its owner leaves.
                context.invalidate()
            }
            guard accepted else { throw AuthenticationError.failed }
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel: throw AuthenticationError.cancelled
            default: throw AuthenticationError.failed
            }
        }
    }
}
