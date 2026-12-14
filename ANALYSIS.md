# Capsule Arena — repository analysis

Analysed 2026-12-14, branch `main` at commit `22cc677` (working tree clean, matches
`origin/main`). Repository directory / remote are still named **SneakTest**;
the current game is **Capsule Arena**.

---

## 1. TL;DR

- **Engine:** Godot **4.7.2-stable** (standard / GDScript build, not .NET), 2D,
  **GL Compatibility** renderer. The version is stated in `project.godot`, the
  README, and the committed Web build (`4.7.2.stable` embedded in
  `docs/index.wasm`).
- **What it is:** an endless, single-player 2D auto-battler with a capsule-gacha
  and merge-progression layer. Coins buy capsules; capsules roll
  class/race/level; duplicates merge; a party of up to 5 fights escalating waves
  automatically. Deployed heroes die permanently. Best wave permanently
  multiplies coin income; a skill tree is the long-term coin sink.
- **Size:** 11 GDScript files, ~3,800 lines; `scripts/main.gd` alone is 2,664
  lines / ~85 KB and holds the UI, economy, simulation and state machine.
  `scripts/config.gd` holds every tunable number.
- **History:** 13 linear commits. The first 5 (2026-12-01) are a *different*
  game, the stealth/horde prototype **Project-Advancement-Syndrome** (repo name
  SneakTest). Commit `2022fe7` (2026-12-09) deletes that game and replaces it
  with Capsule Arena; 7 follow-up commits refine the new game.
- **No persistence:** session-only memory state; no save files, no audio, no
  external art. All visuals are drawn procedurally.
- **Ready to run:** Godot 4.7.2 was downloaded and verified, and the project was
  imported headless with it (`.godot/` cache created; git tree still clean).
  A scripted smoke test of capsules, merges, skill tree, a 120-second run and
  the wipe/game-over path exited 0 with no errors.

---

## 2. Local setup (done for you)

### Godot

- Downloaded: `Godot_v4.7.2-stable_win64.exe.zip` (86,013,866 bytes) from the
  official `godotengine/godot` `4.7.2-stable` release.
- Verified against the official `SHA512-SUMS.txt`: **match**.
- Extracted to:
  - `C:\Users\joppe\Tools\Godot\Godot_v4.7.2-stable_win64.exe` (editor)
  - `C:\Users\joppe\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe` (CLI)
  - `C:\Users\joppe\Tools\Godot\Godot_v4.7.2-stable_win64.exe.zip` (kept)
- `--version` reports: `4.7.2.stable.official.ed1daf0bf`.
- The standard (non-.NET) build is the right one: the project contains no C#.
- **Export templates were not downloaded.** The Web export in `docs/` is
  already committed and playable. Only download the ~1.2 GB
  `Godot_v4.7.2-stable_export_templates.tpz` if you want to *rebuild* the Web
  export (`Editor -> Manage Export Templates`).

### How to run

Open the editor on the project:

```powershell
& "C:\Users\joppe\Tools\Godot\Godot_v4.7.2-stable_win64.exe" --path "C:\Users\joppe\Documents\SneakTest" --editor
```

or launch the game directly (main scene is preset, so F5 is not needed):

```powershell
& "C:\Users\joppe\Tools\Godot\Godot_v4.7.2-stable_win64.exe" --path "C:\Users\joppe\Documents\SneakTest"
```

The project has already been imported (`godot --headless --path . --import`,
exit 0). `.godot/` is git-ignored. Headless boot (`--headless --quit-after 180`)
also exited 0.

### Git

There is no `git` on PATH, but **Fork 2.23.0** is installed at
`C:\Users\joppe\AppData\Local\Fork\current\Fork.exe`, and this repository is
already the active repository in Fork's "Home" workspace. Fork bundles Git
2.50.1 at `C:\Users\joppe\AppData\Local\Fork\gitInstance\2.50.1\cmd\git.exe`;
it reports the same state (`main...origin/main`, only `ANALYSIS.md` untracked).

Commits, pulls and pushes can be done in Fork. A portable **MinGit 2.56.1.2**
was downloaded to `C:\Users\joppe\.dsh\tools\mingit\` only for the initial
CLI history analysis and validation.

---

## 3. Game description

### Short pitch

> **Capsule Arena** is an endless, single-player 2D auto-battler with a capsule
> gacha and merge-progression layer. Open capsules to roll heroes, merge
> duplicates to level them up, build a party, and send them into a
> fully-automatic battle against infinite, escalating waves. Heroes who fall are
> gone for good; every new best wave permanently boosts your coin income, and a
> skill tree turns coins into lasting power.

### Detailed description

You start with **no coins and a party capacity of one**. A **free first capsule**
(gold button) gives you your first hero: a random **class** (Warrior, Mage or
Ranger) and **race** (Human, Elf, Orc or Dwarf), at a level rolled from a steep
rarity table (70% / 25% / 4% / 0.95% / 0.05% for Lv 1–5). Further capsules cost
coins — the price starts at 20 and creeps up as you buy — and can be bought one
at a time or ten at a time. A capsule reveal gives you the option to add the
hero to the party or send it to a stacked inventory.

Identical heroes (same class, race and level) can be **merged** into one hero of
the next level, up to **level 10**. Levels raise HP, damage, attack speed, crit
and move speed; level 3 unlocks the class's second skill. The party can hold
one hero at first and up to **five** after buying party slots in the skill
tree.

When you press **Start Run**, the game switches to fully automatic battle:

- The party fights on a **2400 × 1600** world, shown through a **960 × 620**
  camera that follows the group. It moves as a **Reynolds-style boids flock**
  (separation, alignment, cohesion, a shared wander goal, role-based
  front/middle/back preference), with a speed floor so it never stalls.
- The flock also **bends toward dropped coins and boost pickups**, with boost
  pickups taking priority over coins, but **steers away from enemies within
  110 units** and abandons the pickup chase until it is safe.
- Heroes attack the nearest enemy in range. All three classes shoot homing
  projectiles (Warrior's short-range slash, Mage's orb, Ranger's arrow) and
  cast role skills on cooldown:
  - **Warrior:** Stomp (AoE damage + knockback) and, at level 3, Rage (team
    +50% crit for 5 s).
  - **Mage:** Fireball (exploding projectile) and, at level 3, Heal (25% max HP
    to nearby allies).
  - **Ranger:** Triple Shot (three arrows) and, at level 3, Volley Command
    (team attack speed doubled for 5 s).
- **Enemies** spawn just outside the camera around the party: grunts, faster
  runners, and tanky brutes. A wave is 18 seconds; each wave raises enemy HP,
  damage, speed, spawn rate and (every 7 waves) spawn count, with up to 220
  active enemies. Enemies charge the nearest living hero, attack in melee, and
  can be knocked back.
- **Every kill drops one coin**, paid at `1 × money multiplier × coin tree
  bonus`. The **money multiplier** is `1 + best_wave × 0.06`, so reaching a new
  best wave permanently raises all future income. Coin fractions are tracked
  exactly; the top bar shows one decimal below 50 coins and an integer at 50+.
- **5% of enemies** additionally drop one run-only boost: +10% damage, +8%
  attack speed, +8% move speed, +2% crit or +5% armor. These apply until the
  run ends and are listed in the arena's RUN BOOSTS panel.
- **Death is permanent.** A hero at 0 HP is removed from the party immediately
  and cannot be revived or recovered. When the last party member falls, the run
  ends: enemies/projectiles/pickups are cleared, boosts are reset, and a
  RUN OVER summary appears. Unfielded heroes still in the inventory survive.
  Continuing returns to prep; the next run starts again at wave 0 while coins,
  inventory, skill-tree levels and the best-wave money multiplier persist.

Between runs (and, for the skill tree, even mid-run) coins are spent on nine
permanent **skill-tree** upgrades: extra party slots, +10% coin value, +6% move
speed, +6% attack speed, +15% pickup range (each with up to 5 levels) and four
race-conditional powers that activate when the party contains 3+ heroes of that
race (Elven tempo, Orcish fury, Human stride, Dwarven resilience).

The game is deliberately **hands-off during combat**: there is no manual
control and no auto-buy/auto-merge. Your decisions are which capsules to buy,
which heroes to field, which duplicates to merge, when to start a run, and how
to spend coins in the skill tree. Quick buy (instant pulls plus a corner popup)
is the only convenience automation. Progress is session-only (no save), and
all art is procedural placeholder graphics with the engine's default font.
A single-threaded Web build is committed in `docs/` for GitHub Pages.

### The loop at a glance

```
PREP: free/paid capsules -> open -> add to party or inventory -> merge duplicates
      -> buy skill-tree upgrades -> START RUN
RUNNING: auto-battle endless waves -> collect coins and run boosts
         -> buy/open more capsules mid-run (pulls go to inventory)
         -> heroes die permanently
GAME OVER (party empty): keep inventory + coins + best wave + skill tree
      -> CONTINUE TO PREP -> rebuild -> next run starts at wave 0 again
```

### Why it is designed this way (intent)

- **Two nested loops:** the short run loop (survive waves, collect coins, watch
  the flock) and the long meta loop (pull capsules, merge, skill tree, push a
  best wave). The permanent money multiplier is the explicit incentive to push
  deeper instead of farming the early game.
- **Risk/reward:** fielded heroes are vulnerable and permanently lost, while the
  inventory is safe. Merging two fielded heroes into one higher-level hero
  concentrates power but also concentrates risk; merging with an inventory
  spare keeps the fielded unit and heals it to full.
- **No soft-lock:** starting coins are 0, so the free first capsule bootstraps
  every new session; after a total wipe with no inventory spares, the free
  capsule is re-armed on Continue.
- **Agency in the right place:** combat, movement and pickups are automatic,
  while all roster/economy decisions are manual. Party changes, bench moves and
  merging are **PREP-only**; buying and opening capsules work during runs, but
  mid-run pulls go to the inventory.
- **Tunable by design:** all balance numbers are in `scripts/config.gd`, and
  the README documents how to add roles, races, skills, enemies and skill-tree
  nodes. The code is built for fast iteration (procedural UI, no art/audio
  pipeline, Web export kept up to date in the same commits).

---

## 4. How the code works

### File map

| File | Lines | Role |
| --- | ---: | --- |
| `scripts/main.gd` | 2,664 | State machine, economy, capsules, roster/inventory, merging, skill tree, UI construction, flocking, combat, pickups, UI refresh |
| `scripts/config.gd` | 271 | All constants and balance tables (`CAConfig`) |
| `scripts/arena_view.gd` | 294 | Custom-drawn arena, camera transform, culling, run-boost panel, click-to-select |
| `scripts/skills.gd` | 144 | Six skill implementations (`Stomp`, `Rage`, `Fireball`, `Heal`, `TripleShot`, `Volley`) |
| `scripts/ui.gd` | 140 | Colours, theme, style helpers, avatar drawing, level colour ramp, number formatting |
| `scripts/field_card.gd` | 99 | Party card: class/race/level, HP bar, both skill cooldown bars |
| `scripts/fighter.gd` | 64 | `CAFighter` data + stat derivation from class/race/level |
| `scripts/capsule_visual.gd` | 56 | Capsule machine drawing/animation |
| `scripts/avatar.gd` | 28 | Reusable avatar control |
| `scripts/enemy.gd` | 24 | `CAEnemy` data |
| `scripts/skill.gd` | 14 | `CASkill` base class (`cast(fighter, game) -> bool`) |
| `scenes/main.tscn` | 12 | The only scene: one `Control` with `main.gd`; everything else is built at runtime |

There are no other scenes, no autoloads, no Resources, no shaders, no audio
files and no imported art used by the game. `preview_*.png` are README
screenshots (excluded from the Web export).

### Runtime flow

1. `main.gd` `_ready()` loads the skill dictionary, builds all UI, resets the
   flock/camera and refreshes the UI.
2. `_process(delta)` calls `_tick(delta)`.
3. `_tick` always advances status/popup timers, camera, effects and damage
   texts, and updates the UI every 0.12 s. It only runs the simulation
   (`_tick_run`) while `state == RUNNING`.
4. `_tick_run` order: advance `time` -> compute wave
   (`floor(time / 18)`) and best wave -> spawn enemies -> update fighters
   (attack/skills + flock) -> move enemies -> build the 64-unit enemy spatial
   grid -> update projectiles -> collect pickups -> check for a wipe.
5. Death: `_kill_fighter` erases the hero from `field` immediately;
   `_check_gameover` calls `_end_run` when `field` is empty.

`State` is `PREP` / `RUNNING` / `GAMEOVER`. `Game over` clears the field and
entities but leaves `inventory`, `coins`, `best_wave`, `money_mult` and
`tree_levels` untouched. `New Game` (with confirmation) resets everything.

### Characters and formulas

Capsules roll class uniformly from 3, race uniformly from 4, and level from
`{1:70, 2:25, 3:4, 4:0.95, 5:0.05}`. Base stats in `CAConfig.ROLES`:

| Class | HP | DMG | Interval | Range | Move | Crit | Skill 1 / Skill 3 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Warrior | 150 | 11 | 0.90 s | 130 | 62 | 5% | Stomp / Rage |
| Mage | 80 | 24 | 1.55 s | 240 | 54 | 8% | Fireball / Heal |
| Ranger | 95 | 9 | 0.72 s | 280 | 66 | 10% | Triple Shot / Volley |

Races: Human +25% attack speed, Elf +25% cooldown recovery, Orc +20% damage,
Dwarf +20% damage resistance.

With `L = level - 1`:

- `interval = base_interval / (1 + 0.10·L^0.85) / race_attack_speed`, then
  divided by the skill-tree attack multiplier (1.06 per Attack speed level,
  ×1.5 when Elven tempo is active).
- `damage = base_damage · (1 + 0.30·L^0.80) · race_damage`, then ×2 while
  Orcish fury is active.
- `max_hp = base_hp · (1 + 0.28·L^0.80)`.
- `move_speed = base_move · (1 + 0.04·L) · 2.0 (global)`, then × the
  skill-tree move multiplier (1.06 per level, ×1.5 for Human stride).
- `crit = min(1, base_crit + 0.015·L)`.
- Skill cooldowns tick down faster by the race's `cooldown` multiplier
  (Elf 1.25). Cooldown gauge, skill names and READY/seconds text are drawn on
  each party card.

Runtime multipliers on top: attack interval is divided by
`1 + run_attack_speed_buff` and by Volley (×2 attack speed); crit chance adds
the run crit buff and Rage (+0.50); damage dealt multiplies by
`1 + run_damage_buff`; incoming damage multiplies by race `damage_taken` and
`1 - armor` (armor capped at 75%). Crit damage is ×1.75.

### Economy and progression

| Thing | Current implementation |
| --- | --- |
| Starting coins | 0 |
| Capsule price for purchase index `n` | `20 + floor(n · 0.5)` |
| BUY 10 price | Sum of the next ten single prices (220 from a fresh state; 225 right after the free capsule) |
| Free capsule | Active while `free_capsule_ready` is true, inventory is empty, and state is PREP/RUNNING. Consumed at the next single purchase. Re-armed by Continue after a wipe only if inventory is empty. |
| Party limit | `min(5, 1 + Party size tree level)` |
| Money multiplier | `1 + best_wave · 0.06` (updated live when the wave number increases) |
| Kill payout | Base 1 coin × money multiplier × `1 + 0.10 · Coin value level` |
| Coin display | One decimal below 50, integer (floor) at 50+; the fractional part is always kept in `coins` |
| Run boosts | 5% drop chance per kill; +10% DMG, +8% ATK SPD, +8% MOVE, +2% CRIT (cap 50%), +5% ARMOR (cap 75%); additive, reset at run start/end |
| Skill tree | 9 nodes; costs/effects in `CAConfig.SKILL_TREE`; usable any time (including mid-run); New Game clears it |

### Merging

Merge requires same class, race and level, and level < 10. Three cases in
`_merge_if_possible`:

- two fielded copies -> one level+1 hero at the first one's position;
- one fielded + one inventory -> the fielded hero levels up and heals to full;
- two inventory copies -> one higher-level inventory copy.

`Merge all` repeatedly runs all possible merges (including chains) in PREP
only, capped at 400 merges per press. The inventory is a dictionary keyed
`"class|race|level"` with counts, so duplicates stay compact.

### Flocking, enemies, pickups

- **Boids** (`CAConfig.FLOCK`): neighbour radius 100, separation radius 34,
  separation/alignment/cohesion weights 1.8/1.0/0.9, seek 1.4, role weight 1.0,
  boundary 2.5, max force 2.6× max speed, minimum cruise fraction 0.6, wander
  goal at least 600 units away with a 14 s timeout, enemy avoidance radius 110
  with weight 3.6. Role ranks: Warrior +50, Mage +4, Ranger −46 along the
  flock heading. Move speed cap = average party move speed ×
  `1 + run_move_buff`.
- **Pickups:** attraction radius 400 × pickup-tree multiplier, coin pickup
  radius 54 × multiplier, boost radius 52 × multiplier. Boosts outrank coins in
  flock steering. Up to 400 pickups; oldest dropped when full.
- **Enemies:** base HP 28 × 1.10^wave, damage 7 × 1.12^wave, speed 34 ×
  1.012^wave × 2 (global), type multipliers from `grunt` (100 weight),
  `runner` (42 + 1.2/wave), `brute` (18 + 2.0/wave). Spawn interval =
  `max(0.35, 2.0 / (1 + 0.12·wave))`, spawn count = `1 + floor(wave/7)`, first
  spawn at 2.5 s, max 220 active. Enemies ignore each other; melee range 30 +
  radius, attack every 0.9 s; Stomp knockback 340 decaying at 900/s.
- **Projectiles:** homing attacks steer toward their target with a lerp factor
  of `delta·12`; hit detection uses the 64-unit enemy grid (3×3 cells around
  the projectile). Fireball is non-homing, explodes on hit or at 1.2 s,
  radius 64. Max 400 projectiles.
- **Camera/world:** follows the living party centroid with exponential blend
  `1 - exp(-3.2·delta)`, clamped to keep the 960×620 view inside 2400×1600.
  The arena control scales the logical view to fit its panel and culls drawing
  to the visible rectangle.

### UI and presentation

Everything is built in code in `main.gd`: top bar (coins, wave, kills,
party, money multiplier, best wave, Merge all, Skill tree, Quick buy, New
Game), status strip + Start Run, arena with run-boost panel and Quick-buy
reward popup, capsule machine panel, character detail panel, party cards,
stacked inventory rows, and overlays for capsule result, bulk results, skill
tree, game over and the New Game confirmation. `arena_view.gd` draws the world
(grid, bounds, pickups, enemies, heroes, projectiles, effects, floating
damage/coin text) with Godot primitives; `ui.gd` provides the colour palette,
styleboxes and the grey→green→gold level colour ramp.

### Web build

`docs/` is a committed **single-threaded** Web export
(`export_presets.cfg`, `thread_support=false`), so it needs no COOP/COEP
headers and works on GitHub Pages. `.github/workflows/pages.yml` only uploads
that folder and deploys it; it does not install Godot. The ~39.5 MB
`docs/index.wasm` and `docs/index.pck` are kept as real binary files (no Git
LFS) by `.gitattributes`. Rebuild with Godot + Web export templates via
`godot --headless --path . --export-release "Web" "docs/index.html"`.

---

## 5. Git history and intent

All 13 commits are linear on `main`, authored and committed by
**Joppe Min <minjoppe@gmail.com>**. `origin/main` is identical to local HEAD.

| Date (2026) | Commit | Message | What it did |
| --- | --- | --- | --- |
| Dec 1 00:08 | `939ed09` | init | Initial audio + Web-build skeleton for the old project |
| Dec 1 20:33 | `afb04b5` | doit | Full **Project-Advancement-Syndrome** stealth/horde prototype (player, enemy AI, nav grid, projectile, fog, throwables, traps, audio, shaders, Pages workflow, README) |
| Dec 1 21:07 | `ab44a54` | gate and performance improvements | Key + locked door, sound pulses, nav/performance work |
| Dec 1 22:34 | `11845cf` | vibing the fuck outta this | Ammo/weapon system and tweaks |
| Dec 1 22:57 | `7044609` | tweaks for gplay | Gameplay tweaks to the stealth prototype |
| **Dec 9 00:24** | **`2022fe7`** | **Replace SneakTest with Capsule Arena** | **Complete rewrite:** deletes the stealth game's scripts/scenes/audio/shaders/tools and adds the autobattler (`main.gd` +2,718 lines, new `config.gd`, `arena_view.gd`, `fighter.gd`, `enemy.gd`, `skills.gd`, `ui.gd`, etc.) |
| Dec 9 00:29 | `076b9c2` | Add ready/open bulk capsules and best-first results | BUY 10 queue, OPEN 10, sorted results, previews |
| Dec 9 20:29 | `1fca1fb` | Add quick-buy toggle and corner rewards popup | Quick buy + 4 s popup |
| Dec 9 20:41 | `d1fd964` | Add short-range enemy avoidance over pickups | Boids avoid threats and drop the pickup chase |
| Dec 9 21:47 | `d783f84` | Update capsule level drop rates | 70/25/4/0.95/0.05 table |
| Dec 9 22:07 | `0032245` | Overhaul party, merge-all, cooldowns, doubled speed, stomp knockback and skill tree | Party cards/cooldowns, Merge all, boid changes, global 2× move, Stomp knockback, 9-node skill tree, click-to-field/bench |
| Dec 9 23:34 | `693be07` | Accrue fractional coins and allow mid-run skill tree purchases | Coins become floats; money multiplier accrues; skill tree can be bought during runs |
| Dec 9 23:48 | `22cc677` | Rename melee to warrior and give warriors a short-range projectile | Melee -> Warrior (`W`), range 48 -> 130, slash projectile |

### The old game vs the new one

The first 5 commits are a **different game**: *Project-Advancement-Syndrome*
(the directory/remote are still "SneakTest"), a top-down stealth/horde
prototype with WASD + mouse controls, a pistol with 8-round magazine, fog of
war, a key and locked door, throwable distraction boxes, alarm traps, patrol
AI, nav-grid pathfinding, ragdolls, audio, shaders and a Forward+ look. The
rewrite commit deletes all of that and keeps only the repo/Pages shell, the
older web-export approach and the README style. The current game is a much
smaller, self-contained codebase (~3.8k lines of GDScript + no assets).

### On the "DeepSeek Harness on another PC" origin

Git does not record it: every commit's author and committer is Joppe Min, with
no `Co-authored-by` trailers and no mention of DeepSeek/Harness anywhere in
the tree or commit messages. What *is* visible is a pattern consistent with
agent-driven development: a single huge rewrite commit, rapid feature commits
(several in one evening, some minutes apart), every feature commit updating
the README and rebuilding the committed `docs/` Web export, and README
"Validation" notes that read like a scripted test log. That is the extent to
which the history supports the claim.

---

## 6. Code observations (not bugs fixed — just findings)

### Strengths

- Very readable for a solo prototype: behaviour is separated from balance
  (all numbers in `CAConfig`); formulas are explicit; comments explain intent.
- No asset/import dependencies; imports cleanly and boots headless without
  errors on the exact stated engine version.
- Good robustness touches: projectile cap, pickup cap, effect/damage-text caps,
  enemy spatial grid, pending capsule roll saved to inventory if the run ends
  while the result screen is open, skill-tree overlay closed on run end.
- Self-documenting README with a validation log and extension guide; Web
  deployment is simple (single-threaded, no headers, no LFS).
- `CASkill` + `CASkills.all()` makes adding skills straightforward.

### Quirks / likely cleanup candidates

1. **BUY 10 ignores the free capsule.** `_on_buy10_pressed` never checks
   `_free_capsule_active()`; it charges the sum of the next 10 prices and sets
   `free_capsule_ready = false`. With the free capsule showing, the player can
   click BUY 10 and silently lose the free pull. (Fresh BUY 10 is 220; after the
   free capsule it is 225.)
2. **No pause while overlays are open.** During a run, opening the skill tree
   (intended per README) or the single-capsule result screen leaves the battle
   ticking behind the full-screen overlay. A wipe can happen while reading.
   Quick buy avoids the result overlay, but not the skill tree.
3. **Stale "revive" code and copy.** `CAFighter.alive`, `down_timer`,
   `CAConfig.TEAM.revive_time`, the downed branches in `arena_view.gd` /
   `field_card.gd`, the `Knocked out` detail label, and the `main.gd` header
   comment ("everyone is benched") are left over from an earlier revive/bench
   design. Dead fighters are actually erased immediately, so those branches
   never render.
4. **Unused enemy config.** `ENEMIES.base_coin` (2.0), `coin_growth` (1.30) and
   per-type `coin_mult` are ignored: `_spawn_enemy` hard-codes coin = 1. This
   matches the README ("every enemy drops exactly 1 coin"), but the config
   values are misleading.
5. **Dead melee branch.** `_perform_attack` still has a direct-damage `else`
   path for roles without a projectile, but all three current roles define
   one, so it is unreachable.
6. **Copy mismatch.** The RUNNING status line says "buy capsules or deploy
   from the inventory", but deploying from inventory is PREP-only and the code
   correctly refuses it.
7. **Prep-time stat staleness (minor).** Existing fielded heroes have their
   stats recomputed on creation, on skill-tree purchase, and every frame while
   running. Benching/adding heroes in PREP doesn't refresh the remaining
   heroes' conditional (3+ race) multipliers until the run starts, so the
   STATS panel can briefly show stale values.
8. **Monolith.** `main.gd` mixes UI construction, state, economy and
   simulation; it works well at this size but is the main maintainability
   cost. There are no checked-in tests (the README's Validation section is
   prose from the original sessions), and no persistent save/settings system.
9. **Session-only progress** is by design but worth knowing: closing the
   desktop app or refreshing the Web build loses everything (no localStorage,
   no user:// save).

---

## 7. Verification performed here

- Godot 4.7.2-stable download SHA512 vs official `SHA512-SUMS.txt`: **match**.
- `Godot_v4.7.2-stable_win64_console.exe --version`:
  `4.7.2.stable.official.ed1daf0bf`.
- `--headless --path . --import`: exit 0, all `class_name`s registered,
  preview PNGs imported, `.godot/` created.
- `--headless --path . --quit-after 180`: exit 0, no script errors.
- Scripted headless smoke test (temporary script, removed afterwards):
  - initial state PREP, coins 0, free capsule active, party limit 1;
  - free capsule buy -> stock 1, bought 1, coins 0, free consumed;
  - node open -> pending roll, result overlay shown; Add to party -> field 1;
  - 20,000 level rolls: 13,974 / 5,068 / 752 / 195 / 11 (70/25/4/0.95/0.05
    within sampling noise);
  - inventory duplicate merge -> one Lv2;
  - buy Party size ×4 -> limit 5, coins 1000 -> 80;
  - 3-hero party (Warrior/Human, Mage/Elf, Ranger/Orc, all Lv3) run for 120 s:
    wave 6, ~71 kills, ~161 coins, money multiplier 1.36, all 3 alive, enemies,
    projectiles and pickups all observed;
  - forced wipe -> GAME OVER, field 0, inventory preserved; Continue with a
    spare -> free capsule false; clear inventory, wipe again, Continue ->
    free capsule true and price 0.
- Git working tree is clean (the analysis file is the only new untracked file).

Not tested here: interactive mouse/keyboard UI, window rendering, the
committed Web build in a browser, and rebuilding the Web export (needs export
templates).
