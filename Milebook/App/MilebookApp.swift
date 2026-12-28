import SwiftUI
import UIKit

/// The app starts through UIKit for one reason: the clock and battery have to turn white over a trip's photo,
/// and SwiftUI has no way to ask for that on a screen without a system bar.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        ReliefTileProtocol.connectToMaps()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.tintColor = UIColor(MB.Colors.accentText)
        window.rootViewController = RootController(model: AppModel())
        window.makeKeyAndVisible()
        self.window = window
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
