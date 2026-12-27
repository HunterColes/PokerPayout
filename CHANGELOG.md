# Changelog

Versions on master step up as each batch of work lands; a version is published (GitHub release, then
F-Droid) only when it has a tag. Published versions link to their release notes.

### 1.4.30 (being prepared, not published; 1.4.29 was never published)

- **Android 16:** the app is built for API 36 (it was 34), with the Android Gradle plugin 8.10.1. On
  tablets Android no longer lets an app turn the screen by itself, so the table view and Run it out fill
  the screen the way the tablet is held, and Run it out's landscape button is gone there.
- **A Google Play edition** (`:app-play`), for a paid copy on Google Play with its own application ID. It is
  the same app, plus a licences screen and a link to the privacy policy on Tools. The F-Droid and GitHub
  app stays free and open source, with the same ID and key. Its listing, the answers for Google's forms and
  how to build it are in [store/google-play](store/google-play/README.md).
- **A champion stops the clock:** the last knockout pauses it, so no more blinds are called out
  after the game is won. Undo that knockout and the clock runs again; a Bank reset or an added player leaves it paused.
  A clock that has run out no longer leaves the payouts locked.
- **Bank:** the menu has "Everyone has bought in" (one Undo takes it back). Once someone has won,
  the old rebuy note goes, and when everyone is paid it says where to save the night, until it is saved.
- **Bank:** when food or a house rake is part of what is collected, a line under the meters says so
  ("$125 includes $25 food, not paid out"): a new game starts with $5 food, so the Bank's total is more
  than the prize pool.
- **Split the prizes:** under the players, the chips typed against the chips sold tonight, so a
  miscounted stack shows before anyone agrees to a deal.
- **Payouts:** when whole percentages don't add up to 100 (50, 29, 22) they show to the tenth, and add
  up to 100.
- **Fixed:** the champion screen's close button sat under the status bar; a schedule with one level
  played read "50 / 100 → 50 / 100"; the pool breakdown's "Total pool" included food, and is now
  "Total to collect".
- **Sounds:** Classic's blinds-up sound is new, with the same deep swell as before, a little warmer.
  Chimes' game over fades in and is quieter. The cues are much closer in loudness. Classic's blinds-up
  and Chimes' new level are louder, break ends and the big moments softer, the one-minute warning easier
  to hear, and three Chimes sounds no longer start with a click. A big moment's sound waits for "blinds
  are up" to finish.
- **Payouts (#65):** when the rounding step leaves everything to 1st, the note says so for every such
  table, not only when the pool is under one step.
- **Empty lists (#62):** History, Music and Tonight's players share one empty-state note with an icon, a
  title and a line saying what will show up there.
- **Section labels (#71):** the plain section headers in Chip set, Seat draw, the History player sheet,
  Side pots, Split the prizes and Run it out are in Chalk like the rest. Gold stays for live state and results.

## [1.4.28](https://github.com/HunterColes/PokerPayout/releases/tag/v1.4.28) (2026-11-02)

Published as 1.4.28 (versionCode 69): 1.4.27 plus the device tour fixes, since release.sh steps
the version. Everything below and in 1.4.26 ships in it.

### 1.4.27 (on master, not published)

A polish pass across the Tools, Payouts and sound screens:

- **Payouts (#12, #49, #50):** "Structure" and "Round to" are labelled like the other sections, the
  big first-place figure is measured to fit instead of guessed, and the place, name and amount sit
  on one line with the share bars in line under each name. A long name and a big pool no longer
  break words: the amount moves under the name when they do not share a line. A pool smaller than
  the rounding step (yen, say) says so instead of quietly paying 1st everything.
- **Odds, Run it out and Hand ranks (#13):** Run it out's board captions are in capitals like Odds,
  its Outs and Result cards get gold headers, "Run it twice" sits under its button, section gaps
  match the other tabs, and the Royal flush line reads "one suit · the best hand there is".
- **Side pots, Split the prizes and History (#14):** typed chip counts show their commas, the Pots
  card counts the pots, spacing matches the other tools, and a long name with a big prize in
  History sits on its line or under the name rather than breaking it.
- **Tools, Currency, Backup and Music (#15):** Music's empty list says so like History's, the
  lock-screen block on Tools has its divider, Currency rows match the other cards, and Backup's
  problem note is read out by TalkBack.
- **Cue sounds (#40):** the switch and "Use <pack> again" say what they do, the Classic description
  and screen subtitle are shorter, and the notices for a missing or refused file are checked at
  every size.
- **Top bar subtitle (#55):** at large text on a small phone, a subtitle like "4 players · 2,450
  in" wraps to a second line instead of ending in "...". Odds hides its status while the keypad is
  open on a short screen, to keep room for the card being filled.
- **Segmented control (#61):** the picked label stays readable while the control is disabled.
- **Under the hood (#46, #53):** the device tour follows the "Most colours in a stack" label and
  the Tools step scrolls back to the tools; chip set numbers got names (four detekt baseline
  entries gone).

## 1.4.26 (on master, not published)

Your own cue sound, a Chimes pack, and a polish pass across the app:

- **Chimes sound pack (#7):** Cue sounds has a new pack, Chimes, with bell sounds for every moment
  (new level, breaks, the last minute, big moments, the champion). Each previews on Cue sounds and
  plays on the clock like the other packs.
- **Your own cue sound (#19, #20, #21, #22):** Tools > Cue sounds has a Your own sound card above
  the packs. Pick any sound file on the phone, set where its peak is and where it ends, and preview
  it: a bar shows what plays and marks the change. The clock starts the sound early so its peak
  lands right on the level change; when a level is shorter than that, it plays part way in rather
  than late. If the file goes missing the picked pack plays instead, and the screen says so. The
  file stays on this phone: no backup carries it.
- **Bank header never cut (#24):** on a small phone or at large text, the Bank's "5 of 5 left ·
  $25 collected" line moves under the title and wraps, instead of ending in "…".
- **Tournament setup (#8):** the welcome card names the real button ("Start clock"), the presets
  row hint is one short line, a setup with no valid ladder says "Needs a fix" in red beside
  Blinds, and starter rows put the buy-in first, like saved presets.
- **Payouts (#4):** "Round to" sits above its control, like Structure, so it no longer wraps at
  large text.
- **Bank and its sheets (#9):** "Structure" fits on one line, the pool breakdown and Pay out show
  their amounts the same way, section labels match, and Settle up puts a big amount under a long
  name instead of breaking the name.
- **Chip set and Seat draw (#10):** stack shapes use the usual radio buttons, the settings rows
  match, "Most colours in a stack" replaces a label that wrapped, and two tables sit side by side
  only where each has room.
- **Clock, breaks, table view and champion (#11):** the clock no longer jumps when you pause, the
  top bar drops the part of its subtitle the clock already shows when text is large, Undo sits
  beside "Color-up done", and the champion's payout rows fit long names and big amounts.
- **Under the hood (#4, #5, #6):** spacing and type sizes come from the design tokens everywhere
  (no visible change). Tooling: the gate (`tools/check.sh`) runs in a fresh Gradle JVM so a lint
  crash can't break later builds (#38), and fails on a private host name in a tracked file.

## [1.4.25](https://github.com/HunterColes/PokerPayout/releases/tag/v1.4.25) (2026-10-29)

Published release: 1.4.23 and 1.4.24 below. What's new in the app:

- Sound settings in the clock's menu now opens the sound screen: the on/off switch, the volume
  and the sound packs with their previews, together. Back returns to the clock.
- One name for the mute: the clock's bell, the Bank's bell and the switch all say "cue sounds".
  Your saved settings carry over.
- "Test chime" is gone: the play buttons on the sound screen play the same sound, even while muted.

## 1.4.24 (on master, not published)

Sound settings, in one place (#79):

- **Sound settings opens its own screen:** the clock's ⋮ > Sound settings (and holding the bell)
  used to land on the top of the Tools list, with the sound controls far below. It now opens Cue
  sounds, which holds the switch, the volume and the sound packs with their previews; Back comes
  home to the clock. Tools > Sound and music keeps a Cue sounds row that says whether they are on
  and which pack plays, then Vibrate, Flash and Music as before.
- **One name for the mute:** the clock's bell, the Bank's bell and the switch all turn the same
  setting on or off, and now all say so: "Mute cue sounds" / "Unmute cue sounds", and "Cue sounds"
  on the switch. The switch says the music has its own volume: muting the cue sounds never stops
  the music. Saved settings are untouched (same keys).
- **Test chime is folded into the previews:** it played the picked pack's "New level" sound, which
  the play buttons on Cue sounds already do. Previews play even with the cue sounds off (hearing
  one is the point), and the screen says so.
- **"Chime" is now "cue sound"** everywhere you read it: the app, the store description and the
  README.
- About #79 (the test sound sounded distorted): the sound itself stays as it is. Anyone who
  doesn't like it can mute it with the bell or the switch, and Vibrate and Flash still mark each
  level.

## 1.4.23 (on master, not published)

The store listing, found by the words people search for:

- **The F-Droid summary and the description's first lines say what the app is:** a poker timer and
  blind clock for Texas Hold'em home games, with payouts and a bank. F-Droid's search has no
  keywords field, and the old text never said "timer", "Hold'em" or "calculator", so searches like
  "poker timer", "blind timer", "texas holdem" and "chip calculator" found nothing. Offline and no
  internet permission move to the second paragraph (every F-Droid app is free, with no ads).
- **A published screenshot's name is for good:** F-Droid never deletes a picture it has shown, which
  is why four 1.1.x pictures still sit between the new ones. `listing.sh` and RELEASING.md say so.
- The recipe mirror matches fdroiddata again (only 1.4.22 was built there, pinned to its commit).

## [1.4.22](https://github.com/HunterColes/PokerPayout/releases/tag/v1.4.22) (2026-10-11)

Maintenance update: everything in 1.4.0 to 1.4.21 below, published as one release.

## 1.4.21 (on master, not published)

Docs, store text and tour fixes:

- **The store listing describes the app as it is now:** late entry and the house rake in setup,
  starter nights, Knock out on the table view, the big moments, tonight's players, late arrivals
  and re-entries, Side pots, Split the prizes, music, currency and backup. The eight store pictures
  are shot again (the table view now shows Knock out). The README, the privacy page and the
  contributing guide say the same.
- **The device tour types only into the field it means:** a menu closing could hand the focus back
  to another field and scroll it under the tap, so a break's note now and then went into Rebuy
  (14-breaks). A field the page's edge cuts to a sliver is brought into view first, and nothing is
  cleared or typed until the right field has the focus.
- **Under the hood:** the launcher icon's folder is `mipmap-anydpi` (one lint baseline entry gone);
  `retired-goldens.sh` also finds screenshot goldens whose test is gone, and the 42 the removed
  tools left behind are deleted.

## 1.4.20 (on master, not published)

Core review:

- **Reset sees the cutoffs.** A setup whose only change was "rebuys until level N" or "late entry
  until level N" now offers Reset, which takes the cutoff back to none.
- **The music comes back up after a cue.** Opening the clock while the chime played cut it off and
  left the music (and other apps) dipped until the next cue; that cue then didn't dip the music.
- **A tap on the song that's loaded plays it from the start,** as a tap on any other song does.
- **A backup or CSV file that can't be reached any more** (access taken back, its app gone) says it
  can't be read or saved, instead of closing the app. The Payouts tab no longer closes on a saved
  game with no players either.
- **TalkBack:** snackbars are read once, not twice; a sheet's handle is named ("Drag handle");
  the steppers read the new count after each step.
- **One share sheet** for payouts, the settle-up, a setup, a seat draw and a night in History.
- **The launcher says "Poker Payout"**, as the store does (it said "PokerPayout").
- **Tidied:** leftovers of the cash game page and of the "Clock" tab name that was never used,
  unused parts of the on/off chips, sound, music and chip set code, and core's baselines (lint
  empty, detekt 92 entries to 9). Tournament defaults are whole cents like every other amount.

## 1.4.19 (on master, not published)

Tournament review, nothing you can see changes in English:

- **The clock's time is always in Western digits.** On a phone set to Persian, Arabic or Hindi it
  showed that language's digits, in a fallback font, sized for the clock's own figures.
- **One level builder:** the clock, the live clock notification, the Bank's cutoffs and the chip
  set's color-up plan all build their blind levels in one place instead of three.
- **Copy:** "Rebuys open until Level 6", with a capital L, as every other line says it.
- **Tidied:** the setup page's leftovers from before the Payouts tab took the structure (ten
  commands and their state nothing used), a "can't start" dialog nothing showed, and two unused
  clock formats. The module's detekt baseline went from 31 entries to 3 and its lint baseline is
  empty.

## 1.4.18 (on master, not published)

Bank review:

- **A $0 payout can't hide a prize.** With nothing to hand over, the pay-out sheet offers only
  Close, and the Bank no longer records a payout of nothing. Before, a player still in who was
  marked paid at $0 showed as paid for the prize they won later, and the settle-up left that prize
  unpaid. A payout saved that way can still be taken back with Mark not paid. A player who finished
  out of the money reads "Nothing to hand over."
- **A late arrival's name goes with Undo.** A name being typed into a late entry's row when the
  snackbar's Undo took the entry back no longer turns up on the next seat with that number.
- **Settle up says "the bank" throughout** ("counting what the bank has taken in and paid out").
- **Under the hood:** dead code and repeated rules gone, unused build dependencies dropped, and the
  Bank's lint and detekt baselines emptied (every entry was for code removed long ago). New tests
  for $0 payouts, the name after Undo, and the pay-out sheet's "Knockouts · 2 × $5" with a late
  entry's own bounty.

## 1.4.17 (on master, not published)

Tools review, nothing you can see changes:

- **Split the prizes** has a new test: tonight's players and prizes match the Payouts tab with a
  late entry, a re-entry at its own price and a house rake, to the cent.
- **Cleaner checks:** the Tools module's lint and detekt baselines were all for code removed long
  ago and are now empty; the odds engine's cancel tests no longer time themselves.
- **Tidied:** an unused History string, a theme applied twice on the Odds screen, and the seat
  draw's own copy of the name length limit are gone.

## 1.4.16 (on master, not published)

House rake:

- **A house rake in the setup**, with the money, beside "Late entry until": a percentage of the
  prize pool the host keeps, 0% to 25% in 0.5% steps, **0% unless set**. The note under the money
  says what the prize pool starts at after it.
- **It comes off the prize pool only** (buy-ins, rebuys and add-ons), rounded down to the cent, before
  the places are paid, so the places plus the rake add up to the money taken in, to the cent.
  Bounties (standard, progressive and mystery) and food are never raked.
- **Shown wherever the pool is:** the Payouts tab ("5% house rake −$22.50" under where the pool came
  from, and "With the $22.50 house rake: $450 taken in." under the places), the Bank's pool
  breakdown, the champion's screen, Settle up ("The bank keeps the 10% house rake, $45, for the
  host."), the share texts, and History (a House rake figure; a rake column in the CSV, before
  currency). The clock shows the prize pool after the rake.
- **Saved** with presets (starters take none), with the night in History, and in backups. A new
  tournament puts it back to 0%. Games, presets, backups and nights from before have none, so
  nothing changes for them.

## 1.4.15 (on master, not published)

A tidier Tools page:

- **Four tools are gone:** Outs & pot odds, Shot clock, Dealer's choice and Equity quiz. Their
  saved settings are left alone and no longer read, and a backup that holds them still restores
  everything else. Odds, Run it out and the clock's sounds and vibration are unchanged.
- **Split the prizes** (it was Deal maker): one line says what a deal is (the players left agree
  to stop and share the prizes still to win by their chips), and ICM and the chip chop are each
  explained in a few words above the amounts. With nothing typed yet it starts from tonight's
  players and payouts every time it opens, so a player knocked out since is gone from it. The
  maths is the same.
- **Side pots** says when it's for: when someone is all in.
- **The Tools tab in the order of a night:** Before the game (Chip set, Seat draw), During play
  (Odds, Side pots, Hand ranks), End of the night (Split the prizes, History), then Sound and
  music, then Settings (Currency, Backup). TalkBack reads each group's name as a heading.

## 1.4.14 (on master, not published)

Big moments: bubble, final table, champion:

- **The clock marks the night's milestones:** as knockouts are recorded (in the Bank, or with the
  full-screen clock's Knock out), a short banner on the clock says "On the bubble", "In the
  money!" (with what everyone left wins at least), "Final table" (everyone left fits one table of
  the seat draw's size, in a night that started on two or more) and "Heads-up" (by name). Upright
  it sits under the setup strip; sideways, over the time's column. The clock makes room for it:
  nothing covers the time or a control. It goes after 12 s; the "On the bubble / In the money"
  pills carry on. When one knockout brings two moments, the bigger shows.
- **The champion's screen:** the last knockout opens it in the clock's place: the name with a burst
  of gold (a steady gold card under Reduce motion), what each paid place won, and the way to
  History: "Pay out in the Bank" while anyone is owed, then "Save this night", then "Open History".
  ✕ or Back returns to the clock, where "Dana is the champion · See the results" leads back.
- **Undo and restarts:** an Undo of the knockout (or Bring back) takes its moment back, and
  recording it again shows it again; a restart never shows a moment twice; a late arrival or a
  re-entry neither takes a moment back nor shows it a second time.
- **Cue sounds:** every sound pack has two new slots, "Bubble, final table, heads-up" and
  "Champion". Classic plays its chime for the champion; the other moments show without a sound.
  TalkBack reads each banner as it comes.

## 1.4.13 (on master, not published)

Late arrivals and re-entries:

- **Late entry in the Bank:** once the clock runs, Late entry under the list takes a player who
  arrives late: their name, the buy-in paid at today's price ("Add · $50 paid") and a starting
  stack. One tap re-enters a player who is out as a new entry, with a new stack and a new buy-in;
  the entry that went out keeps its place and who knocked it out, and the new one says "Entry 2".
  Undo takes either back.
- **Late entry until:** a cutoff beside "Rebuys until" in setup (and in the panel over a running
  clock): no cutoff, or the end of a level. Re-entries follow it too. Presets save it; older
  presets load with no cutoff.
- **Re-entry on the clock:** the full-screen clock's Knock out offers Re-entry while anyone is out:
  who's back in, one tap, and the clock again.
- **Every amount counts entries:** the prize pool, the places paid, the payouts, the players left
  and the average stack all count each entry; each entry keeps the price it paid, as rebuys do. A
  knockout pays the bounty of the entry knocked out; a progressive re-entry starts with a fresh
  bounty; in a mystery game a late entry or re-entry adds one envelope with its bounty and never
  deals the others again.
- **One player, one line:** a player who re-entered settles up once for both entries, History lists
  them once at their best place (season points once), and the seat draw, the time bank and the
  deal maker name them once.

## 1.4.12 (on master, not published)

Regulars: tonight's players in a few taps:

- **Pick tonight's players:** while a seat in the Bank has no name, "Pick tonight's players" sits
  above the list (⋮ has it any time, for a late arrival). It lists everyone you've played with, from
  your saved nights and every name typed in the Bank, the ones who came to most of the last ten
  nights first. A tap seats someone in the first seat with no name, or adds a seat once every seat
  has one (up to 30); a tap again frees the seat. Type a new name to add them. Typing a name in the
  Bank still works, and remembers the name.
- **One person, two names:** in History, tap a player in the standings to merge their two
  spellings ("Mike" and "Mike R."), keeping whichever name you like, so their nights, points and
  wins add up. It applies at once with Undo, and Separate takes it apart later. Two people who
  played the same night can't be merged, and saved nights keep the names they were saved with.
- **In your backups:** the names and merges travel in the backup file (Tools > Backup) and in
  Android's own backup.

## 1.4.11 (on master, not published)

Your currency: €, £, kr, ₹, ¥ or none:

- **Pick how money shows** in Tools > Currency: $, € (12,50 € or €12.50), £, ₹ (in lakhs:
  ₹1,23,456), R$, kr, ¥ for the yen (whole yen, no cents), ¥ for the yuan, CHF, zł, ₽, or no symbol
  at all for a game played for points or chips. Each one is written its own way, the symbol before
  or after and the digits grouped as people expect. The Tools list shows which one is picked.
- **Everywhere at once:** the Bank, the payouts, the setup's money fields, the clock, History, the
  snackbars, TalkBack and every shared text follow the pick. Only the look changes: the amounts
  saved stay exactly as they were, so switching back changes nothing.
- **Yen:** money fields take whole yen, amounts show in whole yen, and the payout rounding steps are
  ¥100, ¥500 and ¥1,000.
- **Your phone's currency on a new install:** euros in Germany, rupees in India, yen in Japan, and so
  on; plain numbers where the app doesn't have the currency. Anyone updating keeps the $ they had.
- **The History CSV** gets a currency column (the symbol); the amounts stay plain numbers.
- **Backups** keep the currency with tonight's game.
- The Bank's Paid column icon is now a banknote with a tick, so it fits every currency.

## 1.4.10 (on master, not published)

Starter structures and a one-line welcome:

- **Starter nights:** the Presets sheet now lists four ready-made nights under your saved ones:
  Turbo (2 hours of 10-minute levels), Classic (3 hours of 20-minute levels with two breaks), Deep
  stack (4 hours, twice the stack, an ante from level 7) and Bounty night (Classic with a $5
  bounty). Each one fits the smallest chip you play with, so its blinds always climb cleanly from
  your chip to the stack. A tap loads one, with Undo; if you've changed the setup it asks first.
  Starters can't be changed, but ⋮ copies one into your presets, where you can rename and change it.
- **A welcome on a new install:** the first time the app opens, one line above the ticket says to set
  up tonight and press Start, or begin with a starter, and that everything stays on the phone. See
  starters opens them; ✕ hides it for good, and so does the first Start. Anyone updating from an
  earlier version never sees it.

## 1.4.9 (on master, not published)

A restored phone asks for notifications again:

- **The live clock on a new phone:** a phone restored from Google's backup, or moved by cable or
  Wi-Fi, came back sure it had already asked for notifications, so it never asked and the live clock
  stayed out of the shade and the lock screen. The app now asks Android each time instead of
  remembering, so the first Start on a new or restored phone asks. A phone that already said no isn't
  asked again; if the question was closed without an answer, it comes back at the next game's first
  Start.
- **The music stays on its phone:** the playlist and where a song was paused are no longer copied
  by Android's backup or a move to a new phone, since the songs picked are that phone's own files
  and can't play on another. They move once into a file of their own, keeping everything as it was
  on this phone. Your settings, presets, History and tonight's game still travel.

## 1.4.8 (on master, not published)

Three new tools for the table, in Tools:

- **Outs & pot odds:** pick the flop or the turn and your outs (or tap a common draw: flush draw,
  open-ended, gutshot and more) for the exact chance to hit, by the river and on the next card,
  with the rule of 4 and 2 beside it ("35.0%" and "Rule of 4: 36%" for a flush draw). Type the pot
  and the call for the share of the pot you need to win, and whether your outs cover it.
- **Side pots:** type what each player put in and tick who folded. The main pot and each side pot
  show how much is in it and who can win it, in whole chips; folded chips stay in, and a bet nobody
  matched goes back. New hand clears the chips, with Undo.
- **Deal maker:** the chop. The players still in come from the Bank and the prizes left from the
  Payouts tab (or type them), then each player's share by ICM and by chip chop, side by side, to
  the cent and adding up to the prizes exactly. You can save some for the winner and play for it.
- What you type in these tools stays while the app is open, so a trip to the Bank loses nothing.

## 1.4.7 (on master, not published)

Lighter and faster:

- **A smaller app:** the download is 2.14 MB, about 0.4 MB less than it would be. The app is in
  English, and it no longer carries the libraries' own few words (like "Dismiss") in 80 other
  languages.
- **A calmer clock:** while the clock runs, only what shows the time (the time left, the bar, the
  next break and the schedule) is redrawn each second; the blinds, the buttons, the table's numbers
  and the top bar stay put until something changes.
- **Quicker to open:** your saved settings start loading in the background as the app opens,
  instead of each screen waiting on them the first time it shows.
- **Behind the scenes:** an unused icon library is gone (the test build is 7 MB smaller), the
  tournament and tools code build side by side, and a new job on GitHub measures the app's size, its
  start-up time and whether F-Droid's rebuild still matches byte for byte. Test builds report any
  slow work on the main thread.

## 1.4.6 (on master, not published)

Knockouts from the full-screen clock:

- **Knock out on the clock:** the full-screen clock has a Knock out button beside pause: who's out,
  then who knocked them out (or Nobody), in two taps, with no need to leave the clock. It is the
  Bank's own knockout, so the place, the bounty (progressive too), the mystery envelope, the players
  left and the payouts come out exactly as from the Bank; a mystery knockout opens its envelope
  right there. At large text on a phone the button is the skull alone.
- **Undo on the clock:** the snackbar now shows on the full-screen clock too, bottom left, clear of
  the time and the controls. The Bank and the clock share one Bank, so the Bank's top-bar Undo can
  take back a knockout made from the clock as well.
- **The bubble:** the clock says "On the bubble" when the next player out finishes one place short
  of the money, then "In the money": beside the players left on the full-screen clock, beside the
  level on the upright clock.

## 1.4.5 (on master, not published)

A test lab that found five bugs, all fixed:

- **Mystery bounties:** a player joining after an envelope was drawn could make the night pay up to
  $9 more in bounties than was collected (nine players' $15 envelope wasn't in ten players' deal).
  The money not yet drawn is now dealt again into the envelopes still to come.
- **Live clock:** leaving the app and coming straight back, over and over, with the clock running
  could crash it (found by the monkey). The notification's service no longer stops while a new
  start is on its way.
- **Huge stacks:** overtime no longer doubles a big blind past what can be counted (a 500,000,000
  stack showed a negative big blind), and the setup advice never suggests such a stack.
- **Payout editor:** a turned tablet or a font change kept the weights and rounding you hadn't
  saved yet, as every other sheet does.
- **Payouts:** a place that would round to $0 isn't paid (27 players at $10 rounded to $10 paid 9th
  nothing); the places stepper stops at the most places that each pay something.
- **Easier to read:** each payout preset's 1st-place amount is full gold, the odds grid's cards
  already on the table are lighter, and Music's "On breaks" heading stays readable with the clock
  switch off.
- **New tests:** property tests that throw thousands of random nights, setups and amounts at the
  money and blind maths; checks on every screen for TalkBack names and WCAG text contrast; the
  clock, the Bank and the odds table surviving the app being killed at random; a seeded monkey on
  GitHub's emulator for every pull request; and mutation testing, by hand (79% of core's maths).

## 1.4.4 (on master, not published)

House cleaning:

- **Mystery bounties:** once an envelope is drawn, the player count can't go lower (fewer players
  would deal fewer envelopes and could leave the champion's pool at $0); the Players hint says so.
  A late entry still comes in, and Undo or a new tournament lifts it. Loading a preset keeps the
  bounty that dealt the envelopes.
- **No white flash at launch:** the launch screen, and Android 12's splash, are the felt green.
- **Snackbars:** a new one replaces the one showing at once, on every screen, instead of waiting
  behind it; the one replaced takes its Undo with it.
- Under the hood: release.sh finds the last release by the highest version tag, the device tour's
  break check allows any time up to 10:00, unused and duplicate launcher drawables are gone, and
  the changelog marks 1.3.14 as published.

## 1.4.3 (on master, not published)

- **Shot clock** (Tools): a countdown for each decision, 30, 45 or 60 seconds. The whole face is one
  big button: tap it for the next decision. A warning at 10 seconds and when time is up, with the
  Sound section's settings (a beep unless the sound is off, a buzz with Vibrate, a gold flash with
  Flash the clock). Pause, Resume and Reset. **Time-bank cards:** each player (the Bank's) gets up
  to five, and playing one adds 30 seconds, even just after time ran out; "Give everyone their
  cards back" with Undo. It keeps the screen on while it counts, and never touches the tournament
  clock or its chime.
- **Dealer's choice** (Tools): spin a wheel to pick the next game. Seventeen games with a short
  rules card each (Hold'em, Omaha, Big O, Stud, Razz, 2-7 Triple Draw, Badugi, Pineapple, Crazy
  Pineapple and more), nine on the first wheel; switch any on or off, and add up to eight house
  games. It never picks the game just played twice running, and with Remove animations on, the
  pick shows at once.
- **Equity quiz** (Tools): two or three hands face up, before the flop, on the flop or on the turn.
  Guess who's ahead, or how often the first hand wins; then see every hand's real odds, worked out
  exactly by the Odds screen's engine. Your streak, best streak and score stay on the phone.
- Backups take all three: the shot clock's settings and cards played, the wheel and its house
  games, and the quiz's settings and score.

## 1.4.2 (on master, not published)

- **Music** (Tools > Sound): a playlist of songs from your phone, added with the phone's file
  picker (no new permission, still no internet). Play, pause, previous and next, shuffle, repeat
  (all songs or one), move and remove songs, and a volume of its own. A song whose file has gone
  says "File not found" and is skipped.
- **Play with the clock:** the music starts when the clock runs and pauses when it's paused or
  over; on breaks it keeps playing, pauses or plays quieter, as you choose. It dips under the
  clock's sounds, plays on with the screen off, and keeps going in the background while the clock
  runs.
- **Cue sounds** (Tools > Sound): sound packs with a sound for each moment (a new level, a minute
  left, a break starting and ending, the game over), each played on a tap. *Classic*, the default,
  is the chime as before. Room for built-in songs and new packs (docs/SOUNDS.md); none ship yet.
- Backups take the sound pack and the music's settings; the playlist stays with the phone.

## 1.4.1 (on master, not published)

- **Backup** (Tools): one file with everything the app saves (presets, History and the season's
  points, the chip set, settings, sound and tonight's game), saved and opened through the phone's
  file picker, so it can live in Drive, Downloads or on a computer. No permission and still no
  internet. Opening one shows what it holds before anything changes, then *Add to this phone*
  (the presets and nights the phone doesn't have, with Undo) or *Replace this phone's data* (the
  app starts again on the backup's game; a running clock comes back paused). A file that isn't a
  backup, is damaged or comes from a newer version is turned away with a plain reason.
- **History's CSV as a file:** *Save as CSV file…* writes every night as a spreadsheet file (UTF-8,
  a header row); *Share as CSV* (formerly *Export as CSV*) still sends it as text.
- **Presets as files:** a preset's menu has *Share as file* ("Friday.json" for a friend), and the
  presets list has *Open preset file…*, which adds its presets with Undo ("Friday 2" when the name
  is taken by another setup). The Backup screen opens preset files too.
- Android's own backup now takes the same data as the backup file, and on Android 12 and up copies
  it to Google's cloud only when the copy is end-to-end encrypted, since it holds players' names.

## 1.4.0 (on master, not published)

- **The cash game folds into the Bank.** The Bank's Tournament / Cash game switch and the separate
  cash page are gone: a home night runs one way, through the Tournament, Bank and Payouts tabs.
- **Settle up:** once the night is over and someone's buy-in is still open, the Bank offers
  "Settle up": who pays whom so that everyone is square, counting what the Bank took in and paid
  out (it keeps the food money). It finds the true fewest payments (exactly, for nights of up to 10
  players), with a tick for each payment and Share as text for the group chat. Ticking the last one
  marks every buy-in and payout paid, so the night can go into History; Undo takes it back. When
  everyone paid in at the start, the Paid column does the job as before.
- Gone with the cash page: free-amount buy-ins and top-ups, the chip count check and splitting a
  difference. A cash game saved by 1.3.14 is left untouched on the phone and no longer shown.
- The store listing's fifth picture is now the settle-up.

## [1.3.14](https://github.com/HunterColes/PokerPayout/releases/tag/v1.3.14) (2026-10-07)

A new look, cash games and a clock on your lock screen: everything in 1.3.1 to 1.3.13 below,
published as one release.

## 1.3.13 (on master, not published)

- **Odds on small phones:** on the smallest phones at large text, the card keypad takes a row less
  (the suits join the ranks' last row), and the card being typed always scrolls into view, so the
  seats and "Add player" stay reachable while the keypad is open.

## 1.3.12 (on master, not published)

- **History** (Tools): once everyone owed is marked paid, the Payouts tab offers "Save this night".
  Saved nights keep the players in finishing order with what each paid in and won, knockouts and
  bounties, and the prize pool. History shows the season's points (players in the night minus your
  place, plus 1) with the player of the year, each night's summary to share as text, and an export
  of everything as CSV for a spreadsheet. All on the phone; no accounts.

## 1.3.11 (on master, not published)

- **Bounty types:** next to the bounty, choose Standard, Progressive or Mystery.
  - *Progressive:* a knockout pays half the victim's bounty at once and adds the other half to the
    winner's own bounty, shown under each name in the Bank.
  - *Mystery:* each knockout draws an envelope from a pool worth players × bounty (a few big, many
    small, listed before the start), opened on screen; the champion takes the envelopes left.
  - Undo puts everything back, envelopes included. Saved games stay Standard.

## 1.3.10 (on master, not published)

- **Presets:** save the night's setup (money, blinds, payouts and, if you like, your chip set)
  under a name, and load it next time in one tap, with Undo. Loading waits for a new tournament,
  so a game in progress can't change. Rename and delete them from the list.
- **Share the setup as text:** the money, every level and break with its color-up, and the
  payouts, for the group chat.

## 1.3.9 (on master, not published)

House cleaning and accessibility:

- The setup strip shows whole settings instead of cutting one off, at every phone width.
- The level-length field on the setup page is labelled "Level length" (it said "Levels").
- "Turn rebuys off?" is a sheet like the other confirmations, with a red "Clear N rebuys".
- TalkBack names the chip set's fields, and hears which odds seat is the favourite. Payout weights
  out of order show a warning sign, run-it-out lines have their own patterns, and setup menus tick
  the current choice, so nothing relies on colour alone.
- Under the hood: the unused database, old scaffolding, retired colours and build leftovers are
  gone, and the README and store description say plainly what the app is: free, no ads, no
  accounts, no internet permission.

## 1.3.8 (on master, not published)

- **Live clock in the notifications and on the lock screen:** while the clock runs and the app is
  out of sight, an ongoing notification shows the level, a live countdown, the blinds now and next,
  and Pause / Resume / Open buttons. Pausing there pauses the clock everywhere. On Android 13 and
  up the first Start asks once for permission to show it.
- **Quiet cues:** a vibration and a gold flash of the clock at each level change and with a minute
  left, for quiet rooms and muted phones. Each has its own switch in Tools › Sound; under Reduce
  motion the flash is a steady gold frame.
- New permissions for this: notifications, a foreground service while the clock runs in the
  background, keeping the processor awake for on-time cues, and vibration. Still no internet.

## 1.3.7 (on master, not published)

Small changes the owner chose:

- **Chip set:** the stacks kept back for rebuys and add-ons start from an estimate made from the
  Tournament's settings (about half the players rebuy when there's a cutoff, one each without
  one, one add-on each), with a line saying where it came from. Change it and your number stays;
  one tap goes back to the estimate.
- **Break screen:** once you've set up your chip set, the color-up uses your own chips and
  colours ("4 white 25s for 1 red 100").
- **Table view:** after ✕ in the turned table view, the clock stays upright for that turn only;
  turn the phone again and the table view comes back.
- **Tools:** the Chip set row now reads "Stacks from the chips you own, plus a color-up plan".

## 1.3.6 (on master, not published)

- **Cash game** (Bank): a Tournament / Cash game switch at the top of the Bank. Log buy-ins and
  top-ups, count everyone's chips at the end, and the app checks the chips against the cash before
  anyone settles: if they don't match, recount, or choose to split the difference across the
  stacks. Then it lists who pays whom, in at most one payment fewer than there are players, each
  with a "paid" tick, and shares it as text. Undo works throughout. The cash game is kept apart
  from the tournament: resetting one never touches the other.

## 1.3.5 (on master, not published)

- **Seat draw** (Tools): seats the Bank's players at random across one or two tables, kept within
  one player of each other, then deals a card to every seat for the button. The high card takes it
  (ties go spades, hearts, diamonds, clubs) and the next seats post the blinds. Redraw with Undo,
  and share the seating as text.

## 1.3.4 (on master, not published)

The Tournament tab is rebuilt around the clock.

- **Setup that folds into the clock:** fill in the night (players, money, blinds), press Start, and
  the setup folds away into a one-line strip above a big clock. Tap the strip to change things
  mid-game; money and blind fields stay locked until you choose "Unlock to edit".
- **The clock:** the level and its countdown in big steady digits, a progress bar, the blinds and
  what's next, ±1 minute nudges, and a strip with players, average stack and the prize pool. Below
  it: the next break, the projected end, and whether rebuys are still open.
- **Rebuys until level N** is set in setup and shown on the clock; the Bank closes the Rebuy column
  when it passes.
- **Breaks:** a break screen with the color-up (which chips go, what to change them for) and "End
  break now".
- **Turn your phone for the table view:** on the Tournament tab, turning the phone sideways shows
  the full-screen table view; turning it back shows the clock. Tablets and foldables rotate on every
  screen.
- **Tablets:** the clock and the blind schedule side by side. Small phones get a tighter layout that
  still fits the big digits.
- **Prize pool** on the clock now uses each rebuy's own price, like the Bank.
- **Testing:** the device matrix runs the real app on the emulator at small, standard, foldable and
  tablet sizes, at larger text and rotated, with a contact sheet of every screen.

## 1.3.3 (on master, not published)

The Bank and the Payouts tab are rebuilt.

- **Bank:** one compact row per player under a labelled header (Buy-in, Rebuy, Out, Paid), no more
  unlabelled emoji. A buy-in or rebuy is one tap, with Undo on the snackbar (the last 20 actions can
  be taken back). Knock a player out from a sheet that asks who did it, and their place shows in
  the Out column. The champion and every paid place get a pay-out sheet at the end of the night.
  Money meters show what's in and what's been paid; the pool breakdown shows rebuys and add-ons
  inside the prize pool.
- **Rebuy cutoff:** "rebuys until level N" closes the Rebuy column when the clock passes that level;
  add-ons stay open until the end of the first break after it.
- **Fair rebuy prices:** each rebuy and add-on keeps the price it was bought at, so changing the
  price mid-game no longer re-values earlier purchases.
- **Payouts tab:** the prize pool and where it came from, presets that show what 1st would get,
  rounding, a places stepper, share bars, the bubble, bounties, and Share as text.
- **5 players now pay 2 places** by default (was winner-takes-all).
- **Small phones and tablets:** on narrow screens closed columns fold into each row; on tablets the
  Bank shows In and Owed columns and keeps the breakdown open beside the list.

## 1.3.2 (on master, not published)

Chip set and Hand ranks join the makeover.

- **Chip set** (was the chip calculator): enter the chips you own, colour, value and count, and it
  plans every player's starting stack within what you have, with stacks kept back for rebuys and
  add-ons. If the set comes up short it says exactly what to add ("Short 10 green 25s for 5
  players"). A colour-up plan follows the clock's breaks. It updates live (no Generate button), and
  your old calculator settings carry over (check the counts once).
- **Hand ranks:** real card faces with the kickers dimmed, and how often each hand turns up in seven
  cards ("1 in 39" for a full house). Two columns on tablets; follows the four-colour deck setting.

## 1.3.1 (on master, not published)

The makeover begins: the design system, the new app frame, and the new Odds tool.

- **New look underneath:** Barlow Condensed with steady-width digits, the felt and gold colours
  refined, and shared buttons, fields, cards, chips and sheets with 48 dp touch targets and screen
  reader labels.
- **Four tabs:** Tournament, Bank, Payouts (new) and Tools. Every screen has its own header, Back
  from any tab returns to Tournament, and Tools screens keep the Tools tab selected.
- **Tablets and wide screens:** a side rail replaces the bottom bar from 600 dp, and screens are
  centred at a comfortable width.
- **Tools:** the tools as a list, with the chime volume and a test chime built in.
- **Odds:** pick cards on a docked keypad; odds update live with no Calculate button; each hand is
  described ("Nut flush draw + gutshot"); a grid shows which next cards change the lead; Fold, Swap,
  New hand and Clear table, with Undo; a four-colour deck option.
- **Run it out:** deal the turn and the river one at a time, or run it twice.
- **Fixed:** typing fast in the break note could drop or reorder letters.
- **Testing:** screenshot tests on 8 screen sizes (phones, a foldable, a tablet, landscape) at three
  font sizes, with automatic checks for clipped text and small touch targets.

## [1.3.0](https://github.com/HunterColes/PokerPayout/releases/tag/v1.3.0) (2026-10-06)

A real tournament clock, payouts that add up to the cent, and a 1.5 MB download.

## [1.2.0](https://github.com/HunterColes/PokerPayout/releases/tag/v1.2.0) (2026-10-05)

Correct odds and a crash-proof chip calculator; new signing key.

Older versions: see the [GitHub releases](https://github.com/HunterColes/PokerPayout/releases).
