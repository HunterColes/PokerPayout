// swift-tools-version: 6.0
// The logic of Poker Payout, ported from the Android app's Kotlin (see ../PLAN.md).
// No UIKit or SwiftUI here, so `swift test` runs it on the Mac.
import PackageDescription

let package = Package(
    name: "PokerPayoutKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "PokerPayoutKit", targets: ["PokerPayoutKit"])],
    targets: [
        .target(name: "PokerPayoutKit"),
        .testTarget(name: "PokerPayoutKitTests", dependencies: ["PokerPayoutKit"]),
    ]
)
