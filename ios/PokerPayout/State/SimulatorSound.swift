import Foundation

/// The simulator is silent unless the app was launched with `-sound`: the cues, the music and the
/// notifications all run as they do on a phone, at no volume. A phone always sounds.
enum SimulatorSound {
    static let silent: Bool = {
        #if targetEnvironment(simulator)
        !ProcessInfo.processInfo.arguments.contains("-sound")
        #else
        false
        #endif
    }()
}
