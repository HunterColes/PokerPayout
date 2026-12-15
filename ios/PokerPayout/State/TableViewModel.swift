import Observation
import SwiftUI
import UIKit

/// How the Tournament tab turns (Android's TournamentOrientation.kt, PP-079, PP-088, PP-094, S3).
///
/// - Portrait until the clock has started. From then on the Tournament tab follows the phone: turned
///   sideways it shows the table view, upright the clock. Other tabs stay portrait.
/// - ⤢ forces landscape (the way in with rotation locked) until ✕.
/// - ✕ holds the clock upright for that turn only: once the phone is held upright again it may turn,
///   and on its side again it shows the table view again.
@MainActor
@Observable
final class TableViewModel {
    /// ⤢ is on.
    var forced = false { didSet { apply() } }
    /// ✕ closed a table view the phone was turned into: upright until the phone is held upright.
    private(set) var rotationPaused = false { didSet { apply() } }
    private let store: AppStore
    @ObservationIgnored private var lastMask: UIInterfaceOrientationMask?
    @ObservationIgnored private var observer: NSObjectProtocol?

    init(store: AppStore) {
        self.store = store
        // Known before the window opens, so a phone on its side at launch opens on the table view
        AppDelegate.orientations = mask
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        observer = NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.deviceTurned() }
        }
    }

    /// Whether the tab shows the table view: forced, or the phone held sideways once the clock exists.
    func showsTableView(landscape: Bool) -> Bool {
        guard store.tab == .tournament, store.setup.clockStarted else { return false }
        return forced || (landscape && !rotationPaused)
    }

    /// ✕: back to the clock, upright, until the phone is held upright again. As on Android, this
    /// holds whatever the phone reports: lying flat on the table (face up) or not known yet, it isn't
    /// upright, and asking UIKit for any orientation then would leave the table view up.
    func exit() {
        rotationPaused = UIDevice.current.orientation != .portrait
        forced = false
    }

    /// Leaving the tab ends ⤢.
    func tabChanged() {
        if forced { forced = false } else { apply() }
    }

    /// What the app allows now.
    var mask: UIInterfaceOrientationMask {
        guard store.tab == .tournament else { return .portrait }
        if forced && store.setup.clockStarted { return .landscape }
        return store.setup.clockStarted && !rotationPaused ? .allButUpsideDown : .portrait
    }

    /// Tells UIKit the orientations allowed now, turning the screen if it has to.
    func apply() {
        let mask = mask
        AppDelegate.orientations = mask
        guard mask != lastMask else { return }
        lastMask = mask
        request(mask == .allButUpsideDown ? held ?? mask : mask)
    }

    /// The way the phone is held, as an interface orientation (the device's left is the interface's right).
    private var held: UIInterfaceOrientationMask? {
        switch UIDevice.current.orientation {
        case .landscapeLeft: .landscapeRight
        case .landscapeRight: .landscapeLeft
        case .portrait: .portrait
        default: nil
        }
    }

    private func request(_ target: UIInterfaceOrientationMask) {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            // UIKit calls the error handler off the main thread: it must not be main-actor code
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { @Sendable _ in }
        }
    }

    private func deviceTurned() {
        if rotationPaused, UIDevice.current.orientation == .portrait { rotationPaused = false }
    }
}

/// Hands UIKit the orientations the table view allows.
final class AppDelegate: NSObject, UIApplicationDelegate {
    nonisolated(unsafe) static var orientations: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientations
    }
}
