# Poker Payout on Google Play

Everything for the paid Google Play edition: how to build it, what goes in the store listing and what to answer in the
Play Console. Nothing here is read by F-Droid, whose listing is `metadata/en-US/`.

| | F-Droid and GitHub | Google Play |
|---|---|---|
| Module | `:app` | `:app-play` |
| Application ID | `com.huntercoles.pokerpayout` | `ca.fatline.pokerpayout` |
| Price | Free | CA$4.99 once, no ads and nothing else to buy; no Pro tier (decided 2026-12-16) |
| Publisher | Hunter Coles | Fatline Technologies Limited |
| Signed with | the release key (`keystore.properties`) | an upload key of its own; Google holds the app key |
| Built by | `scripts/release/release.sh` | `scripts/release/play.sh` |

It is the same app from the same sources. The Play edition changes three things, all in `app-play/src/main`: the footer on
Tools doesn't say "free", an About group links the privacy policy and the licences, and the licences screen carries the
MIT notice, the font's licence and the Apache License for the libraries. The version comes from `app/build.gradle.kts`.

The two apps install side by side and don't share data. To move from one to the other: Tools > Backup in the old app,
save the file, then open it from Tools > Backup in the new one.

**No donation links.** Google Play doesn't take payments outside its own billing, so the app, the listing and the privacy
page must not ask for donations or link to a page that does. `play.sh` and `PlayEditionTest` check the app.

## Build the bundle

```bash
scripts/release/play.sh
```

It writes `build/play/<version>/PokerPayout-play-v<version>.aab`, unsigned, and checks the application ID, the version, the
target SDK, the permissions, the licences, donation links and 16 KB pages.

## The upload key, once

Google signs what users install, with a key it keeps. The upload key only proves that a bundle came from you. Make it
outside the repository; keytool asks for a password, so put a new one in your password manager first:

```bash
mkdir -p -m 700 ~/keys && keytool -genkeypair -keystore ~/keys/pokerpayout-play-upload.keystore -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Fatline Technologies Limited, C=CA"
```

Back up the file and the password. If it is ever lost, Google can reset an upload key, so it isn't the end of the app. It
must not be the F-Droid release key. Then sign a bundle (jarsigner asks for the password):

```bash
scripts/release/play.sh --sign ~/keys/pokerpayout-play-upload.keystore
```

## The listing

| File | Where it goes | Limit |
|---|---|---|
| [title.txt](title.txt) | App name | 30 characters |
| [short_description.txt](short_description.txt) | Short description | 80 |
| [full_description.txt](full_description.txt) | Full description | 4,000 |
| `images/icon.png` | App icon | 512 x 512 PNG, 1 MB |
| `images/feature_graphic.png` | Feature graphic | 1024 x 500, no transparency |
| `images/phone/` | Phone screenshots | 2 to 8, the long side at most 2.3 times the short one |
| `images/tablet/` | 7-inch and 10-inch tablet screenshots | 16:9 or 9:16, each side 1,080 to 7,680 |
| [console-answers.md](console-answers.md) | App content: data safety, financial features, foreground service, gambling | |
| [privacy-policy.md](privacy-policy.md) | The page at fatline.ca/apps/poker-payout/privacy | |

Pictures: `python3 scripts/listing/feature_graphic.py --play` draws the feature graphic, and the screenshots come from
`PP_EDITION=play scripts/device/listing.sh` (see [docs/TESTING.md](../../docs/TESTING.md)).

## Looking ahead: Android 17

Google raises the target API every year. Targeting 37 will silence the level-change sounds with the screen off unless the
clock's service starts while the app is on screen; see "With the screen off" in [docs/SOUNDS.md](../../docs/SOUNDS.md).

## Before the first upload

The application ID, `ca.fatline.pokerpayout`, was decided on 15 Dec 2026. It can never change after the first release.

The sounds are settled (15 Dec 2026, [docs/SOUNDS.md](../../docs/SOUNDS.md)). Only the owner can do these:

1. Have FTL's Play organization account verified, with a payments profile (a paid app needs one).
2. Put the privacy page online and open it once. The listing and the app both link to it.
3. Make and back up the upload key.
4. Record the foreground service video.
5. In the Console: create the app as paid, CA$4.99, before any release; enrol in Play App Signing; fill in the forms.
6. Upload to internal testing first, install it from Play on a phone, then send it for review.
