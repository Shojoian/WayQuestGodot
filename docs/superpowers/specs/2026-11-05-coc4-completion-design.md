# COC 4 Completion Design

## Goal
Bring COC 4 up to the CSS NC II maintenance requirements, the way COC 1-3 were done. The user tests each step.

## Rules
- Every change stays inside its own mission. New code goes in `Scripts/coc4/`, gated to COC 4 only.
- Nothing is committed unless the user asks.
- The user places room models and scene nodes. Claude handles equipped models and code.
- No NPCs. Prompts go in the bottom dialog box. No hover effects on PC screens. No desktop shortcuts.
- New forms open in front, Task Progress stays behind, and forms are grey.
- One Command Prompt layout, the same restart screen, and the same completion card with only Return to Main Menu.

## Missions

| Mission | Quest id | Scene | Work |
|---|---|---|---|
| 4.1 Restore Point & Registry | 41 | ServerScene, PC 2 | New look only |
| 4.2 System Image | 42 | ServerScene, PC 2 | New look only |
| 4.3 Software Maintenance | 43 | ServerScene, PC 2 | New look only |
| 4.4 Hardware Preventive Inspection & Cleaning | 44 | COC_Base | Renamed. Adds tool pickup, PPE and ESD steps |
| 4.5 Network Troubleshooting | 45 | COC_Base | New look only |
| 4.6 System Recovery | 46 | COC_Base | New look, plus a short contingency plan to read first |
| 4.7 Maintenance Plan & Updates | 47 | ServerScene, PC 2 | Routine schedule form, WaysUpdate through Start > Settings, weekly backup schedule |
| 4.8 Fault Diagnosis & Part Replacement | 48 | COC_Base, main PC | Job ticket, gather PPE, tester and spare, diagnose, isolate power, replace, stress test |
| 4.9 Final Inspection, 5S & Report | 49 | COC_Base, main PC | Final inspection, full 5S, WEEE and 3Rs disposal, signed report |

## 4.8 random fault
Each run picks one bad part.

| Part | Software check | Hardware check | Fix |
|---|---|---|---|
| RAM | Memory test | Spare stick swap | Replace with spare RAM |
| HDD | chkdsk and Event Viewer | None | Replace with spare HDD |
| PSU | Event Viewer | Multimeter or PSU tester | Replace with spare PSU |

Event Viewer shows clues in all three runs. The removed part carries into the 4.8 ending as worn stock. The 4.9 disposal does not depend on having played 4.8.

## Models
- Equipped, handled by Claude: ESD wrist strap (`ESD_Strap.glb`).
- Gloves need no model. While worn, the COC 4 mission script recolours the skin part of the arm mesh to grey, without editing `ViewmodelArms.gd`.
- Face mask needs no model. While worn, a thin overlay shows along the bottom edge of the screen and ignores all input.
- The player puts on gloves and mask from a PPE form opened at the toolbox.
- Placed by the user in `COC_Base.tscn`: multimeter, antistatic mat, and the empty nodes `COC4_PPE` (spot for the strap) and `COC4_Spare_Parts` on TABLE_2.
- New cleaning tools replace the old ones in 4.4 only, by code, at the same spots. The old files stay. New files: `Air_Duster.glb`, `ESD_Brush.glb`, `Microfiber_Cloth.glb`.
- Existing models turned on by code for 4.8 and 4.9 only: RAM, HDD, PSU, toolbox, the 3 bins, `Clipboard_for_COC2`.
- New model files are in `assets/MODELS2/`. There is no new cleaning spray model, so the old one stays.

## Status
All missions are built. `Coc4Job.item()` uses a placed model when the scene has one, and a default table spot until then.

## Work order
1. New look on 4.1-4.6, one mission at a time, with the 4.4 and 4.6 additions.
2. Build 4.7. It needs no new models.
3. Build 4.8, then 4.9, once the models are in.

## Testing
Each mission gets a play script. After each one, run the COC 1-3 tests and the other-missions leak check.
