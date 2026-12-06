# Recording

![Recording](../screenshots/recording.png)

Record and manage input sequences across up to 8 slots. Control playback order, timing, and save/load sequences to files. The Match Recording options at the bottom of the tab record and replay whole matches, see [Match Recording](#match-recording) below.

| Option | Description |
|--------|-------------|
| Auto Crop First Frames | Automatically remove leading empty frames (no input) when recording ends. |
| Auto Crop Last Frames | Automatically remove trailing empty frames when recording ends. |
| Replay Mode | Order in which multiple slots are played back: normal (current slot only), random, ordered (sequential), or repeat variants that loop each slot before moving to the next. |
| Slot | Currently active slot for recording and playback (slots 1–8). |
| Weight | Probability weight for this slot in random replay mode — higher values mean it is selected more often (0–100). |
| Counter-attack delay | Frame offset for the counter-attack trigger. Negative values fire earlier, positive values fire later (range: −40 to 40). |
| Counter-attack max random deviation | Maximum random frame deviation applied to the counter-attack trigger timing (range: −600 to 600). |
| Clear slot | Erase all recorded data in the currently selected slot. |
| Clear all slots | Erase recorded data in all 8 slots at once. |
| Save slot to file | Save the current slot's recording to a file (opens a save dialog). |
| Load slot from file | Load a recording from a file into the current slot (opens a load dialog). |

---

## Match Recording

Record and replay full matches across dedicated slots. The options live at the bottom of the **Recording** tab.

### Step by Step

#### 1. Record a Match

A recording captures a full match (both players, every frame) into a slot, savestate included, so you can replay it later exactly as it happened.

1. Open the training menu (**Start**), go to the **Recording** tab.
2. Set **Match Recording Mode** to Yes. (This grays out Dummy, Rules, Special Training, and the other Recording options while active.)
3. Set **Record Match in Slot** to the slot you want to record into.
4. Close the menu.
5. Go to [fightcade.com/game/sfiii3nr1/replays](https://www.fightcade.com/game/sfiii3nr1/replays) and pick a match, then click **View replay** so FBNeo loads and plays it back with the Lua script still attached.
6. Press **Alt+5** to start recording the segment you're interested in; press **Alt+5** again to stop. The match saves automatically and the slot selector auto-advances to the next empty slot. There are 10 slots total, so you can capture up to 10 segments this way.
7. Close the Fightcade replay and switch back to Practice Mode.
8. Open the menu again and set **Match Recording Mode** back to No. The other options become usable again.

#### 2. Replay a Match

1. Set **Replay Match for Slot** to Yes (this gate unlocks the three options below).
2. Set **Match Slot** to the one you recorded.
3. Set **Play Side**: which side the dummy plays back (1P or 2P).
4. Set **Replay Match** to Yes to begin playback; set it to No to end it.

#### 3. Clear saved data

| Action | Steps |
|---|---|
| Clear one slot | **Clear Match Slot** → select slot → confirm with **LP** (a confirmation message shows for 5 frames) |
| Clear all slots | Set **Clear All Match Slots** to Yes |

### Option Reference

| Option | Description |
|--------|-------------|
| Match Recording Mode | Enable Match record mode (Yes/No). While on, the Dummy, Rules, and Special Training tabs and the other Recording options are grayed out. |
| Record Match in Slot | Choose which Match slot to record a full match into. Only active while Match Recording Mode is on. |
| Replay Match for Slot | Gate for replaying a recorded Match. Enables "Match Slot", "Play Side", and "Replay Match" below. |
| Match Slot | Choose which recorded Match to replay. |
| Play Side | Which side the dummy plays during Match replay: 1P or 2P. |
| Replay Match | Start or stop replaying the selected Match (Yes: start, No: stop). |
| Clear Match Slot | Select a Match slot and confirm with LP to erase it. A confirmation message appears for 5 frames. |
| Clear All Match Slots | Erase every Match slot at once. |

---

## Guard Jump

The way guard jump works is that there are situations where you are throw invulnerable (cannot be thrown). These situations are after a reset, knockdown and blocking or being hit by an attack. This unthrowable state lasts for 6 frames.  Guard jump should be input to block for this duration, jumping in a direction and then blocking again.

The current implementation of Counter-Attack Move does not work with how guard jump functions and needs to be input for all of these situations.  

This is because it requires pre-buffered frames of input (the assumption of holding block beforehand in this case).  

Because of its current implementation it will only work properly when knocked down. So in the other listed situations such as being reset or your opponent going for a tick throw, the Counter-Attack Move version in the dummy menu will get thrown if timed correctly.

To properly test guard jump in these situations you must use provided replays.

To use these replays go to the recording menu and follow these steps;

1. Pick a slot you wish to load the replay into
2. Navigate to "Load slot from file" and hit Light Punch
3. Use left and right on your lever or keyboard to navigate the files in your recordings folder and find the Guard Jump you wish to use.
4. Make sure the replay slot where this is loaded is active and replay mode is set to normal.
5. Set "Counter Attack - Delay" in the recording menu to -4 (NEGATIVE 4) for each Guard Jump replay used.
6. Navigate to the "Dummy" menu and set "Counter Attack - Move" to none, and "Counter Attack - Action" to recording.

Now every time your opponent is knocked down, is reset, blocks or gets hit it will attempt to guard jump in the direction of the replay used.

There are three files provided;
1. Neutral Guard jump
2. Guard Jump Back (most commonly used and is what Guard Jump in the Dummy menu currently uses)
3. Guard Jump Forward (To get out of the corner or just try to jump over you)

If you want randomization between the three replays then simply load each one into a different replay slot and use the "Random" replay mode with no other replay slots populated.
