# Status

Now (2026-12-22): 1.4.30 (71) is prepared and unpublished (master says 1.4.29 (70) until release.sh steps it; 1.4.29 itself is never published). It is the host-run polish pass (champion
stops the clock, "Everyone has bought in", chips check in Split the prizes, evened-out cue sounds), the
new blinds-up and game over sounds, API 36, the paid Google Play edition (`:app-play`) and the
unreleased #62, #65 and #71. Only the owner's release steps remain:

- GitHub and F-Droid: `scripts/release/release.sh --publish` from the main checkout. It steps the
  version again, so the tag is v1.4.30 (71), as 1.4.27 went out as 1.4.28. GitHub's master must have
  the forge's commits first.
- Google Play (CA$4.99 once, the US at launch): the list in store/google-play/README.md.

Not checked for this version: the device tour and `release.sh --repro-check` on the merged code.
Open: a deal can't be recorded in the Bank, so History keeps the structure's amounts.
Since 2026-12-27: the Bank says what is collected but not paid out (food, house rake; a public report of
"$125 against a $100 pool"). A report that the Bank resets after the app is killed did not reproduce on
the published 1.4.28 (emulator, API 34).

Before that (2026-11-02): v1.4.28 (69) is published on GitHub
(https://github.com/HunterColes/PokerPayout/releases/tag/v1.4.28), carrying the 1.4.27 polish wave;
F-Droid picks it up from the tag (track with scripts/release/fdroid-status.sh 1.4.28). F-Droid still
shows four 1.1.x screenshots until fdroid/admin#377 is handled (PP-148).

Since 2026-12-16 master also has the iPhone app made ready for TestFlight (#84) and one required check, `gate`
(.forgejo/workflows/gate.yml, #85): tools/check.sh, the iPhone logic tests, or nothing for
documentation. A pull request merges once `gate` is green and it has one approval, as one squashed
commit (a release PR keeps its merge commit).
