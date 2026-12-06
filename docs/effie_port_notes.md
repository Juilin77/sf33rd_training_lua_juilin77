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

## Files

- `src/effie/effie_host.lua` frame driver and settings mapping, the only module our script calls
- `src/effie/effie_env.lua` private module loader
- `src/effie/effie_framedata.lua`, `effie_patch_framedata.lua` frame data loader and the verbatim port of the reference patch
- `src/effie/ref/` byte copies of the reference modules, `src/effie/stubs/` our stubs
- `data/sfiii3nr1/effie_framedata/` reference frame data
- `tools/effie_framedata_check.lua`, `tools/effie_core_smoke.lua`, `tools/effie_integration_check.lua`, `tools/effie_ctl_fake_host_test.lua` offline development checks, kept outside this repository, run from the repository root with LuaJIT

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
