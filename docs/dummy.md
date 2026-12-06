# Dummy

![Dummy](../screenshots/dummy.png)

Configure how the CPU-controlled dummy behaves during training. Set its default stance, blocking style, throw tech responses, and counter-attack options.

Blocking, Parry and Red Parry run on the experimental Effie defense engine, a port of the defense core from effie3rd's training script. See [Effie defense engine](effie_port_notes.md) for what it changes.

| Option | Description |
|--------|-------------|
| Pose | Default stance for the dummy: Normal, Crouching, Forward Jump, Neutral Jump, Back Jump, Super Fwd Jump, Super Jump, Super Back Jump, Forward Dash, or Back Dash. |
| Blocking Style | How the dummy defends: block (normal guard), parry (forward parry), or red parry. Enables "Hits before Red Parry" when set to red parry. |
| Hits before Red Parry | Number of hits received before the dummy performs a red parry. Only active when Blocking Style is set to red parry. |
| Blocking Mode | When the dummy triggers its blocking behavior, only active when Blocking Style is set to block: always or randomly. Combo Only and Frame Trap are not available with the Effie defense engine, so the menu skips them. Set Blocking Style to off if you want the dummy to never block at all. |
| Guard Type | Fixed to All (normal high/low guard) with the Effie defense engine. Stand Only and Crouch Only are not available, so this row is grayed out. |
| Tech Throws | Whether the dummy attempts to escape throws. |
| Counter-Attack Move | Stick motion the dummy performs when counter-attacking, ordered from the simplest input to the most complex: forward, back, crouching, crouching back, jump, super jump, forward jump, forward super jump, back jump, back super jump, forward dash, back dash, QCF, QCB, DPF, DPB, HCF, HCB, HCharge, VCharge, 360, DQCF, 720, Shun Goku Satsu, Kongou Kokuretsu Zan. Crouching Back holds down and back together, the crouching block direction, for 3 seconds, or until the dummy is hit or blocks again. While it is held the dummy does not parry or block by itself, it only holds that direction. For guard jump use the replays described in the Recording page. |
| Counter-Attack Action | Button the dummy presses for its counter-attack. Set to "recording" to replay a recorded slot instead. |
| Fast Wake Up | Whether the dummy quick-rises after a knockdown. |

---

## Blocking Mode

Only active when Blocking Style is set to block.

| Mode | Behavior |
|------|----------|
| Always | The dummy blocks every hit it predicts. |
| Random | Each predicted hit has a 50% chance of being blocked. |

Combo Only and Frame Trap, which existed before the Effie defense engine, are not available. A saved Combo Only or Frame Trap setting is reset to Always when the settings are loaded, with an on-screen notice.
