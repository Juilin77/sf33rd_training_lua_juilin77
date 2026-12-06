# Effie defense engine (experimental)

Effie is the dummy's defense engine: blocking, parrying and Red Parrying run on a private port of the defense core from effie3rd's training script. There is no menu option to switch it. Everything here is experimental and untested in the emulator beyond the checks listed below.

## How it is isolated

All effie code lives under `src/effie/`. It runs inside a private environment (`effie_env.lua`), so its modules never see or change our globals such as `tools`, `Pools`, `copytable`, `prediction`, `gamestate` or `next_animation`. It has its own copy of the reference gamestate reading, prediction and dummy control (`src/effie/ref/`, byte copies of the reference files), its own frame data (`data/sfiii3nr1/effie_framedata/`, the reference `framedata.msgpack` copied unmodified plus an offline index, patched at load time) and small stubs for settings, recording and debug. Our `frame_data`, `frame_data_meta`, recordings and legacy blocking code are not read or modified by it. The Effie code never calls `joypad.set`. The reference blocking runs straight on our input table at the same place legacy `update_blocking` runs, after the pose update, so blocking wins over pose as it does under legacy.

If Effie fails, it is switched off until the script is reloaded and the dummy stops defending. The legacy defense is never called (see the failure policy below).

## When it starts

Effie is always on.

1. Load a savestate or start a match.
2. The characters are loaded when the script starts, a savestate loads, a match starts or ends, or a character changes. The engine is chosen only at reset boundaries (script start, savestate load, match start, match end), never in the middle of a frame.
3. Set Blocking Style as usual (Block, Parry, Red Parry).

If anything in the effie code raises an error, the error is appended to `saved/effie_core_log.txt` and a warning stays on screen in the middle of the picture ("Defense stopped: Effie failed.", "Reload the script to retry.", and the first 70 characters of the reason), drawn after every other HUD element, until the script is reloaded.

## Failure policy

Any effie error disables effie until the script is reloaded and is appended to `saved/effie_core_log.txt` (a failing log write never hides the on-screen warning). Nothing takes over: the legacy defense does not run, because game memory writes already done (parry validity, cooldowns) are not undone and the handover timing is ambiguous. If the failure happens before `update_before` returned and before `joypad.set`, the input table is restored to what it was before effie touched it, so inputs owned by pose, recording or replay stay as they were. If it happens later that frame cannot be retracted. Loading is cancelled and the private effie state is discarded. Reloading the script is a retry, it does not reset the game state.

## What changes under Effie

| Our option | Under Effie |
|---|---|
| Blocking Style Off, Block, Parry, Red Parry | Mapped to the reference mode Off and styles Block, Parry, Red Parry |
| Red Parry | Our rule is kept, block the first N hits then parry every hit after. The reference only parries "every n hits after the first parry", so we pass `parry_every_n_count = 0`, which reproduces our rule (checked arithmetically in `tools/effie_core_smoke.lua`). The reference airborne forcing, unblockable forcing and tightened threshold after the first block are kept |
| Blocking Mode Always, Random | Mapped to the reference ON and RANDOM |
| Blocking Mode Combo Only, Frame Trap | Not available. The menu skips them, the Frame Trap sub options are not shown, and a saved value is reset to Always when the settings are loaded (also when a profile is applied), with an on-screen notice for about 10 seconds and a line in the log. At script start only the settings file is rewritten, not the recording backup |
| Guard Type Stand Only, Crouch Only (options 2 and 3) | Not available. The entry is not shown and a saved value is reset to All when the settings are loaded, with the same notice |
| Per-SA tables (`sa_offsets`, carry chain, `force_recording`, `sa_preblock`) | Not used, the reference path handles super arts with its own limits (about a 3 frame horizon) |
| Pose, fast wake up, tech throws, counter attack | Unchanged and outside the switch. |
| Pending input sequences | When the reference enters its "input neutral before parry" step we clear the dummy's pending sequence, but only if no mission, pattern or recording replay is active |
| Blocking Mode gauge | Hidden under Effie so no stale legacy numbers show |

Unknown saved values are reset as well: an unknown Blocking Style becomes Off, an unknown Blocking Mode becomes Always. `host.map_settings` reports any remaining unsupported value in `saved/effie_core_log.txt` whenever the list changes while Effie is active, and an unknown style stays Off whatever the mode says.

The parry-byte writers (max parry validity, reset parry cooldowns, disable parry attempts) come from the reference, with the reference's conditions. The reference "auto parrying" cheat is not ported.

## Known costs

- About 68 MB of memory for the frame data of all characters.
- An extra RAM read pass per frame for the private gamestate.
- A loading window. Only the two match characters and the projectiles are loaded, from the reference `framedata.msgpack` through an offline index (`tools/effie_msgpack_index.lua`), in slices of about 4 ms per frame, about 20 frames in total. A character change loads only what is missing. During that window Effie does nothing, the legacy defense does not exist any more, so the dummy does not block until loading finishes. The window is not fixed: while mission recording or mission replay is on, the Effie call site is skipped and loading does not advance until it is off. Pose, pending input sequences and similar features still run, so the dummy is not necessarily fully neutral.
- Effie does not run when not in a match, while replaying a recording (state 4), or during mission and pattern replay. After any such skipped frame the private state is reset before effie runs again. It also does not block while our counter attack is armed or its sequence is playing (the reference early exit).

## Defense Log (diagnostic, log only)

Dummy tab, "Defense Log": Off, Log, Input Trace, Motion Trace. Saved as `effie_decision_log_mode` (0 off, 1 full log, 2 input trace only, 3 motion trace). A settings file without the key means 0, any other value than 0 to 3 is reset to 0 at load. The modes are exclusive, switching closes the old logger (final summary line) and opens the new one with a new run number and header. Off is cheap, not free: each hook does a mode lookup and returns, with no collection and no file I/O. The logger never changes an input and never stops the defense: every entry point runs in its own pcall, and an error, a write or close failure, or reaching the 2 MB file cap only switches the logger off with a short on-screen text. Toggle the setting off and on to start it again. Code: `src/effie/effie_log.lua`, observer `host.observe()` in `src/effie/effie_host.lua`, hooks in `effie_ctl`.

Files (all in `saved/`, which is gitignored):

- `effie_decision_log.txt` (Log): header lines explain every field. Line types: `S` frame inside a sequence or an event window, `W` reference to a frame line that was written earlier (`ref=` is its type), `A` animation change (or baseline), `E` result event, `Q` sequence open or close, `K` defense state change (`sent`, `skipped`, `not_sent`, `failed`). Fields are `key=value`: `f` game frame, `n` log tick, `st` state, `gs` ok or stale, `atk` and `anim` attacker character and animation id, `af`, `afh`, `fd` (1 when `fd.frame_data` has the character and animation), `atkf` and `ext` attack flags, `dx dy` distance, `frz`, parry validity and cooldown `pf pd pa pn`, `pre`, `bhc`, `lpi`, `prj`, `sty mode rp` settings, `net` input keys changed across `update_before`, `fin` keys held at the `joypad.set` boundary, `fh` hash of the full final input. Every animation change keeps the 8 frames before it. Animation change lines are limited to 30 per 60 GAME frames (frame numbers, not log ticks), except ids without frame data and a small watch list that starts with Gouki a8b8, and suppressed changes are counted. A result event keeps 15 frames before and 5 after. Its block is written once the 5 later frames exist: one `S` or `W` line per frame, then ONE `E` line with `lines=N` and `truncated=0`, or `truncated=1 why=<reason>` (stop, update_skipped, match_end, too_many_windows, buffer, overflow). A frame line that was lost by overflow is written again with `dup=1`. If lines of a finished window are lost while its `E` line is still buffered, the `E` line is patched to `truncated=1 why=overflow`. A window that is pending when the logger dies (cap, write failure) is counted in `win_lost`. Projectiles are identified by table key, sorted before a sample of 16 is cut, `omitted=N` says how many were left out, and a projectile that is only omitted is never logged as gone. Projectile lines carry owner (`o`) and position (`x`, `y`), the string `unknown` when the object has none. `seq_candidate=N` only means the event frame lay inside exactly one open sequence, otherwise `seq=unknown`.
- `effie_input_trace.txt` (Log and Input Trace): one `T` line per frame in a match with run id, game frame, hash of the final dummy input (sorted keys, same function in both modes) and flag `ok`, `skipped`, `not_sent` or `failed`. Meant for comparing two runs from the same savestate. Equal hashes support equal inputs for those frames, they do not prove equal timing.

Buffering: at most 600 lines and 256 KB in memory, one flush at most every 120 log ticks (frames that reach `effie_ctl.after`, all triggers), at most 200 lines and 32 KB per flush with the summary line included in both, lines cut at 512 bytes, file cap 2 MB including an existing file, always keeping 256 bytes free. Counts in the summary lines are `accepted`, `dropped_until_summary`, `written`, `pending_lost` and `win_lost`. Every line counts, headers and written summary lines included, and an oversized line counts as accepted and dropped, so with an empty buffer accepted = dropped + written + pending_lost. After a failed write or close the persisted bytes are unknown and the whole batch is counted as pending_lost. The input trace has its own cap: a full trace file stops only the trace (`T trace_truncated=N why=cap`, `trace_lost`), not the main log. File writes are synchronous, so check for hitching when comparing Log with Off.

Not recorded, because the reference keeps them in locals and the reference copy must stay byte identical: the predicted delta, the predicted hit type, the chosen block or parry type, and the decision reasons. `fd=0` and an empty `net` are observations, not causes. A8b8 style cases are shown as a missing frame data entry plus an animation change line, the reason is still an inference.

### Motion Trace (mode 3)

File `saved/effie_motion_trace.txt`, written by `src/effie/effie_motion_log.lua`, one `M` line per game frame while a match runs, nothing else is collected. The values are raw reads of game memory, not the reference recorder's fitted output and not predictions. `host.observe_motion(dummy_id)` reads them directly in the frame it is called, with the offsets of the reference gamestate, and calls no function of the private gamestate. It runs from `effie_ctl.after` before its early returns, so frames where Effie skipped, failed, or ran under a fightcade replay are traced too. It never touches an input and never calls `effie_ctl.fail`.

Line keys, in this order: `f` game frame, `run`, `fresh`, optional `gap=<n>` (game frame difference after a gap) or `reset=1` (repeated or backward frame number, earlier lines are never overwritten), `atk` and `def` (character names mapped from the character id read in this frame, atk is the player that is not the dummy), `anim` (animation id of the attacker), `afh` (frame id word, countdown byte, byte 0x205 and the action count, which is 00 unless the freshly read action type is 3, 4 or 5), `frz` (freeze counters attacker/dummy, raw bytes), then for the attacker (`a`) and the dummy (`d`): `px py vx vy ax ay` (char word plus mantissa byte / 256), `fl` (flip_x), `st` (standing_state), for example `apx`, `dst`. There is no `af` key because it is not a memory value.

Freshness rule: `fresh=1` only when every field was read in this frame, otherwise `fresh=0` and exactly the unread fields are `unknown`. A line with `fresh=0`, `gap` or `reset` must not be used to derive movement or landing across it. If the host is not initialised no line is written and `skipped_uninit` grows in the summary. Numbers: integers as integers, others `%.4f`, absolute values above 1e6 are `big`, missing values `unknown`. Every line is below 400 bytes and is never cut.

Writer: ring of 1200 lines and 256 KB, flushed every 120 frames, when half full, on stop and on a mode change, at most 400 lines and 128 KB per flush with a fixed length summary line (`# sum`, the last one `# final`) that is part of the batch. Cap 4 MB including an existing file, 512 bytes below the cap are kept for the final marker. If the file is already past cap minus 512 nothing is appended and the text "Motion trace full, delete saved/effie_motion_trace.txt" is shown, a write or open failure shows "Motion trace write failed". Both switch only this logger off. Counters, identity `accepted = written + unconfirmed + write_lost + dropped + cap_lost + pending`: a line is `written` only after both the write and the close of its batch succeeded, `unconfirmed` when the write succeeded but the close failed, `write_lost` when the open or write failed (or the line was never attempted after a failure), `dropped` when the ring overflowed, `cap_lost` when the cap or its reserve prevented appending. Summary lines and the final marker are accepted lines too, and a summary describes the counters as of the previous batch (`as_of`). On stop nothing stays pending. The record counts itself (`marker_counts_itself=1`, its batch and itself are pending in it) and lines that cannot be appended are classified before it is built, so a cap marker states the true `cap_lost`. It also reports `f1` and `f2` (first and last game frame of the data lines written, in write order, including its own batch, so a backward reset does not change them), `lost_frames` (data lines discarded by overflow, cap or failure), `nonfresh`, `gaps`, `resets` and `skipped_uninit`.

## Files

- `src/effie/effie_host.lua` frame driver and settings mapping, the only module our script calls
- `src/effie/effie_env.lua` private module loader
- `src/effie/effie_log.lua` decision log (log only), see Defense Log
- `src/effie/effie_motion_log.lua` motion trace writer (mode 3)
- `src/effie/effie_framedata.lua`, `effie_patch_framedata.lua` frame data loader and the verbatim port of the reference patch
- `src/effie/ref/` byte copies of the reference modules, `src/effie/stubs/` our stubs
- `data/sfiii3nr1/effie_framedata/` reference frame data
- `tools/effie_framedata_check.lua`, `tools/effie_core_smoke.lua`, `tools/effie_integration_check.lua`, `tools/effie_ctl_fake_host_test.lua`, `tools/effie_decision_log_test.lua`, `tools/effie_motion_trace_test.lua` offline development checks, kept outside this repository, run from the repository root with LuaJIT

## License and credits

The defense core is ported from effie3rd's 3rd_training_lua, which is licensed under GPLv3, and in turn builds on Grouflon's 3rd_training_lua. Files derived from it carry that notice and remain under GPLv3.

## Minimal smoke list

1. Open a savestate, the menu has no Defense Engine entry and there is no stall while the data loads.
2. Gouki 5B and SA1 with Red Parry at N=1 and N=2.
3. Gouki SA2 and SA3 (air Red Parry is known to fail under legacy).
4. Ryu EX Tatsumaki with Red Parry (known to fail under legacy on the last kick).
5. One ordinary Parry case on a multi-hit special and one Block-only multi-hit.
6. A counter attack or recorded sequence on the dummy while a defense is armed, plus fast wake up.
7. Load a savestate, change characters, load again, and check there is no stale state.
8. The Frame Table opens and the parry gauges display under Effie.

For each case note whether the result matched the reference, is an upstream limitation, is an intentional deviation, or is a regression against a known project success.
