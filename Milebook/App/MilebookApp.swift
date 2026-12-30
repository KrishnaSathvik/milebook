import SwiftUI
import UIKit
import UserNotifications

/// The app starts through UIKit for two reasons: the clock and battery have to turn white on dark screens like the year recap,
/// and tracking has to work when the system starts the app without showing it.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private(set) static var model: AppModel!

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        ReliefTileProtocol.connectToMaps()
        UNUserNotificationCenter.current().delegate = self
        Self.model = AppModel()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner] }

    /// A tap on a notification opens what it is about.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let about = response.notification.request.content.userInfo
        let journey = (about["journey"] as? String).flatMap(UUID.init), recap = (about["recap"] as? String).flatMap(Int.init), page = about["page"] as? String
        await MainActor.run {
            guard let model = Self.model, model.hasStarted else { return }
            if let journey { model.go(.journey(journey)) }
            if let recap { model.recapYear = recap }
            if page == "memories" { model.go(.memories) }
        }
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.tintColor = UIColor(MB.Colors.accentText)
        window.rootViewController = RootController(model: AppDelegate.model)
        window.makeKeyAndVisible()
        self.window = window
        open(options.urlContexts)
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { open(contexts) }

    /// A file that was sent to Milebook from Files, Mail or Google Maps.
    private func open(_ contexts: Set<UIOpenURLContext>) {
        let files = contexts.map(\.url).filter(\.isFileURL)
        if !files.isEmpty { AppDelegate.model.importer.open(files) }
    }

    // The system takes a picture of the screen for the app switcher. With the lock on, there is nothing on it to see.
    private var cover: UIView?

    func sceneWillResignActive(_ scene: UIScene) {
        guard AppSettings.shared.isLocked, cover == nil, let window else { return }
        let view = UIView(frame: window.bounds)
        view.backgroundColor = UIColor(MB.Colors.background)
        window.addSubview(view)
        cover = view
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        cover?.removeFromSuperview()
        cover = nil
        SharedFiles.tidy()
        Task { await Reminders.plan(AppDelegate.model) }
    }
}

private final class RootController: UIHostingController<AnyView> {
    private var hasLightStatusBar = false

    init(model: AppModel) {
        super.init(rootView: AnyView(RootView().environment(model).tint(MB.Colors.accentText)))
        model.statusBarChanged = { [weak self] light in
            self?.hasLightStatusBar = light
            UIView.animate(withDuration: 0.2) { self?.setNeedsStatusBarAppearanceUpdate() }
        }
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("not used") }

    override var preferredStatusBarStyle: UIStatusBarStyle { hasLightStatusBar ? .lightContent : .default }
    override var childForStatusBarStyle: UIViewController? { nil }
}

extension View {
    /// Keeps the clock readable when a page scrolls under it.
    func coversStatusBar() -> some View {
        overlay(alignment: .top) {
            Color.clear.frame(height: 0).background(MB.Colors.background, ignoresSafeAreaEdges: .top)
        }
    }
}
