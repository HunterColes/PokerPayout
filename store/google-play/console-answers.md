# Answers for the Play Console forms

Each answer was read from the code, so check them again if the app changes. The policy pages were read on
2026-12-14; the links are in each section. The person who files the forms is the one who declares them true.

## App details

| Field | Answer |
|---|---|
| App name | [title.txt](title.txt) |
| Default language | English (United States) |
| App or game | App |
| Free or paid | **Paid**, CA$4.99. Set this before the first release: Google doesn't let a free app become paid |
| Category | Tools |
| Contact email | contact@fatline.ca |
| Privacy policy | https://fatline.ca/apps/poker-payout/privacy (text in [privacy-policy.md](privacy-policy.md)) |
| Contains ads | No |
| App access | All functionality is available without special access (no account, no login) |
| News app, COVID-19, government app, health | No to each |
| Advertising ID | Not used (the app has no AD_ID permission) |

## Data safety

[Google's page](https://support.google.com/googleplay/android-developer/answer/10787469). The form is needed even
when nothing is collected.

- Does your app collect or share any of the required user data types? **No.**

Why that is right:

- The app has no INTERNET permission (`scripts/release/play.sh` fails a bundle that asks for it) and no ads,
  analytics or crash library. Google counts data as collected when it leaves the device; data only processed on the
  device doesn't have to be disclosed.
- Share, Save backup and Save as CSV hand data to an app or a place the user picks. Google exempts a transfer that
  follows a specific action by the user, where the user reasonably expects it.
- Android's own backup can copy the app's data to the user's Google account. Android does that, under the user's
  settings, and the publisher never sees it. Google's page doesn't mention it; the privacy policy does.

## Financial features

[Google's page](https://support.google.com/googleplay/android-developer/answer/13849271). Every app fills this in.

- **My app doesn't provide any financial features.**

Why: the app adds up numbers the user types (buy-ins, prizes, who owes whom). It doesn't hold, move, lend or
exchange money, connects to no bank or payment service, and can't go online. "Settle up" is a list on the screen
with boxes to tick.

## Foreground service

[Google's page](https://support.google.com/googleplay/android-developer/answer/13392821). The app declares one type,
`FOREGROUND_SERVICE_SPECIAL_USE`, for `LiveClockService`. Google reviews every type by hand, and this is the form most
likely to draw a question.

- **Use case:** Other (special use).
- **What it does:**
  > Poker Payout is a blind clock for a poker tournament at home. The host taps Start, and the blinds go up every few
  > minutes for the rest of the night. While the clock runs and the app is out of sight or the screen is off, this
  > service shows an ongoing notification with the current level, the blinds and the live countdown, with a Pause
  > button, and plays the sound that tells the table a new level has started. If the host is playing their own music in
  > the app, it keeps playing while this service runs. It starts only from a clock the user started, and it stops when
  > the app is opened again, when the tournament ends or is reset, or after the clock has been paused for 30 minutes.
- **What the user loses if it is deferred or interrupted:**
  > The level change is missed. The table hears it at the moment it happens, and the players post the next blinds by
  > it. If the task is deferred, the sound is late and hands are played at the wrong blinds. If it is interrupted, the
  > host has to keep the screen on and watch the clock all night.
- **Why no other type fits:**
  > Its job is the countdown and a short sound every few minutes, and it runs the same with no music at all, so media
  > playback doesn't describe it. It is not location, data sync, a call or a connected device. A short service ends
  > after about three minutes and one level is usually longer. An alarm can't show a running countdown.
- **If Google asks about the music:** background music is a use Google lists under the `mediaPlayback` type. If the
  reviewer wants that type, either add it to the service, or pause the host's music while the app is out of sight.
- **Video:** Google wants a link. Record the phone's screen, about 40 seconds, and upload it to YouTube as unlisted:
  1. Open the app on the Tournament tab and tap Start clock. Allow notifications.
  2. Go to the home screen. Pull down the shade: the clock is there, counting down.
  3. Turn the screen off and on: the clock is on the lock screen.
  4. Let a level end with the app out of sight, so the sound is heard and the notification changes level.
     Use "Remove one minute" first to get close to the end.
  5. Open the app again: the notification goes away.

## Gambling

[Google's policy](https://support.google.com/googleplay/android-developer/answer/9877032).

- **Is it a gambling app?** No. Users can't wager, win or lose anything in the app, and it links to nowhere they can.
  There is no gambling app declaration to file.
- **Content rating questionnaire (IARC).** Category: Utility, productivity, communication or other. Answer each
  question by what the app does:

| Question | Answer |
|---|---|
| Violence, fear, sexuality, language, controlled substances | No |
| Gambling with real money, or anything with a cash value | No |
| Simulated gambling (the user plays a gambling game for no money) | No: nobody plays poker in the app |
| Gambling themes or references, if it is asked | Yes: it is about home poker games, and shows playing cards and chips |
| Users interact or share content with each other, shares location, digital purchases | No |

If a question reads so that the odds calculator or "Run it out" (it deals
the board for hands the user typed, with no bets) counts as simulated gambling, say yes and take the higher age rating.

- **Target audience:** 18 and over only. That keeps the app out of the Families rules.
- **If a reviewer asks what the app is:**
  > Poker Payout is a timer and a calculator for people who play poker together at home, at their own table with their
  > own cards and chips. There is no game, no wager, no virtual currency and no prize in the app, and it has no internet
  > access. It times the levels and adds up the numbers the host types in.

## Countries

Decided (Hunter, 2026-12-16): the United States, Canada and every other country except the EU's, mainland China and South
Korea, the same as the iPhone app. Leave any other country out if Google flags it.
