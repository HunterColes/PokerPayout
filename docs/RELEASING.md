# Releasing Poker Payout

One command tests, builds, signs, verifies and ships a release to GitHub. F-Droid then
picks it up from the git tag without anyone touching fdroiddata, except in the few cases
listed under [When F-Droid needs a merge request](#when-f-droid-needs-a-merge-request).

```bash
# 1. Write the blurb (outside git, or under build/ which is ignored)
mkdir -p build/notes && $EDITOR build/notes/1.2.0.md

# 2. Rehearse: changes nothing, builds in a throwaway clone with the debug key
scripts/release/release.sh --bump minor --notes-file build/notes/1.2.0.md --repro-check

# 3. Ship it (from the main checkout, on master)
scripts/release/release.sh --publish --bump minor --notes-file build/notes/1.2.0.md

# 4. Follow F-Droid
scripts/release/fdroid-status.sh 1.2.0
```

Every script prints one line per stage. Full logs and artifacts go to
`build/release/<tag>/` (or `<tag>-dry-run/`).

The paid Google Play edition is a separate module with its own application ID, key and script
(`:app-play`, `scripts/release/play.sh`): see [store/google-play/README.md](../store/google-play/README.md).
Nothing on this page applies to it, and it changes nothing here.

## One-time setup

| What | How | Status |
|---|---|---|
| Release signing key | `scripts/release/new-signing-key.sh` creates `pokerpayout-release-2026.keystore` and `keystore.properties` (both gitignored, chmod 600) and pins the new fingerprint in `metadata/com.huntercoles.pokerpayout.yml`. **Back up both files together.** `scripts/release/verify-signing.sh` checks them without printing secrets. | Owner, once |
| JDK 21 | `sudo apt install openjdk-21-jdk-headless`. It's already installed here as `/usr/lib/jvm/java-21-openjdk-amd64`. | Done |
| GitHub CLI | `gh auth login` with the `repo` scope | Done |
| GitLab token | Needed only for fdroiddata merge requests. See [GitLab token](#gitlab-token). | Owner, before the first new-key release |

Nothing goes in `~/.gradle/gradle.properties`. Gradle reads signing from
`keystore.properties` at the repo root. It falls back to `RELEASE_*` Gradle properties or
`ORG_GRADLE_PROJECT_RELEASE_*` environment variables.

## Release notes

The notes file is Markdown. If the first line is `# Title`, it becomes the release title
(`v1.2.0 Title`), the commit message and the tag message. The rest becomes the GitHub release
body. Below it, the script adds GitHub's generated "What's Changed" (every PR merged since the
last tag, with a full-changelog link), then the APK's SHA-256 and the signing certificate
fingerprint.

```markdown
# Smoother tournament timer

- Timer keeps running when the screen is off
- Fixed payout rounding for odd player counts
```

From the same notes, `release.sh` writes F-Droid's "What's New" to
`metadata/en-US/changelogs/<versionCode>.txt`. It turns the Markdown into plain text, keeps
whole bullets, and stays under F-Droid's 500-character limit (`char_limits.whatsNew` in
fdroidserver; F-Droid would otherwise cut the text mid-word). F-Droid reads that file from
the tagged commit: `fdroid update` scans `metadata/<locale>/` in the app's source checkout,
alongside fastlane and Triple-T layouts. Pass `--fdroid-notes file.txt` to write it yourself.
Without `--notes-file`, the script drafts notes from `git log <last tag>..HEAD`.

## What `release.sh` does

| Stage | Dry run (default) | `--publish` |
|---|---|---|
| preflight | Problems are warnings, except missing tools or JDK | Every check must pass: main checkout, `master`, clean tree, in sync with `origin`, `gh` logged in, tag and release free, versionCode above F-Droid's, `verify-signing.sh` passes, F-Droid's buildserver has the JDK the build needs |
| unit tests | `testDebugUnitTest`: every module's JVM tests; fails if a module runs fewer tests than it declares (`--skip-tests`) | same |
| device tour | `scripts/device/tour.sh --release --stop` (the R8 build that ships) if present, holding `/tmp/pokerpayout-emulator.lock` so it never fights an agent for the emulator (`--skip-tour`) | same |
| bump | versionName (`--bump` / `--version`), versionCode +1, metadata mirror rebuilt from fdroiddata's current file plus the new `Builds` entry, What's New file, commit | same, committed on a new local branch `release/vX.Y.Z` in the main checkout |
| build | `clean :app:assembleRelease`, signed with the debug key | signed with the release key |
| APK checks | name, package/version, not debuggable, no INTERNET permission, v2 signature, no baseline profile, embedded commit = release commit, signer vs `AllowedAPKSigningKeys` (a mismatch is a warning; `--require-release-key` makes it fatal, exit 3) | signer mismatch is fatal |
| repro check | `--repro-check`: fresh clone, F-Droid's signing-config strip, `gradle clean` + `gradle assembleRelease` from `app/`, byte compare outside the signing block | on by default |
| ship | prints what it would do | master is protected (PR + green CI), so: push `release/vX.Y.Z`, open a PR with the notes, wait for every check, merge it with a merge commit (the one PR that isn't squashed: the APK embeds its commit hash), tag the release commit itself (the exact commit that was built and verified), push the tag, `gh release create` with the APK, check that F-Droid's `Binaries:` URL serves the same bytes, and return the checkout to an up-to-date `master` |

If anything fails before the release branch is pushed, `--publish` deletes its local branch
and leaves you on `master` exactly as before. After the push nothing is rolled back: a red CI
leaves the PR open for a fix, and a failed `gh release create` prints the exact command to
retry with.

## How F-Droid picks up a release

Measured on 1.1.12:

| When (UTC) | What |
|---|---|
| 2025-12-14 01:29 | GitHub release + tag `v1.1.12` |
| 07:41 (+6 h) | `checkupdates bot` commits "Update Poker Payout to 24" to fdroiddata (`UpdateCheckMode: Tags`, `AutoUpdateMode: Version`: it reads versionName/versionCode from `app/build.gradle.kts` at the newest tag and copies the previous `Builds` entry) |
| 18:04 (+16.5 h) | buildserver builds `v1.1.12` from source, downloads the GitHub APK named by `Binaries:`, copies its signature onto its own unsigned build with apksigcopier and verifies it: "compared built binary to supplied reference binary successfully" |
| same day | f-droid.org serves our signed APK (byte-identical to the GitHub asset) |

Expect 1–3 days in general. `fdroid-status.sh` shows each stage: tag on origin, GitHub asset,
fdroiddata build entry and pinned key, buildserver log (monitor.f-droid.org) and publication.

## Reproducible builds

F-Droid only publishes our APK if its own build from the tag is byte-identical outside the
APK Signing Block. What that takes, with evidence from this repo:

* **Same JDK major as F-Droid.** F-Droid's buildserver is Debian 13 (trixie) since 2026, and
  its only JDK is OpenJDK 21. Toolchain auto-download is off (`buildserver/provision-gradle`).
  javac 21 and javac 17 produce different dex: rebuilding v1.1.12 with JDK 21 changed
  `classes2.dex`, because javac 21 emits `MethodParameters` for mandated/synthetic
  parameters. Rebuilding with JDK 17 at a different path, with Temurin instead of
  Debian/Ubuntu OpenJDK, gave a byte-identical APK. Vendor, patch level and path don't
  matter; the major version does. See [JDK](#jdk).
* **Build from the exact tagged commit, tree clean.** AGP writes
  `META-INF/version-control-info.textproto` with the commit hash into the APK. The
  `packaging.excludes` entry for it does not remove it. `release.sh` commits first, then
  builds, and checks the embedded hash.
* **Clean build, no caches.** `--no-build-cache --no-configuration-cache --no-daemon`.
  F-Droid deletes `build-cache/` via `scandelete`.
* **No baseline profiles** (already stripped in `app/build.gradle.kts`).
* **v2 signing, one signer.** minSdk 26 means AGP signs v2 only. F-Droid's signature copy
  and its `AllowedAPKSigningKeys` check both work on v2.
* **Signing config may be stripped.** F-Droid deletes `signingConfigs { … }` blocks and some
  `signingConfig = …` lines before building (`remove_signing_keys` in fdroidserver; regexes
  `^[\t ]*signingConfigs[ \t]*{[ \t]*$`, `^[\t ]*signingConfig\s*[= ]\s*[^ ]*$`,
  `.*android\.signingConfigs\.[^{]*$`, `.*release\.signingConfig *= *`; lines starting with
  `//` are kept). In our `app/build.gradle.kts` that removes the whole `signingConfigs`
  block. The top-level `keystoreProperties`/`keystoreValue` code and the multi-line
  `signingConfig = if (…) {…} else {…}` are kept, and the latter falls back to the debug
  config. The script stays valid Kotlin: `--repro-check` builds exactly that stripped file.
  The signature is ignored by the comparison.
* **Check a build change on GitHub first.** `gh workflow run device.yml --ref <branch> -f
  job=measure` builds the release APK, rebuilds it F-Droid style in a fresh clone (signing
  stripped, from `app/`) and compares the two with `apkdiff.py`, then measures the APK and its
  cold start. Use it for anything that touches the build (toolchain, R8, resources) before
  `release.sh` meets it.
* No container is needed: no build step depends on the OS, and the path doesn't leak. The
  old `Dockerfile` (Ubuntu 22.04 + OpenJDK 17) and its Windows helper `docker-shell.bat` are
  how 1.1.0–1.1.12 were built on Windows. They were removed in 1.3.x, since they couldn't build
  with the JDK 21 toolchain; the v1.1.12 tag still has them.

## JDK

All modules use `jvmToolchain(21)`; bytecode targets stay at 17. `release.sh` picks a JDK of
that major, preferring Debian/Ubuntu OpenJDK (`PP_JDK_HOME` overrides). It runs Gradle with
it and makes it the only toolchain Gradle may use. If the modules ever ask for a JDK that
F-Droid's buildserver doesn't have, `--publish` refuses (`--ignore-fdroid-jdk` overrides).

If F-Droid's buildserver moves to a newer Debian with a different default JDK, there are
two fixes:

* move `jvmToolchain` to that JDK in all five modules and release; or
* add a `sudo:` block to the fdroiddata recipe that installs the old JDK, as `cube.run.yml`
  does for 17 on trixie: `echo "deb https://deb.debian.org/debian bookworm main" >
  /etc/apt/sources.list.d/bookworm.list`, `apt-get update`, `apt-get install -y -t bookworm
  openjdk-17-jdk-headless`, `update-java-alternatives -s java-1.17.0-openjdk-amd64`.

## When F-Droid needs a merge request

Version bumps never need one. `checkupdates` handles tags, versionName/versionCode,
changelogs, descriptions and screenshots (from `metadata/en-US/` in this repo), new
dependencies, targetSdk/compileSdk bumps (the buildserver installs SDK platforms on demand)
and Gradle/AGP updates that still run on its JDK.

You need an fdroiddata MR when the recipe or the pinned facts change:

| Change | MR content |
|---|---|
| **Signing key** (the 2026 key change) | `AllowedAPKSigningKeys`, `disable:` on old-key builds |
| JDK the build needs ≠ buildserver JDK | `sudo:` block (see [JDK](#jdk)) |
| APK name or tag scheme (`Binaries:`, `UpdateCheckMode`) | those fields |
| Product flavors, `subdir`, NDK, extra build steps, `prebuild`, `srclibs` | build entry fields |
| versionCode scheme (e.g. per-ABI codes) | `VercodeOperation` |
| New anti-feature (ads, tracking, non-free network service) | `AntiFeatures` |
| Categories, donation links, license, author fields | those fields |
| Builds that keep failing (to stop retries) | `disable:` on that build |

If F-Droid's build fails its reproducibility check, you don't need an MR. Fix the cause and
release a new version: the next tag gets a new build entry.

### Opening an MR without cloning fdroiddata

`scripts/release/fdroid-mr.sh` (dry run by default) downloads fdroiddata's current file,
applies the change and prints the YAML diff with the MR title and body. It saves them to
`build/fdroid-mr/<tag>/` for the manual route. With `--publish` it uses the GitLab REST API:
it reuses or creates your fork of fdroid/fdroiddata, makes one commit on a new branch started
from fdroiddata's `master` (`start_project`), and opens the MR. It won't open a second MR
while one for Poker Payout is still open.

Manual route (GitLab web editor, also needs no clone):

1. Sign in on gitlab.com and open
   <https://gitlab.com/fdroid/fdroiddata/-/blob/master/metadata/com.huntercoles.pokerpayout.yml>.
2. **Edit → Edit single file.** GitLab offers to fork the project. Accept.
3. Replace the content with `build/fdroid-mr/<tag>/com.huntercoles.pokerpayout.yml`.
4. Commit message: the MR title. **Commit changes** creates a branch in your fork.
5. **Create merge request** to `fdroid/fdroiddata:master`. Paste `build/fdroid-mr/<tag>/mr.md`
   as the description.

### GitLab token

Create it at gitlab.com → Preferences → Access tokens:

* scope: **`api`**. `write_repository` alone can't fork or open MRs. No other scopes.
* expiry: short (e.g. 30 days). It's only needed while the MR is opened.

```bash
umask 077; $EDITOR gitlab.token     # paste the token alone; file is gitignored
chmod 600 gitlab.token
```

`fdroid-mr.sh` refuses a token file that isn't chmod 600 or isn't gitignored. It sends the
token through a private curl config file, never on a command line, and never prints it.

## The 2026 signing key change (one time)

The password of `pokerpayout-release.keystore` is lost. That key signed 1.1.11 and 1.1.12
(certificate SHA-256 `0558e114…de7`). From the next release on, a new key signs the APKs.
Android won't update an app over a different signing key, so each user must uninstall and
reinstall once. Uninstalling deletes the app's saved data.

1. Owner: `scripts/release/new-signing-key.sh`. It creates the 2026 keystore and
   `keystore.properties`, and pins the new fingerprint in the in-repo mirror. Back up both
   files. Commit the mirror change, or leave it: `release.sh` accepts exactly that one-line
   change and folds it into the release commit.
2. Rehearse: `scripts/release/release.sh --bump minor --notes-file build/notes/1.2.0.md`.
   Preflight reports `rotation: F-Droid pins 0558e114…, this release pins <new>…`. The GitHub
   notes and the F-Droid What's New are prefixed with a plain reinstall notice, unless your
   notes already mention reinstalling. The mirror gets the new key and `disable:` on
   1.1.11/1.1.12.
3. Ship: `scripts/release/release.sh --publish --bump minor --notes-file build/notes/1.2.0.md`.
4. Right away: `scripts/release/fdroid-mr.sh`, then `scripts/release/fdroid-mr.sh --publish`.
   The MR:
   * sets `AllowedAPKSigningKeys` to **only the new fingerprint**. `fdroid update` drops every
     APK whose signer isn't listed (`get_apks_without_allowed_signatures`), so 1.1.11/1.1.12
     leave the index. Keeping both fingerprints would keep the old versions installable,
     which we don't want.
   * adds `disable: signing key lost; …` to the 1.1.11 and 1.1.12 builds. `fdroid update`
     then deletes their APKs (`delete_disabled_builds`), and the buildserver never tries to
     rebuild them (`trybuild` skips disabled builds; without `disable:`, removing their APKs
     would make it retry and fail every cycle on the old-key reference binary).
   * adds the new `Builds` entry and `CurrentVersion`/`CurrentVersionCode`, unless the
     checkupdates bot got there first.
5. Until the MR is merged, F-Droid's build of the new version fails its signer check
   ("supplied reference binary signed with … instead of …"). It isn't disabled, so the next
   cycle after the merge builds it. `fdroid-status.sh` shows the open MR and the pinned key.

## Refreshing the store listing

F-Droid shows what `metadata/en-US/` holds at the release tag: `title.txt`, `short_description.txt`,
`full_description.txt`, `images/icon.png`, `images/featureGraphic.png` and
`images/phoneScreenshots/`. A change there needs no fdroiddata merge request; it shows with the next
release.

| What | How |
|---|---|
| Phone screenshots | `gh workflow run listing.yml --ref <branch>` (never master; `-f variant=debug` for the debug build, release is the default). It runs `scripts/device/listing.sh` on GitHub's emulator, commits the pictures to the branch, starts CI on that commit, and uploads them with the tour's report as an artifact. Locally: `flock /tmp/pokerpayout-emulator.lock scripts/device/listing.sh --stop` |
| Feature graphic | `python3 scripts/listing/feature_graphic.py` (needs `python3-pil`). 1024 x 500: the felt and gold from `PokerColors.kt`, Barlow Condensed from `core/src/main/res/font`, the cards from `icon.png`. Run it again after changing any of those or its wording, and commit the PNG. Then run it with `--readme` too: the same table without the black ground, on transparency, for the top of the README (`docs/images/readme-table.png`) |
| Words | The three `.txt` files, by hand |

`listing.sh` plays one home game with the tour (`--list` shows the steps): nine named players, a $5
progressive bounty and $20 rebuys (seven pay in at the start), the clock on level 3 with two rebuys and
two knockouts, then the night played out to its settle-up, and the tools. Its `listing-shot-*` steps (`steps-listing.sh`) each end on a clean screen (no
snackbar or keyboard, the status bar in boot.sh's demo mode: 12:00, full battery), and their
screenshots become `01_clock.png` to `08_seat_draw.png` (`02_table_view.png` is landscape). Only a
run where every step passed copies them; it then removes any other picture in the folder. A failed
run changes nothing. `--copy-from <report>` copies the pictures of a run's report (the artifact)
without an emulator. To change a picture, change its step and keep its name in `SHOTS` in
`listing.sh`. Look at every picture before merging.

**A published picture's name is for good.** F-Droid copies each release's pictures into its repo
and never deletes one (fdroidserver#490), so a renamed or dropped picture stays on the listing
beside the new set, as four 1.1.x pictures did after 1.4.22 (`01_tournament`, `02_bank`,
`03_tools_splits`, `04_tools_odds`). Only F-Droid's admins can remove one, through
[fdroid/admin#377](https://gitlab.com/fdroid/admin/-/work_items/377). To show a different screen,
shoot it under an existing name, or add a new name. If a name must go, release first, then post its
path (`repo/com.huntercoles.pokerpayout/en-US/phoneScreenshots/<name>.png`) on admin#377.
Before the release, an old tag's checkout could copy it back.

The words: plain and short, leading with what the app does in the words people search for (poker
timer, blind clock, tournament, Texas Hold'em, payouts, chip calculator). Every F-Droid app is free
and has no ads, so offline and no internet permission go in the second paragraph, not the summary.
F-Droid's search has no keywords field: the name counts most, then the summary, then the
description, and the app needs every word of a search somewhere, so a word that never appears
(timer, say) is never found. The client shows only the description's first three lines before
"More". No "professional", "casino" or superlatives. The short description stays within 80
characters, with no full stop (`fdroid lint` flags punctuation in a summary). F-Droid has no
captions for screenshots, so the feature list in `full_description.txt` carries what they show.

## Files

| Path | Role |
|---|---|
| `scripts/release/release.sh` | the pipeline |
| `scripts/release/fdroid-status.sh` | where a version is in F-Droid's pipeline |
| `scripts/release/fdroid-mr.sh` | fdroiddata MR via the GitLab API |
| `scripts/release/new-signing-key.sh` | one-time key creation (owner runs it) |
| `scripts/release/verify-signing.sh`, `VerifySigning.java` | checks `keystore.properties` against the keystore and the pinned fingerprint, prints pass/fail only |
| `scripts/release/play.sh`, `lib/check_aab.py` | builds and checks the Google Play bundle (`:app-play`); see [store/google-play](../store/google-play/README.md) |
| `scripts/release/lib/apkdiff.py` | F-Droid-equivalent APK comparison (stdlib only) |
| `scripts/release/lib/fdroid_strip_signing.py` | re-implementation of fdroidserver's signing-config strip |
| `scripts/release/lib/metadata.py` | version bump, fdroiddata YAML edits, notes → What's New |
| `metadata/com.huntercoles.pokerpayout.yml` | mirror of fdroiddata's recipe, rebuilt from upstream on every release |
| `metadata/en-US/` | title, descriptions, images, `changelogs/<versionCode>.txt`, read by F-Droid from the tag |
| `scripts/device/listing.sh`, `scripts/device/steps-listing.sh` | the listing's phone screenshots, shot on the emulator ([Refreshing the store listing](#refreshing-the-store-listing)) |
| `.github/workflows/listing.yml` | the same on GitHub's emulator, committed to the branch |
| `scripts/listing/feature_graphic.py` | the listing's feature graphic, and with `--readme` the README's table picture |
