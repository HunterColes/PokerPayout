# Poker Payout for iPhone: App Store listing (draft)

To paste into App Store Connect once Trevor and Hunter agree. Adapted from Hunter's Google Play listing (`store/google-play/`
on the branch `play-store`), with only what the iPhone app does. `python3 store/check_listing.py` checks Apple's length limits.
Never mention another phone platform or ask for donations here or in the app: Apple rejects both.

## Name (30)
Poker Payout: Blind Timer

## If the name is taken
Use "Poker Payout: Home Game Clock" (29 characters). The name under the icon stays Poker Payout.

## Subtitle (30)
Home game clock and settle-up

## Promotional text (170)
Run your home poker night from one phone: blinds that rise on time, payouts that add up to the cent, and who owes whom at the end. No ads, no account, works offline.

## Description (4000)
A poker tournament timer and blind clock for home games, with payouts that add up to the cent and a record of who paid what.

Enter the players, buy-in, rebuys, add-ons and bounties once. The clock raises the blinds on schedule, the payouts follow the prize pool, and Settle up says who owes whom at the end. Made for a Texas Hold'em home game, and fine for any tournament poker.

Poker Payout is a tool for a game you play in person, with your own cards and chips. You can't play poker or place a bet in it, and it never handles money: it counts what you type in.

One purchase. No ads, no subscription, no account, nothing else to buy. It works offline and never sends your game anywhere.

TOURNAMENT CLOCK
• Set up the night once: players, buy-in, bounty, rebuys and late entry (each with a cutoff), add-ons, food and an optional house rake. Save it as a preset, or start from a ready-made night
• Blinds from four numbers: game length, level length, starting stack and smallest chip. Every level is a multiple of your smallest chip, and a setup that can't work says why and offers the nearest fix
• A blind timer with big digits, the next level, ±1 minute nudges, breaks with a note and a big-blind ante. It keeps time with the phone locked or the app closed
• The running clock on the Lock Screen and in the Dynamic Island, with a cue sound, a vibration or a flash for each new level
• Color-ups on breaks, and overtime levels if the game runs long
• Turn the phone sideways for a full-screen table view, with knockouts right from the clock
• The big moments on the clock: the bubble, in the money, the final table, heads-up and the champion

THE BANK AND PAYOUTS
• Track buy-ins, rebuys, add-ons, knockouts, bounties and who has been paid, with Undo
• Pick tonight's players from the people you've played with
• Late arrivals and re-entries, each with its own buy-in and stack
• Bounties three ways: standard, progressive (half now, half onto the winner's own bounty) or mystery envelopes
• Top-heavy, standard and flat payouts, or your own weights. The places always add up to the prize pool
• Settle up at the end: the fewest payments so everyone is square, with a tick for each
• Share the payouts or the settle-up as text

TOOLS
• Chip set: a chip calculator for starting stacks from the chips you own, and a color-up plan
• Seat draw: random seats and the high card for the button
• Texas Hold'em odds for two to ten hands, and run it out card by card
• Side pots when someone is all in
• Hand ranks
• Split the prizes: a deal by ICM or chip chop
• History: saved nights, season points and a CSV export
• Cue sounds, your own sound for a new level, and music from your Files that plays with the clock
• Your currency: $, €, £, ₹, ¥, kr and more, or none
• Backup: your nights, presets and tonight's game in one file you keep

Everything you enter stays on your phone.

## Keywords (100, comma-separated, no spaces)
holdem,tournament,texas,chips,calculator,icm,odds,bounty,rebuy,buyin,side,pot,host,level,ante,seat

## Support URL
Not live yet: https://fatline.ca/apps/poker-payout/support (404 on 2026-12-15). The text is in [support.md](support.md).

## Privacy policy URL
https://fatline.ca/apps/poker-payout/privacy (live, but it describes only the other phone's app; the iPhone wording to add is in [privacy.md](privacy.md))

## Category
Primary: Utilities
Secondary: Entertainment

## Age rating
Answer by what the app does. Gambling: No. Simulated gambling: None, since nobody plays poker or bets in it (Odds and Run it out
deal cards for hands you type, with no bets). Contests: None. Unrestricted web access: No. Messaging, user content, ads: No.
Everything else: None. If a question reads so that Odds or a poker theme counts, say yes and take the higher rating.

## Price and availability
Decided (Hunter, 2026-12-16): CA$4.99 once for the whole app, as on Google Play. No Pro tier, now or later. iPhone only: turn off Mac and Apple Vision Pro (untested there).
Countries, decided (Hunter, 2026-12-16): the United States, Canada and every other country except the EU's, mainland
China and South Korea (their rules aren't checked).
Drop any other country that objects. Selling needs the Paid Apps Agreement, with bank and tax details.

## Copyright
2026 Fatline Technologies Limited

## App privacy (the privacy label)
"Do you or your third-party partners collect data from this app?" → **No, we do not collect data from this app.** The label then
reads **Data Not Collected**. True because the app makes no network calls; Share, Save backup and CSV send only what the user picks.

## Export compliance
No encryption of its own (`ITSAppUsesNonExemptEncryption` is NO, so it isn't asked at each upload).

## App Review contact and notes
Support: support@fatline.ca, +1 825-435-4385. No sign-in needed.

> Poker Payout is a timer and a calculator for people who play poker together at home, at their own table with their own cards and
> chips. There is no game, no wager, no virtual currency and no prize in the app, and it makes no network connections. It times the
> levels and adds up the numbers the host types in. "Settle up" is a list of who owes whom, with boxes to tick; no money moves.
> Background audio: the host can play their own songs (Tools > Music), which carry on with the phone locked.

## TestFlight
Feedback email: support@fatline.ca. The privacy policy URL is only needed for outside testers.

What to test:
> Run a pretend night: set it up, start the clock, lock the phone and wait for a level to change. Then knock players out in the
> Bank, pay the winners and settle up. Please listen for the sounds: Classic and Chimes, with the app open and with the phone locked.

## Screenshots (6.9-inch iPhone, from the simulator with the demo nights)
Made: upload the eight PNGs in [screenshots/](screenshots/), in order.

1. The running clock. "Blinds that rise on time"
2. The table view, sideways. "Big digits for the whole table"
3. The Bank. "Who paid, who's out"
4. Payouts. "Adds up to the cent"
5. Settle up. "The fewest payments, everyone square"
6. The Lock Screen with the clock. "Keeps time with the phone locked"
7. Odds. "Who's ahead, and by how much"
8. Chip set. "Stacks from the chips you own"
