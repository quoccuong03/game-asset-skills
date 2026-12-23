---
name: blender-quality-gate
description: Quality loop for game assets built in Blender. Measures an exported GLB or FBX with code, renders review sheets, then has a fresh judge agent score them before the asset counts as done. Use when building or reviewing a 3D prop, rock, plant or character for Unity, Fab or an asset store, or when an agent claims a model is finished.
license: MIT
---

# Blender quality gate

An agent that grades its own model is too generous. This loop separates the roles: one agent builds, code measures, a different agent judges from pictures, and only then does a person look.

```
brief ─► maker ─► qa_gate.py ─► judge ─► gate ─► person approves
           ▲          │ FAIL      │ findings
           └──────────┴───────────┘   at most 5 rounds
```

## Setup

Needs Blender (tested with 5.3), Python 3.9+ and Pillow. Run `bash scripts/fetch_upstream.sh` once; it downloads four MIT-licensed review scripts and [Asset Checker](https://github.com/quoccuong03/asset-checker), all at pinned commits. Asset Checker needs Node.js 22+; without it the gate prints a warning and skips that check. If Blender is not on the PATH, set `BLENDER` to its executable.

## Roles

| Role | Sees | Must not see |
|---|---|---|
| Maker | brief, concept, judge findings | must not start the judge itself |
| `qa_gate.py` | the exported file | it is code, not an opinion |
| Judge: a new agent every round | brief, concept, review images, `functional.json` | build code, maker's notes, earlier scores |
| Controller: the main session | everything, keeps `LEDGER.md` | does not edit the model |

## One round

1. Copy `templates/brief.md` to `<Asset>/brief.md` and fill it in. It is the only source of requirements.
2. The maker builds with Blender Python and exports a GLB. Keep a `_roundN` copy: a later round can be worse.
3. Measure. Do not rely on what the maker reports.

   ```bash
   python3 scripts/qa_gate.py --file export/Rock.glb --concept ref/rock.png \
     --qa qa/round1 --budget-tris 3000 --height 0.4 1.5 --closed
   ```

   `--closed` requires a watertight mesh; leave it out for leaves, hair and cloth. `--emissive` adds dark-background images for glowing assets. `--fbx` also re-imports the FBX. `--profile mobile|pc|web` sets the Asset Checker limits (default `mobile`): its errors fail the gate, its warnings (heavy textures, for example) are printed; fix them or note the reason in the ledger. Exit code 0 is a pass.
4. On FAIL, send the list back to the maker and skip the judge. It still counts as a round.
5. On PASS, start a new judge agent with `templates/judge-prompt.md`.
6. The gate passes when the measurements pass and the judge gives an average of at least 8, no score below 7 and no Critical finding.
7. Add one line to `LEDGER.md`: round, result, average, lowest score, open findings.
8. Send Critical and Important findings to the maker word for word. Minor ones stay in the ledger.

## Stop rule

After three failed rounds, use a new maker, on a stronger model if there is one, and let it read the ledger. After five, stop. Deliver the best-scoring round, not the last one, and tell the person the score and what is still wrong.

Say "done" only when this turn contains a passing `functional.json` and a passing judge report for the final file.

## Traps

- GLB splits vertices at UV seams, so a closed mesh looks full of holes. The gate welds a copy before counting.
- Review renders have no bloom. Judge glow by colour on the dark images, not by the missing halo.
- A judge can misread the concept and send the maker the wrong way. Compare the findings with the concept yourself, and record a ruling in the brief when they disagree.
- The concept overlap (IoU) is information only. A good model seen from another angle scores low.
