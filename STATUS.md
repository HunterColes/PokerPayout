# Status

Now (2026-11-02): v1.4.28 (69) is published on GitHub
(https://github.com/HunterColes/PokerPayout/releases/tag/v1.4.28), carrying the 1.4.27 polish wave;
F-Droid picks it up from the tag (track with scripts/release/fdroid-status.sh 1.4.28). Since then
master has the yen step note fix (#65), one empty-state note (#62) and Chalk section labels (#71),
unpublished. F-Droid still shows four 1.1.x screenshots until fdroid/admin#377 is handled (PP-148).

Since 2026-12-16 master also has the iPhone app made ready for TestFlight (#84) and one required check, `gate`
(.forgejo/workflows/gate.yml, #85): tools/check.sh, the iPhone logic tests, or nothing for
documentation. A pull request merges once `gate` is green and it has one approval, as one squashed
commit (a release PR keeps its merge commit).
