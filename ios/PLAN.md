# Poker Payout for iPhone: plan

The native iPhone version of Poker Payout, ported from the Android app by Trevor. It lives entirely
in this `ios/` folder, on `master` since 2026-12-15.

## Decisions (2026-11-23)

- **SwiftUI, with the logic ported to Swift.** The Android app's maths (blinds, payouts, bank,
  settle-up) is about 8,500 lines of nearly pure Kotlin in `core/domain`, `core/utils` and
  `tournament-feature/domain`. We rewrite it in Swift and don't share it through Kotlin
  Multiplatform, because KMP would restructure Hunter's modules and build. Nothing outside
  `ios/` changes for it.
- **The Kotlin code is the spec.** Each Swift file names the Kotlin file it ports. Each ported
  piece comes with its Kotlin tests' cases, rewritten in Swift with the same inputs and expected
  outputs. If the two disagree, Android is right unless Hunter says otherwise.
- **v1 = Tournament, Payouts, Bank.** The Tools tab (odds, chip set, seat draw, side pots, hand
  ranks, split the prizes, history, music) comes after v1.

## Ground rules carried over from Android (see ../CLAUDE.md)

- Money is whole cents (`Int64`) everywhere. Payouts plus the rake add up to the pool to the cent.
  Show money through one currency formatter (port of `AppCurrency`); never hard-code `$`.
- The clock never counts ticks. Play time comes from an anchor, so sleep, a killed app and a
  reboot can't make it drift (port `TimerViewModel`'s anchor logic and `ClockTimeline`).
- Same blind ladder rules (`BlindFittingAlgorithm`, `BlindLadderSearch`, `BlindSetupAdvisor`,
  `BlindStructureConstants`): a setup the Android app accepts or rejects is accepted or rejected
  here too, with the same reason.
- One design system: port `PokerColors`, `PokerType` and the shared components into SwiftUI
  tokens, so screens use no raw colours. Touch targets are 44 pt or more, and everything tappable
  has a VoiceOver label.
- No internet, no ads, no accounts, offline.
- Plain, short copy, the same words as Android ("Paid", "Settle up", "Knock out").

## Layout

```
ios/
  project.yml            XcodeGen spec (like Song Leader): `xcodegen generate` makes the project
  PokerPayout/           App target: SwiftUI screens, design system, app state, persistence
  PokerPayoutKit/        Swift package: the ported logic, no UIKit/SwiftUI; `swift test` runs it
    Sources/PokerPayoutKit/{Money,Payouts,Blinds,Clock,Bank,Presets,Backup}/
    Tests/PokerPayoutKitTests/
  CLAUDE.md              Commands and rules for iOS work (written in phase 0)
```

Target: iPhone, iOS 18+, portrait first (the clock screen also works in landscape). We use
Swift's `@Observable` models, with one per tab like the Android ViewModels.

## Phases

### 0. Scaffold
- `project.yml`, an empty app that launches in the simulator with three tabs (Tournament,
  Payouts, Bank), the `PokerPayoutKit` package, and `ios/CLAUDE.md`.
- Done when `xcodegen generate`, a simulator build and `swift test` all pass.

### 1. Money and payouts (Kit)
- Port `Money`, `AppCurrency`, `FormatUtils`, `PayoutStructure`, `HouseRake`, `Pools`,
  `Standings`, `CalculatePayoutsUseCase`, and the bounty models (`BountyMode`,
  `ProgressiveBounty`, `MysteryBounty`). Done 2026-11-23: 89 tests. `BountyLedger` and the
  tests that need the Bank's players (the rest of `BountyModesTest`, `HouseRakeTest`'s settle-up
  example) moved to phase 3.
- Port the tests that cover them, including the property tests' rule that payouts plus the rake
  add up to the pool for any input.

### 2. Blinds and the clock (Kit)
- Port `BlindStructureCalculator`, `BlindFittingAlgorithm`, `BlindLadderSearch`,
  `BlindSetupAdvisor`, `ChipColorUp`, `KeptBackEstimate` and `PlanStacksUseCase`.
- Port the clock domain: `ClockTimeline`, `ClockLevels`, `ClockPhases`, `ClockCueTimes`,
  `ClockCues` and `BigMoments`, plus overtime levels, breaks and antes.
- Port presets and starters (`TournamentPreset`, `Starter`, `CurrentSetup`, `PresetCodec`).
- Check the ladders against the Android tests' expected levels for the same setups.
- Done 2026-11-23: blinds, the setup advisor, chips (inventory, colour-ups, kept-back estimate,
  curves), the clock timeline, cue times, big moments (with `MomentTracker` saving through a
  `MomentMarksStore`), presets, starters and the preset JSON (Android's format 1, so presets move
  between the apps). 207 tests in all. Moved elsewhere:
  - to phase 4 (they hold saved state or play sounds): `SavedClock`, `ClockCommands`,
    `SavedClockStatusProvider`, `ClockBlindScheduleProvider`, `PresetStore`;
  - later the same day, ported after all as Kit logic behind protocols the app backs: `ClockAnchor`
    and `TimeSource` (`SystemTimeSource` reads the phone's clocks), `ClockPhases` with
    `SavedClockState`, `ClockCues` (`CueActions`, the lead switch, each cue once) playing through a
    `CueOutput`, and `CurrentSetup` over a `SetupStore`. The sound packs and the custom cue sound
    that `ClockCues` picks from on Android, and their tests, come in phase 5. 243 tests in all.
  - to phase 6: `PresetsBackup`;
  - to the Tools tab: `PlanStacksUseCase` and `ChipDistributionOptimizer` (the Chip set's stacks).

### 3. Bank (Kit)
- Port `BountyLedger`, `Roster`, `Regulars`, `PlayerMerges`, `PurchaseWindow` (late entry, rebuys, add-ons,
  re-entries), `Settlement`, `MinimumPayments`, `SettleUp` and `SettleTournamentUseCase`.
- Done 2026-11-23: all of these in `Bank/` and `Players/`, with the rest of `BountyModesTest`,
  `HouseRakeTest`'s settle-up example, `LateEntriesTest`, `SettleUpUseCaseTest` and
  `SettleUpPropertiesTest`. 322 tests in all. Notes:
  - `Roster` reads saved nights, so History's pure parts came along: `SavedNight`, `NightPlayer`,
    `NightResults` and `Season` (with their tests), and `CalendarDay` for Java's `LocalDate`.
    Saving nights (`NightStore`, `NightCodec`) and the CSV wait for the History screen.
  - `Regulars`' live streams are the app's (phase 4); the Kit has `Regulars.today`.
  - Balances are an ordered list of `Balance`s, since Kotlin's LinkedHashMap order breaks ties.
    `MinimumPayments` throws `Unbalanced` where Kotlin throws IllegalArgumentException.
  - `SettleUpPropertiesTest`'s last property drives Android's `BankNight` scripts; the random
    nights in `SettleUpUseCaseTests` check the same thing.

### 4. Screens (app)
- The design system: colours, type and components from `core/design`.
- Tournament tab: setup (with the rake, late-entry cutoff, presets and starters), the clock
  (blinds, next level, breaks, colour-ups), the table view with Knock out, big moments, and the
  champion's screen.
- Payouts tab: the payout structure and its editor.
- Bank tab: tonight's players and regulars, buy-ins, rebuys, add-ons, knockouts and bounties,
  and Settle up.
- Saving: each tab's state persists (UserDefaults or JSON files) and survives a killed app. Keys
  get a version number so later changes can migrate.
- Compare each screen side by side with the Android golden screenshots
  (`*/src/test/screenshots/`) so nothing is missing. The layout can be iPhone-native, but every
  feature needs to be there.
- Order (Android's UI is about 21,000 lines, so this takes several sittings): design system and
  saved state, then Payouts, Tournament setup, the clock, and the Bank last.
- Done 2026-11-23:
  - Design system: Barlow Condensed bundled (with its OFL licence), `PokerType`, `PokerDimens`,
    and the components the Payouts tab needs (top bar, eyebrow, felt card, segmented control,
    stepper, buttons, a fitted number).
  - Saving: `AppStore` keeps `TournamentSetup` and `BankRecord` as versioned JSON files in
    Application Support, written on every change. Checked: a change survives a relaunch.
  - Payouts tab: the pool and where it came from, the rake line, the structure and rounding
    pickers, the places table with names, shares and the stepper, "Pay N", the bubble and the
    bounties card, and Share as text. Checked in the simulator against S6_payouts_standard and
    S6_payouts_finished: same numbers and layout. Debug builds take `-demo payouts` or
    `-demo finished` to load that night.
  - Done since: the structure editor sheet (the pencil) and "Save this night" (with History).
  - Tournament setup (before the start, S1): the ready ticket, Presets (the four starters load
    through the Kit's `CurrentSetup`, asking first when they would replace the host's choices),
    players, the money section (buy-in, bounty and its type with the mystery envelopes, rebuy and
    its cutoff, add-on, food, late entry cutoff, house rake, the prize pool note), the blinds
    section (game and level length, stack, breaks, the smallest chip as real chips, break length
    and note, the big-blind ante, and the "Works / Can't build blinds" verdict with one-tap
    fixes), the Payouts row, and Start clock. Both sections fold to one-line summaries. Checked
    in the simulator against S1_setup_before (same ticket numbers), a 1K chip on a 5,000 stack
    (the same explanation and fixes as Android), a fix, loading Classic, and typing an amount.
    `-demo setup` loads that night.
  - Still to do on setup: saving, sharing and importing your own presets; the welcome card for a
    new install; the confirmation before a $0 rebuy or add-on clears recorded purchases (PP-014);
    locking the bounty type after the first knockout (needs the Bank); the currency picker (Tools).
  - The clock (portrait, S2 and S4): `ClockModel` runs it from the saved `ClockAnchor` (play time
    is read from the monotonic clock, never counted), freezes the blinds at the first start, and
    plays the Kit's `ClockCues` each second (a haptic and a gold flash for now; the sounds come in
    phase 5). The screen: the eyebrow with Paused and Final minutes, the time (gold, red in the
    last tenth, dimmed when paused), the level bar, blinds and ante now and next, ⏮ −1 ▶/⏸ +1 ⏭,
    players left, average stack and prize pool, the next break, when the night ends, and the
    rebuy window. Breaks: the gold break pill, the note, "Add-ons close when the break ends", the
    colour-up card (chips drawn, steps in words, Color-up done with Undo), the next level and End
    break now. ⋯ → New tournament… resets the clock to setup. The screen stays awake while the
    clock runs. Checked in the simulator: start, a running clock that carried on through the app
    being killed and relaunched, pause (as S2_clock_paused), the level jumps, break 1, level 8 and
    break 2's colour-up (as S4_break_colorup), and the reset.
  - Still to do on the clock (the table view, setup strip, big moments and champion are done
    below): the bell (mute) and the cue sounds (phase 5). Checked live (2026-11-24): a level change's
    gold flash (frames 0.5 s apart: Level 6 at 0:01, then Level 7 at 20:00 with the border lit, gone
    by the next), and the clock finishing at the end of overtime (Level 12 "Final level", ⏭ off; at
    0:01 red with "Overtime +59:59", then "Finished", 0:00 dimmed, only ⏮ live, "Tournament
    finished"). The haptic can't be felt in the simulator; it goes out with the flash.
  - Bank tab (S5): `BankModel` makes every change to the saved `BankRecord` undoable (the last
    20; renaming isn't, as on Android). The screen: the subtitle (to collect, left and
    collected, or who won and what is still to pay), Collected and Paid out with their bars,
    Breakdown (a sheet of where the money comes from) and Structure (opens Payouts), Settle up
    once there is a champion, and one row per player with Buy-in, Rebuy, Add-on, Out and Paid in
    Android's cell states (dashed ring, gold with a count, a dot when closed, the place once out,
    the trophy, what is owed, a green tick once paid). Tap a name to rename; tap Rebuy or Add-on
    for one more while its window is open, hold for the count sheet. The knockout sheet (S5b)
    credits a player still in, one already out, or nobody, and in a mystery game draws the
    envelope; tapping a place brings the player back. Paid opens what they are owed (S5c).
    Settle up (S5e) ticks off each payment, and the last tick records everyone square. Bank
    files from before these fields still load. Checked in the simulator: the rows against
    S5_bank_rebuys_open, a knockout and its undo, the finished night, Settle up, and ticking it
    square. Also checked (2026-11-24): renaming (Marcus to Marco), the count sheet (Theo's rebuys
    to 2: $490 and its note, then Undo), the pay sheet (Marcus: 2nd $130, "paid in $50. Up $80",
    Mark paid, $320 still to pay) and Breakdown ($360 + $40 + $50 = $450).
  - Gaps filled (2026-11-23):
    - The launch screen is the app's black (`Assets.xcassets/LaunchBackground`, an Info.plist
      made by XcodeGen).
    - The payout structure editor (Android's PayoutStructureSheet), from Payouts' pencil and the
      Bank's Structure: preset with what 1st gets, rounding, places, each place's weight (checked
      to keep falling); read-only while the clock runs. Checked locked in the simulator.
    - Late entries and re-entries (S27): Late entry under the Bank's rows while the clock runs and
      late entry is open; a late arrival at today's price, or a player who is out buying back in.
      The clock, Payouts and the Bank count every entry. Checked (2026-11-24): Kai joining late
      ("4 of 10 left · $490 collected", the places of those out moving down one) and its Undo.
    - Tonight's players (S26): the people button on the Bank. Names typed in the Bank are kept
      with the day (`regulars.json`); tap one to seat them or free the seat, Add seats a new name
      (adding a seat when all are named). Checked: adding Kai seated a 10th player. Saved nights
      join the roster, and merging spellings gets a screen, with History.
    - The setup strip and mid-game panel (S1_panel_open): players, cutoffs, the ante and the break
      length and note any time; the money and blinds after "Unlock to edit…". A blind change goes
      through `ClockModel.keepingLevel`, which rebuilds the schedule and keeps the level and time
      played. Checked: the panel as Android's, and the 50 chip mid-game giving 800 / 1,600 on the
      same level.
    - Big moments (PP-111): after each knockout or bring-back the clock looks at the field with
      the Kit's `MomentTracker` (its marks saved with the setup, the first look at launch taking
      what is reached as old news); a new moment shows on the clock for half a minute. Once there
      is a champion, "Dana is the champion · See the results" opens the champion's screen (S29)
      with the payouts and "Pay out in the Bank". Checked: heads-up and the champion card (as
      S2_clock_moment and S2_clock_champion) and the champion's screen. `-demo endgame` loads
      three players left with the clock running.
  - Table view and landscape (2026-11-24, S3, from TableView.kt and TournamentOrientation.kt):
    `TableViewModel` decides the orientations (the app delegate hands them to UIKit). Portrait
    until the clock has started; then the Tournament tab follows the phone, and turned sideways it
    shows the table view (full screen over the tabs, no status bar): the time in the left 55%,
    blinds, ante and NEXT on the right (on a break, the colour-up and note, then the level after),
    the players left with the bubble or in-the-money pill, average stack, pool and next break
    along the foot, and Knock out, pause and ✕ fading to 40% after 3 s until a touch. ⤢ in the top
    bar forces it (the way in with rotation locked); ✕ holds the clock upright until the phone is
    held upright again. Other tabs stay portrait, and leaving the tab ends ⤢. Knock out opens a
    panel over the right side: who's out, then who knocked them out or nobody (Re-entry while late
    entry is open); it applies at once and a note bottom left offers Undo for 10 s. Big moments
    show over the time's column. Checked in the simulator: launching sideways straight onto it,
    turning, ⤢ and ✕ (both ways), a knockout to heads-up (as S3_table_moment and
    S3_table_undo), the panel's two steps (as S3_knockout_who and _by), and the champion.
    Also checked (2026-11-24): break 2 on the table view (the pill, "Color up the 25s, 100s and
    500s", then Level 9), Re-entry from the panel ("Theo re-enters · $40 paid") and Undo tapped
    from the table. Fixed: ✕ left the table view up when the phone wasn't reporting portrait or
    landscape (lying flat on the table, or not known yet): it cleared ⤢ but asked UIKit for any
    orientation. Now ✕ holds the clock upright until the phone is seen upright, as Android's
    TournamentScreen does on every exit. Checked: ✕ after ⤢ turns it upright; turned sideways it
    stays upright; upright then sideways again brings the table view back; ✕ while held sideways.
  - The note and the envelope (2026-11-24, from UndoSnackbar.kt, BankFeedback.kt and
    EnvelopeSheet.kt): every Bank action shows what it did in Android's words ("Theo is out in 9th ·
    Priya draws $6", "Rebuy for Sam · $40") over the tab bar (on the table view, in its foot) for
    8 s, with Undo, which takes back only that action. A mystery knockout opens "Priya draws" with
    the amount growing in on a gold card, the envelopes left and, at the end, what the champion
    takes. The Bank records a knockout once its sheet has closed, so the envelope can open. Debug
    builds take `-noteSeconds 60` (the simulator is slower than 8 s) and `-demo mystery`. Checked in
    the simulator: the envelope from the Bank (as S5d_envelope_reveal) and from the table view, the
    note and its Undo on both.
  - The bell, the welcome card and the $0 question (2026-11-24): the bell on the Tournament top bar
    (with a clock) and the Bank's mutes the cue sounds for this phone (`PhoneSettings`, UserDefaults;
    the vibration and flash still come; holding it for Sound settings waits for phase 5). A new
    install (no saved night at launch) shows the welcome card on the setup page (PP-113): "See
    starters" opens Presets, ✕ hides it for good. PP-014: leaving the Rebuy or Add-on field at $0
    while some are recorded asks "Turn rebuys off?"; Keep puts back the amount from before the edit,
    "Clear 1 rebuy" clears them (not undoable, as on Android). Checked in the simulator: all three.
  - Presets and the bounty lock (2026-11-24): Presets (S15) lists your presets (tap to load; ⋯ for
    Load, Rename…, Delete), "Save as preset…" (named "$40 · 20-min levels" to start; a name you have
    already replaces that preset) and the starters (⋯ adds "Copy to my presets"). Loading asks before
    replacing tonight's setup and is off once the clock has started; the mid-game setup panel has the
    row too. Presets are kept in `presets.json` in Android's preset format (`PresetCodec`). The bounty
    type is fixed after the first knockout ("Fixed now that someone is out."); with mystery bounties,
    once an envelope is drawn the bounty and a lower player count are too. Checked in the simulator:
    saving, loading a starter and a preset, renaming, and the bounty type lock. The chip set in a
    preset came with Tools' Chip set (see 8); sharing a preset as a file came with backups.
  - History (2026-11-24, S16, S26b, PP-037, PP-110): the Kit now has `NightCodec` (Android's night
    format, with its tests) and `PlayerPanel` (who a player could be, from HistoryPlayers.kt). Payouts
    shows "The night is over and everyone is paid. Save this night" once there is a champion and all
    are paid, then "Saved to History." It is dated today and named after the preset the setup still
    matches. Nights are kept in `nights.json` (Android's format); the Bank's regulars now count them.
    History has its own tab until the iPhone has Tools: the season (all time or a year) with its
    leader(s) and standings, the nights (latest first), a night in full with Share and Delete (Undo),
    and a player opened from the standings to merge with another name (keeping either) or separate
    one again, with Undo. `-demo history` loads a finished, paid night and four saved nights.
    Checked in the simulator: saving, the season, merging Dana R. into Dana and Undo, a night (as
    S16_history_night), and deleting it with Undo. Not yet: the CSV export (with backups).
    Also fixed: a refused rotation request crashed the app (its error handler ran off the main thread).

### 5. iPhone-only parts of the clock
These replace Android's live-clock notification and foreground service, which iOS doesn't have.
- **Live Activity** on the Lock Screen and in the Dynamic Island: the level, the blinds and the
  time left. `Text(timerInterval:)` counts down by itself, so there are no per-second updates.
- **Local notifications** scheduled for each level change, break and the one-minute warning,
  because the app may not be running when they come up. Reschedule them on pause, resume and edit.
- **Cue sounds:** convert the `.ogg` packs in `core/src/main/res/raw` to `.caf`, since iOS can't
  play Ogg. Play them in the app, and use them as the notification sounds.
- Keep the screen awake while the clock runs (`isIdleTimerDisabled`), and let the Settings turn
  that off.

- **Done (2026-11-24):**
  - Cue sounds: Android's two packs (Classic, Chimes) converted from Ogg to CAF (IMA4) in
    `PokerPayout/Sounds`, played by `CuePlayer` over other audio (which dips) and with the ring switch
    on silent, at the picked volume; the bell mutes them. Chimes is the pack until the host picks one
    (Hunter, 2026-12-15); Android starts on Classic.
  - Sound settings (Android's Cue sounds, S18): on/off, volume, the packs with each moment to hear,
    Vibrate, Flash and Keep the screen on. From the Tournament ⋯ menu and by holding either bell.
  - Notifications (`LiveClock`): one at each cue sound ahead (and a minute left where the pack has a
    sound), with that sound unless muted, rescheduled on any change; hidden while the app is on
    screen. The Kit gained `ClockCueTimes.upcoming` (iPhone only, tested) to list them.
  - Live Activity (`PokerPayoutWidgets` extension, `Shared/ClockActivityAttributes.swift`): the level,
    blinds, next and the time left on the Lock Screen and in the Dynamic Island; updated on every
    change while the app runs. It goes stale at the change and then shows the level after counting
    down, so one change with the app asleep still reads right.
  - Checked in the simulator: the Dynamic Island and Lock Screen, a "Level 7 · Blinds 1,500 / 3,000"
    notification arriving on the locked phone, the activity moving to Level 7, and Sound settings
    (muted: no sound was played). Not heard: the sounds themselves; not tried: Chimes in a
    notification, a break, a pause showing on the activity.
  - Your own sound (2026-11-26, Android's #21 and #22, S18): the Kit's `CustomCueSound` and
    `CustomCueSoundPrefs` (Android's six `cue_custom_*` keys, phone-only, in no backup) and `ClockCues`
    playing the file its peak before each change (part way in on a late look), falling back to the pack
    at the packs' lead when the file can't be opened; the minute warning and big moments stay on the
    pack. Android's `CustomCueSoundPreferencesTest` and `CustomCueTimingTest` ported (559 tests in
    all); left out: preload (none on iPhone) and the two-lookers test (one looker here). The app copies
    the picked file in (`CueSoundFiles`, as Music does), and Sound settings has Android's card: on (with
    no file, the picker), the length, Peak, Play to the end / Ends at, the preview bar with its Change
    mark, Choose another file and "Use Classic again", and the missing and can't-play notices. The
    notifications can't start part way or stop early, so they play a copy cut to the end mark (at most
    30 s) from Library/Sounds, scheduled its peak early. Checked in the simulator: picking a 6 s file,
    the peak at 1.5 s and the end at 4.9 s (saved under Android's keys, the notifications' copy recut),
    the preview bar, the clock playing the file 550 ms in on a look 0.55 s late so the peak landed on the
    change, the notifications' lead (1,077 s for a change 1,078.5 s off), a deleted copy showing "can't
    be found; playing Classic instead", and Use Classic again. Not heard: the sound itself.

### 6. Backups across phones
- Read and write the Android backup JSON (`core/backup`: `BackupJson`, `BackupCatalog`,
  sections), so a host can move tonight's game, presets and regulars from Android to iPhone and
  back. Share it as a file (Files, AirDrop).

- **Built (2026-11-24):**
  - The Kit's `Backup/`: `BackupJson` (the envelope, with Android's problems and limits), `JSONValue`
    (ordered JSON, written as Android indents it), `PrefsJson` (typed settings), `RegularsCodec`,
    `NightCsv`, `BackupMerge` (Add's rules for presets, nights and names), `AndroidGame` (Android's
    tournament, timer and Bank files key by key, older keys included) and `BackupContents` (a whole
    backup: open, preview, write). 356 tests, among them Android's own `backup-v1.json` read with the
    values Android's test expects, and round trips.
  - The app's `Backups`: what's saved here as a backup (presets, History, regulars, tonight's game
    with its clock paused, the cue sounds' settings) and back; Add (with Undo) or Replace.
  - Backup screen (S17), from History's ⋯ and the Tournament ⋯ menus: Save backup… (Files), Send with
    AirDrop or Messages, Open a file… then "Restore this file?" (S17_backup_preview). History's ⋯ also
    shares every night as CSV. Presets: Share as file, and Open preset file….
  - Fixed: the cue sounds' volume read back as 100% for most settings (phase 5).
- **Checked in the simulator (2026-11-24):** saving a backup to On My iPhone (the file read back on the
  Mac with all five sections and the Bank's lines), opening Android's own backup-v1.json (the preview as
  S17_backup_preview), Add ("Added 1 preset and 1 night in History") and its Undo, Replace (9 players,
  $12.50 buy-in, mystery bounties, Dana with two $10 rebuys, the clock paused at Level 3 after 40
  minutes, Android's night in History, its sound settings), and History's CSV (as NightCsv writes it).
  Not tried: sending with AirDrop, and a preset shared as a file or opened from one (they use the
  same file and Add rules as above).
- Left out: Android's tools section (Odds and Seat draw settings), and the currency. The chip set
  section (`chip_calculator_prefs`) is read and written since Chip set (see 8).

### 7. Ship
- Bundle id, icon, App Store name, privacy label (no data collected). TestFlight first, for
  Trevor and Hunter.
- Talk to Hunter about whether the iOS app joins master (its own CI job) or stays on this
  branch.
- **Done (2026-11-24):**
  - App icon: Android's own vector drawn at 1024 px, opaque, on its green, cropped as Android's
    launchers and the Play Store show it (`scripts/make-icon.swift` makes it again from the drawable).
  - Privacy manifest (`PrivacyInfo.xcprivacy`): no tracking, no data collected; the required reasons
    for UserDefaults (CA92.1) and the boot time the clock reads (35F9.1). App Store privacy label:
    "Data Not Collected".
  - `ITSAppUsesNonExemptEncryption` NO, so TestFlight asks no export questions.
  - A Release build for a real device (unsigned) builds clean, with the Live Activity extension
    inside and no demo code; the build has no warnings.
- **Decided (Hunter, 2026-12-15):** it ships from Fatline's Apple account (`DEVELOPMENT_TEAM`
  `APM4KN6ALX`, as the other apps), with the paid Android app's ID, `ca.fatline.pokerpayout`
  (`.widgets` for the Live Activity). Decided (2026-11-26): its own version numbers, from 0.1.
  The App Store name is "Poker Payout: Blind Timer" (it can still change before release).
- **On TestFlight (2026-12-16; merged into `master` the same day, #84):** App Store Connect record "Poker Payout: Blind Timer", Apple ID
  6848262691, SKU `poker-payout`, English (Canada), full team access. First build 0.1 (202612161803), uploaded with `scripts/testflight`.
  Internal group "Fatline" with Trevor in it, automatic distribution on. Hunter isn't added (that sends an invitation: Trevor's yes first).
  - The signing team is Fatline's (`APM4KN6ALX`). There are no entitlements or app groups.
  - Compared with Hunter's paid Play edition (`origin/play-store`): the Tools footer never said "free" and there are no donation
    links. Added its About group: Privacy policy (opens fatline.ca/apps/poker-payout/privacy) and Licences (the MIT notice and the
    font's OFL; the Apache License there is for Android libraries the iPhone app doesn't use).
  - The simulator is silent unless launched with `-sound` (`State/SimulatorSound.swift`).
  - Checked 2026-12-15, before joining master's app: `swift test` (559 tests), the unsigned Release build (no compiler warnings, no demo code), and in the simulator the running
    clock, About, Licences and the privacy link. Not checked: a signed archive, or any sound on a real iPhone.
  - The App Store listing, the iPhone privacy wording and the support page are drafted in `store/`.
  - The eight App Store screenshots are made (`store/screenshots/`, with how to take them again in its README).
- **Sounds: both packs have an open rights question.** The app bundles `blind_level_up.caf` (Classic, converted from Android's
  `blind_level_up.ogg`) and the seven `cue_chimes_*.caf` (Chimes, the default; ElevenLabs, made by Hunter 2026-10-31). Classic has no source or licence on
  record: Hunter's commit 00265fc (2025-12-13) added the WAV, and the file names no author. ElevenLabs' help pages say only output made on a
  paid plan may be used commercially, so Chimes depends on the plan Hunter had that day. If Chimes clears and Classic doesn't,
  remove Classic (saved "classic" choices must then fall back to Chimes).
- **Only Trevor or Hunter can do:**
  1. Hunter: where `blind_level_up` came from, and whether his ElevenLabs plan on 2026-10-31 was a paid one.
  2. Written permission to sell from Joshua Glenn and from Trevor, and Hunter's assignment to Fatline.
  3. Hunter: add the iPhone wording to the live privacy page (it describes only Android) and put up a support page.
  4. Paid or free on iPhone, and the price (recommended: CA$4.99 once, as on Play). Paid needs the Paid Apps Agreement.
- 1 to 4 are needed before it is sold, not for internal testing.
- **On Android, not on iPhone (not built: Trevor's call).** The Play branch adds nothing else to port (API 36 and tablet changes). From
  before it: Run it out sideways; the cards' flip; Pause on the live clock outside the app; a note in Tools, with a button, when
  notifications are off; Reset to defaults before the clock starts; the Odds and Seat draw settings and the currency in backups.

### 8. Tools tab
In the Android order: Chip set and Seat draw; Odds and Run it out, Side pots, Hand ranks; Split
the prizes (ICM, chip chop) and History; Sound and Settings (Currency, Backup). Odds
(`OddsEngine`) and `ChipDistributionOptimizer` are the biggest ports.
- **Built and checked in the simulator (2026-11-24):** the Tools list (as S7), Hand ranks (as S12),
  Side pots with Dana all in for 100 and Sam and Theo to 300 (main pot 300 for all three, side pot 400
  for two, adding up to 700) and New hand with Undo, Currency (as S25; Euro redrew Payouts), and History
  opened from Payouts inside Tools. What was built:
  - The Tools tab (S7) in place of the History tab: the tools in Android's groups; Sound (Cue sounds,
    Vibrate, Flash); Settings (Currency, Backup); the promise. Tools still to port showed dimmed as
    "Coming to iPhone soon" (none do since Odds). History is now a Tools page; Payouts' "Open History"
    goes there.
  - Side pots (S21): the Kit's `SidePots` with Android's tests (and its random check); the screen with
    names, chips in, Folded, add and remove, the pots and who can win each, a bet nobody matched, and
    New hand with Undo.
  - Hand ranks (S12): the ten hands with card faces, how ties break, and `SevenCardFrequencies` (tested).
  - Currency (S25): every currency with an example, saved under Android's key, the phone's region's on
    a first start; a change redraws every amount.
- **Seat draw (2026-11-24, S14, PP-036):** the Kit's `SeatDraw` (balanced tables, a fair shuffle,
  the high-card draw for the button with ♠ > ♥ > ♦ > ♣ breaking ties, the blinds after it, and
  Android's saved form) with Android's tests, chi-square checks included. The screen: who's playing
  (the Bank's names, or changed for this draw), players and seats per table, Draw seats, Deal for the
  button, Redraw and Deal again with Undo, a tie line, and Share. Seeded from the system's secure
  generator. The clock's final table now reads its seats per table. Checked in the simulator: 9 at 5
  a table (5 and 4), the deal (K♠ took the button, blinds wrapping to seats 1 and 2), a Q♠-over-Q♣
  tie, and Undo.
- **Split the prizes (2026-11-24, S22):** the Kit's `DealMath` (ICM by each stack's chances of each
  place, the chip chop, cents shared by largest remainder so each way adds up exactly, Save for the
  winner and its limit, and the problems: missing chips, no prizes, a place paying more than the one
  above) with Android's tests. The screen: the players still in from the Bank (or typed), their chips,
  ICM and chip chop side by side, the prizes from tonight's payouts or typed, Save for the winner, and
  Start over with Undo. Checked in the simulator: Dana 12,000, Marcus 7,500, Priya 4,500 for $225,
  $130 and $95 (ICM $171.99, $149.09, $128.92, matching a separate calculation; chip chop $177.50,
  $146.56, $125.94; both $450), $50 kept for the winner (the rest, $400, shared), removing a player
  while typing (this crashed at first: fixed), and Start over with Undo.
- **Chip set (2026-11-24, S11, PP-033, PP-091 #3 and #9):** the Kit's `ChipDistributionOptimizer`
  (exact stacks closest to the shape, with the bitset reach tables, under what you own too) and
  `PlanStacks` (PlanStacksUseCase: the stack, the reserve check, the cheapest single-colour fix, the
  color-up plan with spares) with Android's tests, the 115,000-call sweep and brute-force oracles
  included (39 tests), and `ChipSetPrefs` (Android's `chip_calculator_prefs` keys). The chip set is
  saved in `chipset.json` under those keys; Backup reads and writes its section ("Chip set" in the
  preview); a preset can include it ("Include the chip set", on once the set is yours; the row says
  "chip set"; loading one replaces yours); the clock colors up through your chips and the break
  screen draws and names them in your colours. The screen: chips you own (steppers by 5, the colour
  sheet with Remove and Undo), each player's stack as piles, the reserve check, short with the fix
  and the stack once added, the color-up plan, and stack settings (own stack, keep back with the
  Tournament's estimate, most colours, shape); Reset with Undo. Checked in the simulator: the
  500-chip set for 9 (4 × 25, 4 × 100, 3 × 500, 3 × 1K; 24 more stacks, 18 kept back), the color-up
  (54 yellows needed, short 35, counted for 27 stacks), a stepper (100 to 105), adding red and blue
  (a picked colour's value followed it only after a fix), Remove and Undo, Reset and Undo, 20,000 a
  stack (short 17 yellow 1,000s, 8 stacks now), the set kept after a relaunch, and the preset switch.
  Checked (2026-11-24): the break screen in your colours (the 25 made orange in Chip set; break 2
  drew orange 25s and said "every 40 orange 25s for 1 yellow 1,000").
- **Odds and Run it out (2026-11-24, S8, S9, S10, PP-028):** the Kit's `Cards`, `HandEvaluator`,
  `OddsEngine` (exact enumeration within the budget, else seeded Monte Carlo in batches, as an async
  stream of snapshots that stops when cancelled; the next-card breakdown and outs), `OddsInsights`
  (hand and draw labels, who is ahead now, outs grouped as people say them, "By the river", run-it-out
  boards), and from the screen's ViewModel the pure parts: `OddsTable`, `OddsKeypad`, `SlotCodec` and
  `RunItOutDealer`. Android's tests with their exact counts (the 133,784,560 seven-card and 2,598,960
  five-card hands, brute-force cross-checks, the exact equity goldens, preflop sanity, next-card
  breakdowns, insight goldens, and the ViewModel's keypad, seat and run-it-out tests): 75 tests.
  Monte Carlo and run-it-out draws use SplitMix64, so a seed replays the same cards on the iPhone but
  not Android's; their tests check the same properties, and the pinned seed-42 board is the iPhone's
  ("6c Ad"; Android's "7c 4d"). The Kit's seat is `OddsSeat` (the app has a Payouts `SeatState`).
  The screen: the live status, the board, seats with Favourite / Ahead right now / hints, equity
  numbers and bars, the seat menu (fold, swap, random hand, clear, remove), Add player, the
  rank-then-suit keypad docked at the bottom (Random, Done, delete, used cards struck), New hand and
  Clear table with Undo, the four-colour deck, the next-card grid, "Why" and "By the river"; the
  table is saved and comes back. Run it out: the board dealt a street at a time, swings, Wins /
  Holds / Splits, "The sweat" (Swift Charts), the outs as cards, Run again and Run it twice.
  Checked in the simulator: A♠K♠ against a random hand (about 67%), the mockup hand (56.06 against
  43.94 exact over 990 runouts, "Nut flush draw + gutshot", "Overpair, queens", 16 of 45, the Why
  sentence, By the river 36/32/19/8 and 48/38/7/7), New hand with Undo, the table back after a
  relaunch, and run it out to the river (Player 2 holds), the turn at 36.4 against 63.6, and run it
  twice (a run each, 50/50). Fixed: the sweat chart's numbers overlapped where the lines cross.
  Not like Android yet: the landscape run-it-out view, and the cards' flip animation (a scale-in here).
  The keypad (2026-12-06): Android's side dock is for a short landscape window, which only tablets,
  foldables and split screen reach (Android holds phones upright outside the clock), so the iPhone has
  no case for it. What applies is the short window: under 600 pt (an iPhone SE's 598 pt) the header
  drops the status while the keypad is open. Checked in the simulator: hidden on an iPhone SE with the
  keypad open and back once it closes; kept on an iPhone 18 Pro. Android's shared rows (suits in the
  ranks' rows) need a page under 336 pt wide, which no iPhone has.
  While the Undo note is up (8 s) it covers the keypad's second row, as Android's snackbar does.
- **Music (S17, done 2026-11-24):** the Kit has Android's `Playlist` (add, remove, move, select,
  shuffle with its own order, repeat off / all / one, next and previous that skip missing songs),
  `PlaylistCodec` (Android's saved JSON, format 1), `TrackTitles`, and `MusicAutoPlay` /
  `MusicVolume` for "Play with the clock" (play while the clock runs, pause when paused or over; on
  breaks keep playing, pause or play quieter; cue sounds duck it). 32 tests with Android's inputs.
  The app's `MusicPlayer` plays with AVAudioPlayer: the place in a song is kept across pauses and
  relaunches, a call or alarm pauses it and it resumes after, unplugging headphones pauses it, and
  the Lock Screen shows the song with play, pause, next and previous. The Music screen (now playing
  with the buttons and the music's volume, Play with the clock with On breaks, the songs with Edit
  to move or remove, Add songs from Files, Built-in songs "None yet") and a Music row in Tools with
  its own play button. Backups carry the music settings (volume, auto play, on breaks) but never the
  songs, as on Android. Not like Android, on purpose: picked songs are copied into the app (iOS gives
  no lasting access to a file elsewhere), and the music plays on in the background and on the Lock
  Screen (Android pauses it when you leave the app unless the clock runs). Checked in the simulator
  with silent test files: adding three songs, play, next, repeat, tapping a song, moving and removing
  one (its copy deleted), the clock starting and pausing the music, the Tools row's button, and the
  list, song and place coming back after a relaunch.
- **Still to port:** nothing; the Tools tab is done.
- **Review before merging (2026-12-15); built on a Mac 2026-12-16 (560 tests, the simulator and unsigned Release builds, no warnings), checked in the simulator the same day, not yet on a phone:** Undo after a
  restored backup, late entries that could overwrite each other, late entries missing from a backup on
  Android, crashes when removing a player while typing (Side pots, Seat draw), notifications on the very
  first start, one sound per change with the music on, a changed phone time no longer moves the clock,
  and unreadable nights and presets are kept.
  - Checked in the simulator (2026-12-16): notifications refused before Allow are scheduled again after it; a late entry keeps its seat
    when the player count goes up (the new seat takes the next number); after restoring a backup the Bank is the file's and Undo is off;
    removing a player while typing in their field, in Side pots and in Seat draw, doesn't crash. Not tried: a late entry's backup opened
    on Android, a changed phone time.
  - Checked in the simulator (2026-12-16, on `master` after the merge): a damaged night and preset, and ones from a newer format, aren't
    shown and are still in the file after saving a night and a preset; a file that is damaged whole is kept beside as `.unreadable`.
  - On Trevor's dev iPhone (11 Pro Max, 2026-12-16, a debug build): "sounds work".
  - On Trevor's main iPhone (13 Pro Max) from TestFlight, 2026-12-16: the Lock Screen clock and a level change over his own music both work.
  - To check on a phone: first start, allow notifications, lock it; music on and the phone locked, one
    sound per change; music stopped from the Lock Screen just before a change, the change still sounds;
    removing a player while typing; the Live Activity.

## Open questions

- ~~An Apple Developer account for TestFlight and the App Store: whose, and under what name?~~
  Fatline's, as `ca.fatline.pokerpayout` (Hunter, 2026-12-15).
- ~~Should the iOS version follow Android's version numbers or have its own?~~ Its own, from 0.1
  (Trevor, 2026-11-26).
- Does Hunter want iOS changes in `CHANGELOG.md`, or a separate log in `ios/`?
- Building and running it doesn't touch Gradle. Never build the Android app locally from this
  branch, because Hunter's notes say local Gradle builds starve the machine.
