# Poker Payout: notes for Claude

A free, offline Android app for home poker nights: tournament clock and blinds, payouts, a bank
that tracks who paid what, a house rake, and tools for the night (odds, chip set, seat draw, side pots,
splitting the prizes, history, music). Published on F-Droid and as
GitHub releases, with a paid Google Play edition being prepared. No ads, no accounts, no internet permission.

## Layout

| Module | What lives there |
|---|---|
| `app` | `MainActivity` wiring, release build config (R8, signing from `keystore.properties`) |
| `app-play` | The paid Google Play edition (`ca.fatline.pokerpayout`): the same app from `app`'s sources, plus a licences screen, a privacy link and a footer that doesn't say "free". Its store listing, form answers and how to build it: `store/google-play/README.md`. No donation links in it, ever |
| `core` | Design system (`core/design`: `PokerTheme`, `PokerColors`, `PokerType`, components), navigation, preferences, money and blind maths, the currency (`AppCurrency`), backups (`core/backup`), the cue sound packs and the music player (`core/audio`, docs/SOUNDS.md), the device-matrix test kit (`src/testFixtures`) |
| `tournament-feature` | Tournament tab (setup with the house rake and late-entry cutoff, presets and starters, clock, blinds, table view with Knock out, big moments and the champion's screen), the live clock notification and its service, and the Payouts tab |
| `bank-feature` | Bank tab: tonight's players (regulars), buy-ins, rebuys, add-ons, late entries and re-entries, knockouts and bounty types, and Settle up at the end of the night |
| `tools-feature` | Tools hub, grouped in the order of a night: Chip set and Seat draw (before the game); Odds and Run it out, Side pots, Hand ranks (during play); Split the prizes (the deal maker: ICM and chip chop) and History (end of the night); then Sound (Cue sounds, Music) and Settings (Currency, Backup) |

Jetpack Compose (Material 3), Hilt, MVI (`*Intent`, `*UiState`, `*ViewModel`), SharedPreferences.
Screens are a thin route plus a stateless `*Content(state, onIntent)` composable.

The iPhone app is in `ios/` (Swift, its own Xcode project, no part in the Gradle build); read
`ios/CLAUDE.md` before working there.

## Conventions

- **Money is whole cents (`Long`)** everywhere (`core/utils/Money.kt`). One payout calculation
  (`CalculatePayoutsUseCase`) feeds every screen; payouts plus the rake always add up to the pool to
  the cent. Show money through the shared currency formatter; never hard-code `$`.
- **Saved data:** anything a host would want on a new phone joins `BackupCatalog` (a coverage test
  enforces it); device-only state (permission prompts, picked music files) goes in `phone_prefs`,
  which no backup carries.
- **The clock never counts ticks.** Play time comes from a monotonic anchor, so sleep, process death
  and reboots can't make it drift (`TimerViewModel`; see `TimerViewModelTest`). Don't write
  preferences on every tick.
- **Design system first:** use `PokerTheme`, `PokerColors` tokens, `PokerType` and the components in
  `core/design/components` (the old off-palette colours are gone since 1.3.9; don't add raw colours).
  48 dp touch targets and TalkBack labels on everything tappable.
- **Strings go in `strings.xml`** as a file is touched. Copy is plain and short ("Paid", not "Payed").
- **Keep working features.** The owner's rule: a redesign may move a capability, never drop it. List
  anything removed and where its function went.
- **Saved data must survive updates.** Never rename a preference key; migrate once, with a test.

## Blind structure terms

- **Blind configuration:** game duration (hours), round length (minutes), smallest chip, starting
  chips. Regular levels = duration / round length (at least 2).
- **Ladder rules** (`BlindFittingAlgorithm`, `BlindLadderSearch`): the first small blind is the
  smallest chip, the last regular one is the starting stack, every level is a multiple of the
  smallest chip, and every step grows between 1.3x and 2.0x (`BlindStructureConstants`). Among valid
  ladders it picks the one closest (in log space) to the ideal geometric curve, preferring values
  players expect (300 over 275). Setups with no valid ladder are rejected with a plain reason and
  the nearest fix (`BlindSetupAdvisor`).
- **Overtime:** up to 3 extra levels that double, revealed as play passes the planned duration.
- **Breaks** every N levels with a note; color-ups land on breaks; optional big-blind ante.

## Build and check

JDK 21 toolchain (F-Droid's buildserver has only JDK 21; bytecode targets 17). The gate CI runs:

```bash
./gradlew testDebugUnitTest lintDebug detekt
```

- Lint and detekt use baselines: **never regenerate a baseline** to get green.
- When several builds run at once, pass `-Dorg.gradle.jvmargs=-Xmx2g -Pkotlin.daemon.jvmargs=-Xmx1g`.
- Never run `./gradlew --stop`, and never `pkill -f` with a pattern that can match your own shell.

## Testing (details: docs/TESTING.md)

- **Unit tests** are JUnit 5 plus vintage; a guard fails the build if a module's tests silently stop
  running. Use fake clocks and seeded RNGs, never wall-clock budgets.
- **Screenshot goldens** (Roborazzi on Robolectric) live in `*/src/test/screenshots/`. Plain
  `testDebugUnitTest` verifies them; re-record on purpose with `goldens.yml` on GitHub. They are
  recorded on 6 cells (`DeviceMatrix.goldens`, plus `pinned` ones); review new ones by eye.
- **Layout checks** (`core` test fixtures: `DeviceMatrix`, `ScreenTestRule`, `LayoutAssertions`) run
  every screen at 8 sizes x 3 font scales and fail on clipped, ellipsized, broken-word or off-screen
  text, targets under 48 dp, overlapping targets, tappable things TalkBack can't name, and (on
  `phone` at font 1.0) text under WCAG AA contrast.
- **Property tests** (kotest-property through `forAll` in core's test fixtures): seeded, a failure
  shrinks and prints its seed. For the maths, and for process death (`BankTestKit.restartProcess()`).
- **Monkey** (`scripts/device/monkey.sh`, `monkey.yml` on every pull request): seeded chaos on the
  emulator, failing on a crash or ANR. **Mutation testing**: `gh workflow run mutation.yml`, by hand.
- **Device tour** on a headless emulator (never ask the owner to plug in a phone):

  ```bash
  flock /tmp/pokerpayout-emulator.lock scripts/device/tour.sh --stop
  flock /tmp/pokerpayout-emulator.lock scripts/device/tour.sh --release --stop
  ```

  The lock is shared by every agent and session; always take it. Check `uptime` first: heavy load
  (the owner runs Unity) breaks uiautomator. Reports land in `build/device-reports/<run>/`.
- **On CI instead of this machine:** every pull request also runs the tour on GitHub's emulator
  (`.github/workflows/device.yml`, debug and release; `gh workflow run device.yml --ref <branch>`
  for any branch). `gh workflow run goldens.yml --ref <branch>` re-records the goldens on GitHub
  and commits them to the branch. Local builds can starve the owner's machine (it runs Unity), so
  don't build locally unless the owner has said builds are fine; never run several at once.

## Git, CI and releases (details: docs/RELEASING.md)

- `master` is protected: PRs only, and the "Unit tests, lint, detekt" check must pass. Never try to
  bypass it. Auto-merge is on: open the PR, then `gh pr merge --auto --squash` with a short
  `--subject` ("1.3.8: Live clock in the notifications (#33)") and `--body`. **Squash every PR**
  (the owner's rule: one tidy commit per batch on master). The one exception is `release.sh`'s
  release PR, which keeps a merge commit: the APK embeds its commit hash, so the tag must be the
  very commit that was built and verified, and that commit has to be on master. Merged branches are
  deleted automatically.
- Waiting on CI: one silent background `gh pr checks <n> --watch`; don't poll from the conversation.
- **Versions:** each landed batch steps the patch version on master (`versionName`, `versionCode` + 1)
  and gets a `CHANGELOG.md` entry. Publishing is separate and only with the owner:
  `scripts/release/release.sh --publish` (PR, CI, merge, tag, GitHub release). F-Droid then builds
  the tag itself and must reproduce the APK byte for byte (`--repro-check`).
- **`STATUS.md`** holds the Now line — update it at the end of every session (`Now (YYYY-MM-DD): ...`).
- **Secrets never get read, printed or tested:** `keystore.properties`, `*.keystore` and
  `gitlab.token` sit untracked at the repo root (chmod 600). Signing checks go through
  `scripts/release/verify-signing.sh`, which prints only pass or fail.
- F-Droid still pins the old signing key until fdroiddata MR !51221 merges, so F-Droid users stay
  on 1.1.12 until then; GitHub releases carry the current version.
- F-Droid metadata mirror: `metadata/com.huntercoles.pokerpayout.yml`. Changes to fdroiddata go
  through `scripts/release/fdroid-mr.sh`; track them with `scripts/release/fdroid-status.sh`.
