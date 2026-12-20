# Project Status

A concise, public-safe snapshot of this repo's current state, kept up to date alongside
releases. For the full, detailed changelog see the README's Changelog section. This file is
meant for quick machine- or human-readable status checks without needing to dig through commit
history.

## Last verified
2026-12-21

## Version / branch
v0.41, branch `master`

## verified_code_commit
`7acf4e1` — the code state the "Completed since last update" and "Verification" sections
below actually describe. Updating this file is itself a commit after this one, so don't treat
this file's own latest commit as equal to `verified_code_commit`; run `git log -1 --
PROJECT_STATUS.md` for that (`status_source_commit`).

## Verification boundary
Everything below describes the published releases up to v0.41. Later commits on `master`, other
branches and open pull requests are not covered by this file: they have not been released and no
verification claim is made for them.

## Completed since last update
- v0.32: Fixed three Frame Table bugs found during a single bug hunt — the first captured cell
  disappearing after a savestate reload, a jump's first frame missing a pre-classify gate, and
  a same-kind trigger (dash/mash) crossing the 90-frame display cap being wrongly treated as a
  new trigger instead of a continuation. Peter's final call: jump removed entirely from the
  Frame Table (its variable, repeatable length was the root cause of nearly all these bugs);
  dash remains
- v0.33: Red Parry now blocks the first N hits then parries every hit from hit N+1 onward,
  instead of stopping after a single designated hit, and a follow-up fix stopped the hit
  counter from resetting itself mid-attack (found during manual testing on a 6-hit attack)
- v0.34: Added a Ryu SA3 Denjin Hadoken charge-level training display (Special Training mode;
  cumulative charge gauge + independent pure-charge-duration stopwatch); extended the Red Parry
  hit-count reset to also cover SA/projectile activations using an animation not registered in
  the frame-data table (e.g. Gouki SA1); renamed the entry scripts to match the repo rename
  (`3rd_training.lua` → `sf33rd_training.lua`, `3rd_spectator.lua` → `sf33rd_spectator.lua`)
- v0.35: bundles several fixes that had already been merged to `master` but not yet released,
  plus this session's new work. Gouki SA2 (8c28)'s activation hit was categorically unparryable
  under Parry/Red Parry — fixed via a memory-write cheat ported from effie3rd, plus a separate
  dispatch double-fire bug that held the forward press for 2 frames instead of 1 (Issue #34,
  closed; also resolves and closes Issue #30, same root cause). Also
  restored the melee admission physics engine for deep multi-hit combo parry failures
  (Issue #28); extended Gouki 5B's cooldown+hold admission fix to 5A (Issue #26); fixed Gouki
  5B/SA1 projectile false-early-prediction (Issue #8); corrected ~34 wrong/typo'd move-name
  comments across 12 characters; added Raw Mission/Pattern Replay walkthroughs and Denjin
  Hadoken docs
- v0.36: Added a Gouki Air Down K jump-apex timing trainer (Special Training mode: per-jump
  pre-drawn timeline, traveling pointer, success / too-early / too-late outcome readout) and a
  matching Display tab reference line (Issue #37, closed via PR #38). Went through 4 rounds of
  in-game iteration with the maintainer plus an independent post-implementation review (approved
  after two revision rounds, catching a pointer-color/outcome-logic mismatch and two documentation
  inaccuracies). Also fixed two small pre-existing documentation gaps found along the way:
  Denjin Hadoken was missing from README's Main Features, and the Follow Character docs wrongly
  listed 720 mode as grayed out
- v0.37: Dummy defense (Block, Parry, Red Parry) now runs on the experimental Effie engine, a port
  of the defense core from effie3rd's training script (Issue #60), and the older per-super-art
  tables and the Combo Only, Frame Trap, Stand Only and Crouch Only options are no longer used.
  Match Recording replaces the Missions tab, with a renamed save folder and file names, and
  Pattern Replay and Bookmark Scan left the menu. Special Training is one independent Yes/No per
  feature with a Follow Character setting per gauge, the Air Down K trainer covers Yun and Yang,
  and the Air Down K, Tech Throw and 720 readouts have fixed positions. Also a Shun Goku Satsu
  combo-count fix in Damage Info, a failed-write report when saving files, and the missing
  on-screen message function that v0.35 and v0.36 called every frame
- v0.38: Counter-Attack Move is ordered by input complexity (saved settings and profiles are
  converted once), gains Crouching Back (down and back held for 3 seconds) and loses the Guard
  Jump entry that did nothing. Counter-attack max random deviation now stays within its setting.
  The Recording tab explains the Auto Crop and Counter-attack rows in the menu. The Defense Log
  option added in v0.37 is removed. Effie no longer stops on the first frame after a load when a
  character is blocking or in a parry animation. Match Recording is documented on the Recording
  page, and the Dummy, Recording, Display and Special Training screenshots are new
- v0.39: Match slots can refill life and meter and play back on 2P only, the two replay rows of
  the Recording tab are one toggle that starts off, the Meter target keeps its stocks and the Stun
  Reset Value its share of the bar across characters and Super Arts, and the replay frame counter
  is visible.
- v0.40: the Juggle gauge marks each air hit and lists its value under the live number (newest on
  top, the first hit kept at the bottom, up to six), the marks stay until the dummy is launched
  again, and the gauge goes back to 0 at character select, on a savestate load and when the dummy
  changes side.
- v0.41: a Language option in the Display tab switches the menu and training displays between
  English and Traditional Chinese. It changes display text only, and an unknown saved value falls
  back to English. Chinese text is drawn from a bitmap glyph subset of BoutiqueBitmap7x7 (SIL OFL
  1.1). Effie defense no longer stops the script when a knocked down dummy's wakeup frame data is
  missing or a `next_anim` cycle would loop forever; those cases return 0.

## Verification
v0.32's three Frame Table fixes and the jump-removal decision were all verified in-game by the
maintainer before release. v0.33's Red Parry N-hit change was verified in-game on Gouki SA1
(N=1 and N=2, both confirmed correct); the mid-attack counter-reset follow-up fix was found and
confirmed via the same manual testing process. v0.34's Denjin Hadoken display was iterated and
verified in-game by the maintainer against Frame Table's own frame count across multiple bug
rounds (stale-value flash, fill direction, tick positions, off-by-one frame count, counting
through superfreeze/projectile flight, savestate-reload staleness). The blocked_hit_count reset
fix's SA-activation half is a reviewed, low-risk addition; its projectile-listening half has a
known residual risk (see Issue #15) accepted as-is by the maintainer, not separately
verified in-game yet. v0.35's Issue #34 fix was tested extensively in-game by the maintainer
(hit1, hits 2-7, sides swapped, Red Parry N=1/N=2, nonzero residual cooldown, a whiff, and an
ordinary non-super attack as a regression check) and independently code-reviewed
(approved after one revision round). The other fixes bundled into v0.35 (Issues #8, #26, #28)
were each verified and reviewed at the time of their own merge, prior to this release pass — see
their respective PR history for that record, not repeated here.
- v0.36's Air Down K trainer was verified in-game by the maintainer across both jump types
  (normal and big forward jump): early/late/perfect timing outcomes, the too-early/too-late
  readout labels, the traveling pointer's color through a full descent, mode/match/player-
  identity invalidation (switching modes mid-jump, switching character/slot, leaving/re-entering
  a match, loading a savestate), and that neutral/backward jumps and non-jump airborne specials
  no longer start the tracker. One known, documented-not-fixed limitation shipped as-is: mashing
  the input button while an attempt is still unconfirmed could misattribute the outcome to the
  wrong press (not yet confirmed to actually happen in-game).
- v0.37: the maintainer ran the Special Training layout and Follow Character changes in game and
  reported them finished on 2026-12-06 (the Parry, Charge, Hyakuretsu Kyaku, Denjin Hadoken,
  Tech Throw, 720 Input and Air Down K gauges were each captured in game for the README). This
  file does not record a per-case result for them. Offline, every shipped Lua file passes a
  LuaJIT syntax check, the conversion of all nine v0.36 Special Training Mode values was
  checked, and the Special Training menu was built with stub widgets. Not recorded here as
  verified: Yang (it reuses Yun's measured data), Match Recording after the rename, and the
  Effie defense engine beyond the record in Issue #60.
- v0.38: the maintainer tested the build in game on 2026-12-06, first the Effie fix with a state
  saved during an SA, then the whole batch, and said it was fine. No per-case result is recorded
  here. Offline, every changed Lua file passes a LuaJIT syntax check, the old-to-new Counter-Attack
  Move conversion was checked for every entry in both ROM modes and on the maintainer's own saved
  files, the input sequences of the other gestures are identical before and after, the random
  deviation was sampled 30000 times per setting, and the new Recording help was run against a stub
  menu. Not verified: the parry_low case of the Effie fix (the offline fake player has no
  animation data), that Effie pauses while Crouching Back is held (read from the code), the
  position of the new menu help on screen, and the `sfiii4n` ROM.
- v0.39: the maintainer tested the replay slots, the single toggle, the meter and stun changes and
  the refill in game on 2026-12-09 or the day before and reported them working. No per-case result
  is recorded here. Offline, every changed Lua file passes a LuaJIT syntax check and the gauge
  refit was run with made-up bar sizes. The diff was code reviewed before merge.
- v0.40: the maintainer tested the hit marks, their order and the reset at character select in
  game on 2026-12-13 and reported them working, and also loaded a savestate while the gauge was
  running and saw it go back to 0F with the marks cleared. No per-case result is recorded here.
  The reset on a side change and the six-value cap were checked offline only. Offline,
  the changed Lua files pass a LuaJIT syntax check and three recorded RAM logs (25 juggle
  segments) were replayed through the new update function. The diff was code reviewed before
  merge (PR #70, approved after two revision rounds).
- v0.41: the maintainer supplied FBNeo screenshots showing the Display menu in Traditional
  Chinese and the match HUD and Frame Table rendering. Which build revision the screenshots were
  taken on is not recorded, so they are not an in-game verification of the exact released commit.
  Offline, the changed Lua files pass a LuaJIT syntax check, and an independent Lua 5.1 run by
  the reviewer confirmed 626 unchanged English frames and 104 normalized Display screens,
  language persistence, the glyph checks and 25 of 25 Effie checks. The diff was code reviewed
  before merge (PR #74, approved). Not verified in game: switching the language live, the Special
  Training screens in either language, and the Effie knockdown case that used to stop the script.

## Architecture: the prediction engine

A two-layer pipeline already drives most of the project's Block/Parry/Red Parry detection:
**PRIMARY** (`predict_hitboxes()` in `src/control/blocking.lua`, geometric hitbox/hurtbox
collision per simulated frame against real `frame_data`) and **FALLBACK**
(`predict_hits_simulation()` in `src/prediction.lua` → `src/data/prediction.lua`, a
physics-based simulation ported from the effie3rd reference mod, used when PRIMARY can't
resolve a hit). Issues #8, #26, and #28 were all fixed through this pipeline.

**Since v0.37 this pipeline no longer runs the dummy's defense.** The Effie engine does
(`docs/effie_port_notes.md`). The code described here is still in the repository but is not
called for blocking, parrying or Red Parry, so the paragraphs below describe how it worked up to
v0.36.

**Known hard limit, confirmed not a prediction-quality gap**: a 0/1-frame-startup Super Art's
activation hit can't be parried via real input timing at all, because the game doesn't sample
defender input into the parry-validity RAM byte during/immediately after the attacker's
superfreeze — no amount of better prediction changes that. Gouki SA2's hit1 (#30/#34) hit this
wall; the fix ported effie3rd's own workaround, a direct memory write forcing parry validity to
max for that one hit (shipped in v0.35). Expect the same workaround to be needed for any other
character's 0/1-frame-startup SA activation hit — an accepted exception to routing everything
through the real engine, not something to keep re-solving differently.

Long-term goal and tracking issue: #41 (every character/move using Block/Parry/Red Parry
correctly through this engine, except where the limitation above applies).

## Limitations and open work
This file no longer copies the open-issue list, which goes stale. Current state lives in:
- Open issues: https://github.com/Juilin77/sf33rd_training_lua_juilin77/issues
- Pull requests: https://github.com/Juilin77/sf33rd_training_lua_juilin77/pulls
- Release history: the Changelog section of `README.md` and the repository tags

Long-term goal and tracking issue: #41 (universal Parry/Red Parry coverage through the prediction
engine; see the architecture section above for the known hard limit).

Known limitations that shipped as-is, as of v0.38 (the ones from v0.37 and earlier were not verified again):
- Effie defense engine: experimental. Combo Only, Frame Trap, Stand Only and Crouch Only are not
  available. It needs about 68 MB of memory and a short loading window. Gouki's aerial Super Art
  3 (animation `a8b8`) has no entry in the Effie frame data, so the engine has nothing to predict
  from (checked in the data file on 2026-12-06, the in-game behaviour was not re-tested).
- Matches saved by earlier versions under `saved/recording_missions/` are not picked up by Match
  Recording, see the v0.37 changelog.
- The projectile-listening half of the `blocked_hit_count` reset is not a fully reliable
  new-attack boundary for multi-hit projectiles (Issue #15).
- Dummy Blocking: Makoto SA3 (power-up mode) is not verified.
- SA Blocking systemic fix: Ryu SA2 and Elena SA2 are not yet migrated to the offset-table
  approach, and roughly 9 more characters are not yet covered.
- The Air Down K trainer's mash-misattribution case is documented and not fixed (see v0.36 above).
- Crouching Back: while it is held the dummy only holds down and back for 3 seconds, Effie does not
  parry or block during that time. Read from the code, not checked per case in game.
- Traditional Chinese display (added in v0.41): seen in maintainer screenshots of an unrecorded
  build revision only; live language switching and Special Training are not verified in game,
  see Verification.
