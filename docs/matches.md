# Match Recording

Record and replay full matches across dedicated slots. The options live at the bottom of the **Recording** tab.

## Step by Step

### 1. Record a Match

A recording captures a full match (both players, every frame) into a slot, savestate included, so you can replay it later exactly as it happened.

1. Open the training menu (**Start**), go to the **Recording** tab.
2. Set **Match Recording Mode** to Yes. (This grays out Dummy, Rules, Special Training, and the other Recording options while active.)
3. Set **Record Match in Slot** to the slot you want to record into.
4. Close the menu.
5. Go to [fightcade.com/game/sfiii3nr1/replays](https://www.fightcade.com/game/sfiii3nr1/replays) and pick a match, then click **View replay** so FBNeo loads and plays it back with the Lua script still attached.
6. Press **Alt+5** to start recording the segment you're interested in; press **Alt+5** again to stop. The match saves automatically and the slot selector auto-advances to the next empty slot. There are 10 slots total, so you can capture up to 10 segments this way.
7. Close the Fightcade replay and switch back to Practice Mode.
8. Open the menu again and set **Match Recording Mode** back to No. The other options become usable again.

### 2. Replay a Match

1. Set **Replay Match for Slot** to Yes (this gate unlocks the three options below).
2. Set **Match Slot** to the one you recorded.
3. Set **Play Side**: which side the dummy plays back (1P or 2P).
4. Set **Replay Match** to Yes to begin playback; set it to No to end it.

### 3. Clear saved data

| Action | Steps |
|---|---|
| Clear one slot | **Clear Match Slot** → select slot → confirm with **LP** (a confirmation message shows for 5 frames) |
| Clear all slots | Set **Clear All Match Slots** to Yes |

## Option Reference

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
