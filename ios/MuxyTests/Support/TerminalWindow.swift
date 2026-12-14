import Testing
import UIKit

extension Fixtures {
    @MainActor
    static func terminalWindow() async throws -> UIWindow {
        let deadline = ContinuousClock.now + .seconds(5)
        while activeWindow == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        return try #require(activeWindow)
    }

    @MainActor
    private static var activeWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
    }
}
