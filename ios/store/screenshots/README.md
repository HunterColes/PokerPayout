# App Store screenshots

The eight 6.9-inch pictures (1320 x 2868) to upload, in order. Upload the PNGs here, not the ones in `raw/`.

`raw/` holds the plain simulator pictures. `swift scripts/store-shots.swift` (from `ios/`) puts each caption above its picture;
change a caption there and in `../listing.md`, then run it again.

## Taking them again

On the iPhone 18 Pro Max simulator with a debug build, always silent (`-mute`), with the status bar set by
`xcrun simctl status_bar <udid> override --time "2026-12-15T09:41:00.000-06:00" --operatorName "" --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3`
(the offset is the Mac's time zone; check that the Lock Screen says 9:41). Save each with `xcrun simctl io <udid> screenshot raw/<name>.png`.

| Picture | Launch with | Then |
|---|---|---|
| 1-clock | `-demo endgame -demoSecondsLeft 760` | Tournament tab |
| 2-table | the same | the table view button; wait for its buttons to dim |
| 3-bank | the same | Bank tab |
| 4-payouts | `-demo finished` | Payouts tab (it is greyed while the clock runs) |
| 5-settle-up | `-demo finished` | Bank: clear Sam's and Jo's buy-ins, Settle up |
| 6-lock-screen | as 1 | lock the phone, allow Live Activities |
| 7-odds | any | Odds: K♠ Q♥ against Q♦ J♦ on K♦ 7♣ 2♦, then Done |
| 8-chip-set | `-demo finished` | Chip set |
