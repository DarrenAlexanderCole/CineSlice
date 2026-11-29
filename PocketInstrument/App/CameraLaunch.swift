import AppIntents
import SwiftUI
import UIKit

/// Opening CineSlice straight into the camera from outside it: the Home Screen icon's "Record"
/// quick action, the `cineslice://record` link, and the Open Camera shortcut (Siri, Spotlight,
/// the Action Button, or its own Home Screen icon added from the Shortcuts app). Any of them asks
/// for the camera here; the library opens the latest project (or a new one when there's none)
/// and the project opens its Record page, then the request is used up.
@MainActor
@Observable
final class CameraLaunch {
    static let shared = CameraLaunch()

    /// The camera was asked for and hasn't opened yet.
    private(set) var isPending = false

    static let url = URL(string: "cineslice://record")!
    static let quickActionType = "com.studio4.cineslice.record"

    func request() { isPending = true }

    /// Takes the request, once: true when the camera should open now.
    func consume() -> Bool {
        defer { isPending = false }
        return isPending
    }

    /// Whether `url` asks for the camera.
    static func isCameraURL(_ url: URL) -> Bool { url.scheme == "cineslice" && url.host == "record" }
}

// MARK: - Shortcuts

/// Opens CineSlice on the camera, in the latest project.
struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Camera"
    static let description = IntentDescription("Opens CineSlice on the Record page, in your latest project.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CameraLaunch.shared.request()
        return .result()
    }
}

/// The Open Camera shortcut, ready in Shortcuts, Spotlight and Siri without setting anything up,
/// and choosable for the Action Button.
struct CineSliceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCameraIntent(),
            phrases: [
                "Open the \(.applicationName) camera",
                "Record with \(.applicationName)",
                "Open \(.applicationName) camera",
            ],
            shortTitle: "Camera",
            systemImageName: "camera.fill"
        )
    }
}

// MARK: - Home Screen quick action

extension AppDelegate {
    /// A cold launch from the icon's "Record" quick action arrives with the scene; a running app
    /// gets it through the scene delegate below.
    func application(
        _ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if options.shortcutItem?.type == CameraLaunch.quickActionType { CameraLaunch.shared.request() }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let isRecord = shortcutItem.type == CameraLaunch.quickActionType
        if isRecord { CameraLaunch.shared.request() }
        completionHandler(isRecord)
    }
}
