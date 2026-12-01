# Project-Advancement-Syndrome

A top-down third-person stealth/horde prototype made in **Godot 4.7.2**.
Sneak through a volumetric fog-of-war, lure patrolling enemies with thrown
boxes and alarm traps, and survive a horde that caps at 10.

## Controls

| Input | Action |
| --- | --- |
| **WASD** | Move (screen-aligned) |
| **Mouse** | Aim (the gun points at the pointer; shots fly to the cursor) |
| **Left click** | Shoot |
| **E** | Pick up / drop the nearest throwable box |
| **Right click** | Throw the held box toward the cursor |
| **Shift** | Run (fast, loud) |
| **Ctrl** | Sneak (slow, silent) |

## Running

Open the project in **Godot 4.7.2** and press **F5** (the main scene is set),
or run it from a terminal:

```bash
godot --path . 
```

## Exporting for the web

The project exports to **Web** with the `Web` preset
([export_presets.cfg](export_presets.cfg)) as a **single-threaded** build, so it
does **not** need COOP/COEP / cross-origin-isolation headers (unlike the
threaded export). That makes it work on GitHub Pages and most static hosts.

Requirements: Godot 4.7.2 with the **Web export templates** installed
(Editor → Manage Export Templates → Download and Install).

```bat
:: Windows (batch; avoids PowerShell execution-policy restrictions)
tools\export_web.cmd
```

```powershell
# Windows (PowerShell). If scripts are blocked, run with:
powershell -ExecutionPolicy Bypass -File .\tools\export_web.ps1
# or
.\tools\export_web.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
```

```bash
# Linux / macOS
bash tools/export_web.sh
```

The build is written to `docs/` (`index.html`, `index.js`, `index.wasm`,
`index.pck`, …).

> Godot's Web platform only supports the **Compatibility** rendering method
> (WebGL 2). The project detects this at runtime and skips the volumetric fog /
> dynamic smoke `FogVolume` layers (which require Forward+). The fog-of-war still
> works through traditional fog, darkness, the player lantern, and the
> script-side line-of-sight enemy hiding.

## Hosting on GitHub Pages

**Option A — GitHub Actions (recommended):** go to **Settings → Pages → Source:
GitHub Actions**. The included workflow
([.github/workflows/pages.yml](.github/workflows/pages.yml)) downloads Godot
4.7.2 + the web export templates, builds a fresh export in CI, and deploys the
artifact on every push to `main`/`master`. Nothing needs to be committed in
`docs/`. (The ~1.3 GB export-templates download happens only once and is
cached.)

**Option B — branch:** commit the exported `docs/` folder and go to
**Settings → Pages → Build and deployment → Source: Deploy from a branch**, then
choose **`main` / `/docs`**. Commit it with **Git** (CLI or a desktop client),
not the GitHub web uploader — that uploader rejects files over 25 MB, which
silently drops `index.wasm` (~39.5 MB).

Test any build locally first by serving it over HTTP with the correct MIME
types (opening `index.html` via `file://` will not work because browsers block
the `.wasm` fetch):

```bash
python tools/serve_web.py
# or: python -m http.server 8000 --directory docs
# then open http://127.0.0.1:8000
```

## Troubleshooting "Failed loading file 'index.wasm'"

That error means the browser requested `index.wasm` and got a non‑200 response
(404/403) — the file isn't being served, not a rendering/code bug.

- Open the browser DevTools **Network** tab. If `index.wasm` is **404**, it is
  missing at the deployed path.
- **GitHub's web upload UI caps files at 25 MB.** The 39.5 MB `index.wasm`
  uploaded through the website is therefore missing. Commit/push with Git, or
  use the Actions option above.
- Do **not** use Git LFS for `*.wasm` / `*.pck`; GitHub Pages does not serve LFS
  objects. The included [.gitattributes](.gitattributes) keeps them binary.
- Make sure the Pages source is the folder that contains `index.html` (either
  `/docs` or the Actions artifact), and hard‑refresh after redeploying.
- Verify the build locally with `python tools/serve_web.py` before deploying.


## Project layout

| Path | Purpose |
| --- | --- |
| [scripts/main.gd](scripts/main.gd) | Level, environment/lighting, fog layers, HUD |
| [scripts/player.gd](scripts/player.gd) | Top-down controller, shooting, pick-up/throw |
| [scripts/enemy.gd](scripts/enemy.gd) | Investigation/chase/relocate AI |
| [scripts/game_manager.gd](scripts/game_manager.gd) | Horde spawner (cap 10) |
| [scripts/nav_grid.gd](scripts/nav_grid.gd) | Grid A* pathfinding + corpse blocking |
| [scripts/projectile.gd](scripts/projectile.gd) | Lerped ballistic projectiles |
| [scripts/throwable.gd](scripts/throwable.gd) | Distraction boxes |
| [scripts/sound_trap.gd](scripts/sound_trap.gd) | Loud alarm traps |
| [scripts/sound_emitter.gd](scripts/sound_emitter.gd) | Modular sound-cue broadcaster |
| [scripts/sound_pulse.gd](scripts/sound_pulse.gd) | Reusable expanding sound ring |
| [scripts/ragdoll.gd](scripts/ragdoll.gd) | Ragdoll corpses (freeze → obstacle → shootable) |
| [shaders/dynamic_fog.gdshader](shaders/dynamic_fog.gdshader) | Volumetric smoke (Forward+ only) |
| [tools/gen_audio.py](tools/gen_audio.py) | Generates the procedural WAV sound effects |

## Notes

- **Collision layers:** world = 1, actors (player + enemies) = 2, ragdolls = 4,
  throwables = 8.
- Audio is procedural and generated by `tools/gen_audio.py`; re-run it and let
  Godot import the WAVs if you change the sounds.
- Web audio may stay silent until the first click/keypress (browser autoplay
  policy). Movement or shooting unlocks it.
