# Capsule Arena — Godot edition

An endless 2D top-down autobattler / incremental game, rewritten in **Godot
4.7.2** (2D, GL Compatibility). Simple shapes and procedural UI are used as
placeholder art.

![Free first capsule](preview_start.png)

## Run it

- Open `project.godot` in **Godot 4.7.2** and press **F5**, or
- `godot --path .`

A single-threaded **Web** build is also included in [`docs/`](docs/):

```bash
python -m http.server 8000 --directory docs
# http://127.0.0.1:8000
```

`docs/index.wasm` is ~39.5 MB; the single-threaded preset needs no COOP/COEP
headers, so it works on GitHub Pages or any static host.

## Publish to GitHub Pages

This is a **single-threaded** Web build, so it needs no COOP/COEP headers and
runs on GitHub Pages, including project sites under a subpath.

1. Push this project folder as the repository root — the included workflow and
   the `docs/` path assume it is the repo root.
2. In **Settings → Pages**, set **Source: GitHub Actions**.
3. Push to `main` (or run the workflow manually). `.github/workflows/pages.yml`
   uploads the committed `docs/` folder and deploys it.

The site is `https://<user>.github.io/<repo>/`; every Godot path is relative, so
no base-path change is needed. `docs/.nojekyll` and `docs/.gdignore` are
included.

**Push the wasm with Git, not the web uploader.** `docs/index.wasm` is ~39.5 MB;
the GitHub web UI rejects files over 25 MB. It is under the 100 MB per-file
limit, so no Git LFS is needed.

Rebuild after code changes, then commit `docs/`:

```bash
godot --headless --path . --export-release "Web" "docs/index.html"
git add docs
git commit -m "Rebuild web export"
git push
```

The workflow publishes the committed build; it does not install Godot. To build
in CI instead, replace the artifact step with a Godot setup + export step.

## The loop

1. **PREP** — start with **0 coins**. The **first capsule is free** whenever
   your inventory is empty at the start of a run (a fresh game, or after a
   total wipe with no unfielded survivors); the buy button turns **gold**. Buy /
   open the capsule, deploy up to **5** characters, merge duplicates, then
   **START RUN**.
2. **RUNNING** — the flock roams and fights on its own. Capsules stay on sale
   (single or **10×**), but mid-run pulls go to the **inventory** — adding to
   the field is prep-only. Enemies drop coins and rare run boosts; the flock
   bends to collect them.
3. **RUN OVER** — death is permanent: a fallen character is gone, and there is
   no revive. When the field is empty the run ends, spawning stops, and the
   **unfielded inventory** remains.
4. **Next run** starts at **wave 0** again. Coins, unfielded roster and the
   **best-wave money multiplier** persist.

> There is no auto-buy. The only automation is **Auto-merge**.

![Prep: field of 5, level colours, bulk rolls](preview_prep.png)

## Money multiplier

Every new **best wave** adds **+6% permanent coin income**:

```
money multiplier = 1 + best_wave * 0.06
```

It is shown in the top bar and in the run-over summary, and it applies to every
coin drop. Reaching a higher wave than ever before permanently speeds up capsule
purchases, which is the incentive to push deeper instead of farming wave 0.

## Characters & capsule levels

Capsules roll a random **role + race** with equal odds. The character level is
rolled separately:

| Level | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Chance | 70% | 25% | 4% | 0.95% | 0.05% |

Merging can raise a character up to **level 10**. Levels raise HP, damage,
attack speed, crit and move speed; level 3 unlocks the second skill.

**Level colour ramp (0 → 10):** grey → green at 5 → golden yellow at 10. It is
used on avatar level badges, the field-card top tick, inventory level text, the
detail panel and the capsule result.

The capsule price starts at 20 and rises by `floor(bought * 0.5)`, except the
**first capsule is free** when your inventory is empty (the button is gold).
**BUY 10** queues ten capsules in the machine; **OPEN 10 CAPSULES** shows what
came out in a **best-first list** and adds them all to the inventory. The single
capsule keeps its detail card with Add to field / Send to inventory.

The **Quick buy** toggle in the top bar skips the ready/reward pages: a purchase
opens immediately, its pulls go to the inventory, and a small **rewards popup**
appears in the arena's bottom-right corner for a few seconds (sorted
best-first). Turn it off for the full reveal.

| Role | Glyph | Style |
| --- | --- | --- |
| Melee | `M` | High HP, short range, Stomp / Rage |
| Mage | `A` | Low HP, long range, Fireball / Heal |
| Ranger | `R` | Medium HP, fastest attacks, Triple Shot / Volley |

| Race | Buff (self only) |
| --- | --- |
| Human `H` | +25% attack speed |
| Elf `E` | +25% cooldown recovery |
| Orc `O` | +20% damage |
| Dwarf `D` | +20% damage resistance |

![10 capsules ready](preview_bulk_ready.png)
![10 capsule results, best first](preview_bulk.png)
![Quick buy rewards popup](preview_quick.png)

## Map, camera & flocking

The party lives on a **2400 × 1600** map. The arena panel is a **960 × 620**
camera window that smoothly follows the living group's centroid and clamps at
the map edges, so the flock and the fight travel across the world instead of
circling a fixed arena.

Movement is a **classic Reynolds flock**:

- every fighter has its own velocity and steers with an acceleration limited by
  a max force; neighbours are sampled inside **100** units;
- **separation** keeps close neighbours apart, **alignment** matches their
  velocities, and **cohesion** pulls toward their average position;
- a shared **wander goal** keeps the flock heading somewhere; a new goal is
  chosen when the group reaches it or after a timeout (no arrival braking);
- a **cruise floor** keeps the group moving at least **60%** of its speed cap,
  so opposing steering forces cannot stall it;
- a short-range **enemy avoidance** (within **110** units) outranks pickups:
  the character breaks off the coin/boost chase and steers away; the cruise
  floor also points away from the threat while it is close;
- a gentle **role-rank preference** nudges melee **+50**, mages **+4** and
  rangers **−46** along the flock's heading, so warriors usually lead and
  rangers usually trail, without turning the flock into rigid slots;
- the flock also **bends toward ground money** inside **400** units — the
  nearest coin normally, but a **boost pickup takes priority** over coins.

`FLOCK`, `WORLD` and `CAMERA` in [`scripts/config.gd`](scripts/config.gd) hold
the radii, weights, map size and follow speed. `main.gd` has `_flock()` and
`_update_camera()`; the arena view applies the camera transform and culls to the
visible world rectangle.

## Skills

Level 1 skills are always available. At level 3 the second skill is added on top.

| Skill | Role / level | Effect | Cooldown |
| --- | --- | --- | --- |
| Stomp | Melee 1 | AoE damage around self | 5 s |
| Rage | Melee 3 | All allies +50% crit for 5 s | 10 s |
| Fireball | Mage 1 | Projectile with a small explosion | 10 s |
| Heal | Mage 3 | Heals nearby allies for 25% max HP | 20 s |
| Triple Shot | Ranger 1 | Fires three arrows | 8 s |
| Volley Command | Ranger 3 | All allies double attack speed for 5 s | 15 s |

Team buffs never stack: a second Rage/Volley only refreshes the duration.

## Team & merging

- Field cap **5**; extras wait in a **stacked inventory** (counts per
  role/race/level), so large numbers of capsules stay cheap to manage.
- Merge requires the **same role, race and level**. Max level **10**.
- A fielded character involved in a merge **stays on the field**.
- **Auto-merge** merges every matching pair, including chains (two new Lv2s
  become a Lv3), until nothing is left.
- The flock's speed cap is the **average** of all fielded characters' move
  speeds; a **cruise floor (60%)** keeps the party from stalling when its
  steering forces cancel out.

## Field / inventory

- Field cards show role, race, level and live HP. Click one for stats, skills
  and cooldowns.
- **Bench** moves a fielded character into the inventory (PREP only); **Field
  one** deploys an inventory character during **PREP** if a slot is free.
- **Merge** in the detail panel performs a manual merge; the auto-merge toggle
  handles the rest.
- **Buying, opening and the 10× bulk open** work in **PREP and RUNNING**;
  mid-run pulls go to the inventory. **Add to field** (capsule result) and
  **Field one** (inventory) are **PREP-only**, as are bench and manual merge.
  Auto-merge runs throughout.

## Enemies, coins & run boosts

- Enemies spawn around the moving party, just outside the camera view: grunts,
  faster runners and tanky brutes. Wave scaling raises HP, damage, speed, spawn
  rate/count and coin value.
- Enemies always head for the **nearest living party member**. With nobody left
  they fall back to the party's last center — never a fixed map center.
- **Every enemy drops a coin** worth its coin value × the money multiplier. The
  flock's boids bend toward the nearest coin inside **400** units, but a
  **boost pickup takes priority** over coins; characters collect a coin within
  a generous **54** units (**52** for boosts). Coins are only banked when a
  character touches them.
- **5% of enemies** also drop a run-only stat boost, collected the same way:
  `DMG +10%`, `ATK SPD +8%`, `MOVE +8%`, `CRIT +2%`, `ARMOR +5%`. The collected
  totals appear in the **top-left RUN BOOSTS** panel in the arena. Boosts apply
  for the current run only and are cleared when it ends.

## Death & game over

- **Death is permanent.** A character whose HP reaches zero is removed from the
  field on the spot — no revive, no bench. It does not return to the inventory.
- When the **field becomes empty** (every fielded character has died), the run
  ends: spawning stops, enemies/projectiles/pickups are cleared, and the run-over
  overlay appears. The **unfielded inventory is untouched**.
- **Continue to prep** returns to the base; buy/open capsules, field a new team
  from the survivors and any new pulls, then **START RUN** starts again at wave 0
  while keeping the money multiplier.
- The **field cap is 5**. Capsules and the 10× bulk open are usable during a
  run (new characters go to the inventory); adding to the field, bench and
  manual merge are prep-only.
- If the wipe leaves **no unfielded survivors**, the next prep's first capsule
  is free again; if any inventory spares remain, the normal price applies.

![Running](preview.png)
![Capsule result](preview_capsule.png)
![Run over](preview_gameover.png)

## Tuning & extending

**All balance numbers live in [`scripts/config.gd`](scripts/config.gd):**
arena view, world size, camera follow, starting coins, capsule price + level
rates + bulk count, team/field cap, pickups (coin/boost radii, weights, drop
chance, stat amounts), classic boid weights, level scaling, role stats, race
modifiers, skill numbers, enemy scaling/types, money multiplier, caps.

- **New role:** add role stats + `rank` (its line in the flock) +
  `skill1`/`skill3` ids to `CAConfig.ROLES`, then implement those skills.
- **New race:** add modifiers to `CAConfig.RACES`.
- **Party movement:** tune `CAConfig.FLOCK` (neighbour/separation radii,
  weights, seek, role bias, the `min_cruise_fraction` floor, and the
  `enemy_avoid_radius` / `enemy_avoid_weight` short-range avoidance),
  `CAConfig.WORLD` (map size/margins) and `CAConfig.CAMERA` (follow speed);
  each role's `rank` sets its line.
- **Capsule drops:** edit `CAConfig.CAPSULE.level_rates` (the 70/25/4/0.95/0.05
  table) and `bulk_count` (10). The **field cap** is `CAConfig.TEAM.max_field`
  and `MAX_FIELD` in `main.gd` (both 5).
- **Free first capsule:** `CAConfig.START.coins` is **0**. The main arms the
  free capsule when the inventory is empty at the start of a run and consumes
  it on the first purchase or inventory add; the golden button styling lives in
  `_update_buttons`.
- **Coins & boosts:** edit `CAConfig.PICKUPS` (attraction/pickup radii, the
  coin/boost weights — boosts outrank coins — the 5% drop chance, the stat
  amounts and colours).
- **New skill:** add numbers to `CAConfig.SKILLS` and an inner class in
  [`scripts/skills.gd`](scripts/skills.gd) with `cast(fighter, game) -> bool`;
  register it in `CASkills.all()` and point a role at it. Returning `false`
  leaves the cooldown ready.
- **New enemy type:** add a type to `CAConfig.ENEMIES.types` (shape, radius,
  multipliers, weight); the spawner picks from the table.

## Project layout

| Path | Purpose |
| --- | --- |
| [project.godot](project.godot) | Godot project (1280×900, GL Compatibility) |
| [scenes/main.tscn](scenes/main.tscn) | Main Control scene |
| [scripts/main.gd](scripts/main.gd) | States, economy, levels, bulk capsules, boids, camera, pickups, combat, UI |
| [scripts/config.gd](scripts/config.gd) | **All balance numbers**, capsule drops, pickups, world + flock |
| [scripts/fighter.gd](scripts/fighter.gd) | Fielded character stats + velocity |
| [scripts/enemy.gd](scripts/enemy.gd) | Enemy data |
| [scripts/skill.gd](scripts/skill.gd) | Skill base class |
| [scripts/skills.gd](scripts/skills.gd) | All six skills |
| [scripts/arena_view.gd](scripts/arena_view.gd) | Camera/world, coins/boosts, run-boost panel, clicks |
| [scripts/ui.gd](scripts/ui.gd) | Theme, level colours, drawing helpers |
| [scripts/avatar.gd](scripts/avatar.gd) | Role/race avatar control |
| [scripts/field_card.gd](scripts/field_card.gd) | Field slot card + level colour tick |
| [scripts/capsule_visual.gd](scripts/capsule_visual.gd) | Capsule machine art |
| [export_presets.cfg](export_presets.cfg) | Single-threaded Web preset |
| `docs/` | Exported Web build |

## Validation

- Headless `godot --headless --path . --quit` loads with no script errors.
- **Free first capsule:** start `coins=0`, `free=true`, price 0; buying consumed
  it (`bought=1`, next price 20); a total wipe with an empty inventory re-armed
  it on Continue; adding an inventory spare disabled it (price 20).
- A scripted run confirmed:
  - **BUY 10** spent 220 coins and set 10 capsules **ready** (bought 10,
    inventory still 0); a second buy was ignored; **OPEN 10 CAPSULES** added all
    ten to the inventory and listed them **best-first** (sample: Lv4, Lv4, Lv4,
    Lv2...), with the top row marked **BEST**;
  - with **Quick buy** on, **BUY 10** skipped the ready/reward page (stock 0),
    put all ten pulls in the inventory, and showed a 10-row bottom-right popup
    for 4 s (hidden after 5 s), sorted best-first with the top row **BEST**;
  - the best four were fielded (cap 5);
  - capsule level rolls over **200,000** samples landed at **70.1 / 24.9 / 4.0 /
    0.94 / 0.055 %**, matching 70/25/4/0.95/0.05;
  - buying/opening a capsule **during the run** put the pull in the inventory
    (Add to field / Field are prep-only);
  - a spawned coin paid **+25** on pickup and a spawned boost added
    **DMG +10%** to `run_buffs`;
  - a forced wipe dropped the field to 0, set **GAME OVER**, kept the 6
    unfielded inventory characters, and cleared the run boosts; **Continue**
    returned to prep.
- The camera tracked the living flock centroid (`(1182.8, 1081.9)` vs
  `(1182.4, 1087.8)`, ~6 units) while the boids roamed the 2400 × 1600 map.
- A 20 s movement test with a coin 60 units away and a boost 170 units away
  collected the **boost first** (priority over coins) and held the average
  character speed at the **37.2** floor (60% of 62) with a 39.1 mean; before
  the per-character floor the minimum dipped to 19.5.
- Enemy avoidance: with a stationary enemy **60** units from the party and a
  coin **50** units beyond it, the party backed off to **110** units and left
  the coin uncollected (0 coins, 1 pickup left).
- A mixed field (Lv1–Lv10 demo) was rendered to check the grey→green→gold
  level ramp, the 5/5 field cap, the coin/boost pickups, the top-left RUN
  BOOSTS panel and the rare Lv5 capsule result.
- The Web export loads (`index.wasm`/`index.pck` served, Godot boot screen).
