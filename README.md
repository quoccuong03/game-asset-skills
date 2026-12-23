# Game asset skills for coding agents

Two skills I use with Claude Code to make and ship small Unity games: one stops an agent from calling a bad 3D model finished, the other stops a broken build from reaching the store.

| Skill | What it does |
|---|---|
| [`blender-quality-gate`](skills/blender-quality-gate/SKILL.md) | Measures an exported GLB or FBX in Blender, renders review sheets, and has a separate agent score them |
| [`unity-mobile-release`](skills/unity-mobile-release/SKILL.md) | Command-line iOS and Android builds, TestFlight upload, and a smoke test on a real simulator and emulator |

[Tiếng Việt](README.vi.md)

## Why

- **Agents overrate their own work.** When I compared the two, the maker agent's scores were 1.5 to 2.4 points higher than an independent judge's. So the maker never grades itself.
- **Editor tests are not enough.** One of my games passed them all and still crashed at launch on phones. The smoke test opens the real app and checks that it stays alive.

## Install

```bash
npx skills add quoccuong03/game-asset-skills
```

Then run `scripts/fetch_upstream.sh` inside the installed `blender-quality-gate` folder. It downloads the upstream review scripts and [Asset Checker](https://github.com/quoccuong03/asset-checker) at pinned commits. Asset Checker needs Node.js 22+ and is skipped without it.

Or install by hand:

```bash
git clone https://github.com/quoccuong03/game-asset-skills.git
cp -r game-asset-skills/skills/* ~/.claude/skills/
bash ~/.claude/skills/blender-quality-gate/scripts/fetch_upstream.sh
```

Read the scripts before you run them. The Unity ones build, sign and upload.

## Limits

- Tested on macOS with Blender 5.3 and Unity 6.
- The judge is a language model. It catches a lot, but a person still approves the asset.
- Animation is not checked.

For a quick check with no install, drop the model into [Asset Checker](https://tutien3d.com) ([source](https://github.com/quoccuong03/asset-checker)).

## Credit

`blender-quality-gate` builds on four review scripts from [majidmanzarpour/blender-game-skills](https://github.com/majidmanzarpour/blender-game-skills) (MIT). They are not copied here: `fetch_upstream.sh` downloads them at a pinned commit and applies one small wireframe fix. The rest is mine, under [MIT](LICENSE).
