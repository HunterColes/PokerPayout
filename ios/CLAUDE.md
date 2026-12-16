# Poker Payout for iPhone: notes for Claude

The iPhone version of Poker Payout, ported to Swift from the Android app by Trevor. The plan and
its phases are in `PLAN.md`. The Android rules in `../CLAUDE.md` still apply to the logic (money in
whole cents, no tick-counting clock, the blind ladder rules, keep working features).

## Scope

- iPhone work stays inside `ios/`, on a branch from `master` with a pull request. Keep it apart from
  changes to the Android code, Gradle files and CI.
- Don't run Gradle here; local Android builds starve the machine.

## Layout

- `project.yml`: XcodeGen spec. The `.xcodeproj` is generated and ignored by git.
- `PokerPayout/`: the SwiftUI app (`Design/` holds the tokens ported from `core/design`, and
  `Tabs/` holds one folder per tab as it grows).
- `PokerPayoutKit/`: a Swift package with the ported logic. It can't use UIKit or SwiftUI.

## Commands (run in `ios/`)

```bash
xcodegen generate
(cd PokerPayoutKit && swift test)
xcodebuild -project PokerPayout.xcodeproj -scheme PokerPayout -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/DerivedData -quiet build
```

The built app is at `build/DerivedData/Build/Products/Debug-iphonesimulator/PokerPayout.app`.
In the simulator tool, tabs, rows and fields need a tap with `duration` around 0.15 s; an instant tap is
often ignored. Screenshots can lag a step behind: take another before deciding a tap did nothing.
To look at a screen with a night already recorded, relaunch a debug build with a demo, which
replaces the saved state (`State/DemoNight.swift`):

```bash
xcrun simctl launch booted ca.fatline.pokerpayout -mute -demo finished   # or -demo setup, -demo payouts, -demo endgame, -demo mystery, -demo history; add -noteSeconds 60 to keep the Undo note up, or -demoSecondsLeft 40 (with endgame) to watch a level change come
```

The simulator is silent unless launched with `-sound` (`State/SimulatorSound.swift`): use it only when Trevor asks to hear it.

TestFlight: `scripts/testflight` archives and uploads (build number = UTC time); `scripts/testflight --check` stops before the upload.

## App layout

- `State/AppStore.swift`: the saved state every tab shares (`TournamentSetup`, `BankRecord`), as
  versioned JSON in Application Support. Bump `currentVersion` and migrate when a field changes.
- `Design/`: `PokerColors`, `PokerType` (Barlow Condensed for numbers and titles), `PokerDimens`
  and `Components/`. Screens use these, never raw colours or sizes.
- `Tabs/<Tab>/`: a `…State` struct worked out from the store (Android's UiState and ViewModel) and
  the views.

## Porting rules

- Each Swift file in the Kit starts with a comment naming the Kotlin file(s) it ports.
- Port the Kotlin tests with the logic. Keep the same inputs and expected values, in Swift Testing
  (`@Test`, `#expect`). A port isn't done until its tests pass.
- If Swift and Kotlin disagree, Kotlin is right unless Hunter says otherwise. Note any
  deliberate difference in the file's header comment.
- Use the same words as the Android strings (`*/src/main/res/values/strings.xml`).
- Minimum iOS 18, Swift 6, iPhone only. Use `@Observable` models, one per tab.

## Done means

`swift test` passes, the app builds for the simulator, and the changed screens have been looked at
in the simulator. Then open a pull request into `master`.

## App icon
`swift scripts/make-icon.swift` (from `ios/`) draws the icon from the Android app's own vector
(`app/src/main/res/drawable/ic_launcher_foreground.xml`) into `AppIcon.appiconset`. Run it again if the Android icon changes.
