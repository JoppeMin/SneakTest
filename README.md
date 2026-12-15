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

1. **PREP** — start with **0 coins** and a **party limit of 1**. At a fresh
   game or after a wipe/Continue, a free capsule is offered only while your
   inventory is empty and your coins are below the flat single-capsule price
   (20); the buy button turns **gold** when it is. If you can already afford
   one, there is no free capsule and the entitlement is forfeited rather than
   banked. Buy/open the capsule, add characters to the **party**, merge
   duplicates into higher **star tiers**, then **START RUN**. Characters gain
   levels through XP while fielded. The **skill tree** is the coin sink for
   extra party slots and permanent upgrades.
2. **RUNNING** — the flock roams and fights on its own. Capsules stay on sale
   (single or **10×**), but mid-run pulls go to the **inventory** — adding to
   the party is prep-only. Enemies drop coins and rare run boosts; the flock
   bends to collect them. Each level has a finite spawn phase (3 hidden wave
   lengths); after that spawning stops and the level cannot end until **every
   living enemy is dead**. The last kill starts a **5-second pickup window**;
   after it, the level-complete prompt offers **Extract party** (return all
   fielded characters to the inventory and end/reset the run) or **Keep going**
   (next level, faster scaling and a higher money multiplier). Wave numbers
   are not shown on the HUD.
3. **RUN OVER** — death is permanent: a fallen character is gone, and there is
   no revive. When the party is empty the run ends, spawning stops, and the
   **unfielded inventory** remains. A wipe is the only way to lose fielded
   characters; extraction is the safe exit.
4. **Next run** starts at **level 1** again. Coins, unfielded roster, skill-tree
   levels and the **best-level progression / money multiplier** persist.

> There is no auto-buy and no auto-merge. The only automation is **Quick buy**.

![Prep: party of 5, level colours, bulk rolls](preview_prep.png)

## Money multiplier

Every new **best wave** adds **+6% permanent coin income**:

```
money multiplier = 1 + best_wave * 0.06
```

It is shown in the top bar and in the run-over summary, and it applies to every
coin drop. Wave numbers are hidden from the HUD; **BEST** shows the best level
cleared, while the multiplier itself is driven by the internal best wave. Each
level's spawn phase is 3 hidden waves of 18 s, and higher levels keep scaling
enemy stats and spawn rates.

The multiplier is tracked **exactly**: each enemy's base 1-coin drop banks
`1 × money_mult × tree coin bonus` as a float, so the fractional part accumulates
instead of being rounded away per coin. Below **50 coins** the balance shows one
decimal (`1.1`); at **50+** the display drops the decimal (`50`), but the
fraction still counts internally and is used for every purchase.

## Characters, XP & capsule levels

Capsules roll a random **role + race** with equal odds. The character level is
rolled separately:

| Level | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Chance | 70% | 25% | 4% | 0.95% | 0.05% |

After that, characters **gain XP by fighting**. Every living member of the
party gets **1 XP for every enemy the party kills**, before the party-size
modifier. **Each party member reduces XP gain by 10%**, so 1 hero earns 90%,
2 earn 80%, 3 earn 70%, 4 earn 60% and a full party of 5 earns **50%**. XP is
fractional and displayed to one decimal when needed; the party panel header
shows the current **XP %**. The next level costs
`round(29 × 1.2 ^ (level − 1))` XP (29, 35, 42, 50, ...). A solo Lv1 hero
reaches Lv2 after about 33 kills (one level-1 clear has 29 enemies); a 5-hero
party earns 50% and needs about 58 kills. Levels raise HP, damage, attack
speed, range (1% per level), crit and move speed; level 3 unlocks the second
skill. Levels cap at **20** and the cap is displayed as **MAX** instead of the
number 20. XP progress is kept on the character — in the party or in the
inventory — and is shown as an XP bar on party cards plus a numeric
`XP a / b` in cards and the detail panel. Level-ups heal the extra max HP
gained.

**Level colour ramp (0 → 20):** grey → green at 10 → golden yellow at 20. It is
used on avatar level badges, the party-card top tick, inventory level text, the
detail panel and the capsule result.

Every capsule costs a flat **20 coins** — the price never rises with purchases —
and **BUY 10** costs **200 coins**. A free single capsule is offered only at a
fresh game or after a wipe/Continue, while your inventory is empty and your
coins are below 20; the button is gold. If you can afford one, the free
entitlement is forfeited rather than banked, and any paid single purchase or
**BUY 10** also consumes it. **BUY 10** queues ten capsules in the machine;
**OPEN 10 CAPSULES** shows what came out in a **best-first list** and adds them
all to the inventory. The single capsule keeps its detail card with Add to party
/ Send to inventory.

The **Quick buy** toggle in the top bar skips the ready/reward pages: a purchase
opens immediately, its pulls go to the inventory, and a small **rewards popup**
appears in the arena's bottom-right corner for a few seconds (sorted
best-first). Turn it off for the full reveal.

| Role | Glyph | Style |
| --- | --- | --- |
| Warrior | `W` | High HP, **short-range projectile**, Stomp / Rage |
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

- base movement speed is **doubled for both sides**
  (`CAConfig.GLOBAL.move_mult = 2.0`), so characters *and* enemies cross the map
  twice as fast; skill-tree Move speed and the human conditional stack on top;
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
- a gentle **role-rank preference** nudges warriors **+50**, mages **+4** and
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
| Stomp | Warrior 1 | AoE damage + **knockback** around self | 5 s |
| Rage | Warrior 3 | All allies +50% crit for 5 s | 10 s |
| Fireball | Mage 1 | Projectile with a small explosion | 10 s |
| Heal | Mage 3 | Heals nearby allies for 25% max HP | 20 s |
| Triple Shot | Ranger 1 | Fires three arrows | 8 s |
| Volley Command | Ranger 3 | All allies double attack speed for 5 s | 15 s |

Team buffs never stack: a second Rage/Volley only refreshes the duration.
Each **party card shows both ability cooldowns** as a READY/seconds label plus a
progress bar, so availability is visible without opening the detail panel.

## Party & merging

- **The party limit starts at 1**; the **Party size** skill-tree node adds +1
  per level (max 5). Extras wait in a **stacked inventory** (counts per
  role/race/star tier/level/XP), so large numbers of capsules stay cheap to
  manage.
- Every character has **three star slots**. Merging requires the **same role,
  race and star tier** (0 → 1 → 2 → 3 stars; level and XP may differ). The
  result gains one star and its level is the **rounded average of both
  characters' levels**; XP progress is averaged too.
- **Star tier multiplies every character stat:** 1 star = **×1.25**, 2 stars =
  **×1.5**, 3 stars = **×2.0** versus the original. This covers HP, damage,
  attack speed, range, crit and move speed.
- Merging **consumes both characters**. It opens a confirmation that shows the
  two consumed characters and the new character (level, stars, XP, and whether
  it stays on the field or goes to the inventory) before anything happens.
- A fielded character merged with an inventory copy **stays on the field**.
  Merging two fielded copies creates one fielded copy; inventory + inventory
  stays in the inventory.
- **Merge all** (top bar) previews every merge in the chain one at a time, each
  with its own confirmation; it is PREP-only.
- The flock's speed cap is the **average** of the party's move speeds; a
  **cruise floor (60%)** keeps it from stalling when its steering forces cancel.

## Party / inventory

- Party cards show role, race, level, star tier, live HP, an XP bar and both
  **ability cooldowns** (label + progress bar). Click one for stats, skills and
  cooldowns.
- **Click a party card** to move that character to the inventory; **click an
  inventory row** to add it to the party — a single click, PREP only. With the
  party full the inventory click is refused.
- The detail panel keeps **To inventory / To party** buttons and a manual
  **Merge** (with the same confirmation).
- **Merge all** (top bar) previews every matching pair as a confirmation step;
  PREP only.
- **Buying, opening and the 10× bulk open** work in **PREP and RUNNING**;
  mid-run pulls go to the inventory. **Add to party** (capsule result) and the
  inventory **Party** action are **PREP-only**, as are bench and manual merge.

## Enemies, coins & run boosts

- Enemies spawn around the moving party, just outside the camera view: grunts,
  faster runners and tanky brutes. Hidden-wave scaling raises HP, damage, speed and
  spawn rate/count. **Every enemy drops exactly 1 coin** — the base drop no
  longer scales; the money multiplier and the tree Coin value upgrade multiply
  the amount banked.
- Enemies always head for the **nearest living party member**. With nobody left
  they fall back to the party's last center — never a fixed map center.
- **Every enemy drops a coin**; the flock's boids bend toward the nearest coin
  inside **400** units, but a **boost pickup takes priority** over coins;
  characters collect a coin within a generous **54** units (**52** for boosts,
  both raised by the tree Pickup range node). When a character touches a coin,
  a coin graphic **slerps along an arc to the COINS counter** and the balance
  updates on arrival, banking `1 × money multiplier × tree coin bonus`. Coins
  are only collected when a character touches them.
- **5% of enemies** also drop a run-only stat boost, collected the same way:
  `DMG +10%`, `ATK SPD +8%`, `MOVE +8%`, `CRIT +2%`, `ARMOR +5%`. The collected
  totals appear in the **top-left RUN BOOSTS** panel in the arena. Boosts apply
  for the current run only and are cleared when it ends.

## Run levels & extraction

- Pressing **START RUN** asks how the run will be played:
  - **REGULAR RUN** — every cleared level pauses and offers EXTRACT PARTY or
    KEEP GOING.
  - **RUN TO THE DEATH** — the level-complete prompt is skipped; after each
    cleared level the run automatically advances to the next one and keeps
    going until the whole party is wiped out. All fielded characters are lost
    on the wipe. The phase strip shows **TO THE DEATH**, and the mode is saved
    with an active run.
  - **CANCEL** returns to prep without starting.
- A run is split into **levels**. Each level starts with a finite **spawn
  phase** lasting `CAConfig.RUN.waves_per_level` hidden wave lengths (3 × 18 s
  by default). During that phase enemies spawn at the usual scaling rate.
  **Wave numbers are not shown on the HUD** — the top bar shows the current
  **LEVEL** and **BEST** (best level cleared); the internal hidden wave count
  still drives enemy scaling and the money multiplier.
- When the spawn phase ends, spawning **stops**. The level stays active until
  **every living enemy is dead**. Once the last enemy is killed, a **5-second
  pickup window** (`CAConfig.RUN.clear_delay`) runs with no enemies and no
  spawns, so the characters can keep roaming and collect coins/boosts. Only
  after that window does the level-complete prompt appear.
- The prompt pauses the run and offers:
  - **EXTRACT PARTY** — every fielded character goes back to the **inventory**
    with its level, XP and star tier. The run ends, enemies/projectiles/pickups
    clear, run boosts and buffs reset, and run progression returns to level 1.
    Coins, best level, money multiplier, skill tree and unfielded inventory are
    kept.
  - **KEEP GOING** — the next level begins with a fresh spawn phase. Enemy
    spawn interval and spawn count keep scaling, and the money multiplier keeps
    rising.
- A total wipe still ends the run permanently (no extraction); extraction is
  only offered at the level-complete prompt while the party is alive.

## Death & game over

- **Death is permanent.** A character whose HP reaches zero is removed from the
  party on the spot — no revive, no bench. It does not return to the inventory.
- When the **party becomes empty** (every member has died), the run ends:
  spawning stops, enemies/projectiles/pickups are cleared, and the run-over
  overlay appears. The **unfielded inventory is untouched**.
- **Continue to prep** returns to the base; buy/open capsules, fill a new party
  from the survivors and any new pulls, then **START RUN** starts again at
  level 1 while keeping the money multiplier and skill-tree levels.
- The **party limit is 1 + the Party size skill-tree level (max 5)**. Capsules
  and the 10× bulk open are usable during a run (new characters go to the
  inventory); adding to the party, bench and manual merge are prep-only.
- If the wipe leaves **no unfielded survivors**, the next prep offers the free
  capsule again only while coins are below 20; if you can afford one, no free
  capsule is granted. If any inventory spares remain, the normal price applies.

![Skill tree](preview_tree.png)
![Running](preview.png)
![Capsule result](preview_capsule.png)
![Run over](preview_gameover.png)

## Skill tree (coin sink)

Open **Skill tree** in the top bar during PREP. Upgrades are permanent for the
session and bought with coins; **Settings → Clear current progress** clears them.

| Node | Levels | Effect | Costs |
| --- | --- | --- | --- |
| Party size | 4 | +1 party slot per level (party starts at 1, max 5) | 50 / 120 / 250 / 500 |
| Coin value | 5 | +10% coin value per level | 40 / 80 / 160 / 320 / 640 |
| Move speed | 5 | +6% party move speed per level | 40 / 80 / 160 / 320 / 640 |
| Attack speed | 5 | +6% party attack speed per level | 40 / 80 / 160 / 320 / 640 |
| Pickup range | 5 | +15% coin/boost pickup range per level | 30 / 60 / 120 / 240 / 480 |
| Elven tempo | 1 | With 3+ elves in the party: +50% attack speed | 150 |
| Orcish fury | 1 | With 3+ orcs in the party: double all damage | 150 |
| Human stride | 1 | With 3+ humans in the party: +50% move speed | 150 |
| Dwarven resilience | 1 | With 3+ dwarves in the party: regenerate 2% HP/s | 150 |

- The four **conditional** skills must be bought first; they then activate only
  while the party contains at least **3** of that race. The tree row marks them
  **ACTIVE** when the condition is met.
- Conditionals stack with the flat upgrades (e.g. Human stride multiplies the
  Move speed node).
- The tree can be opened **at any time, including mid-run**; purchases apply
  immediately while the run continues behind the overlay.
  **Settings → Clear current progress** clears it.

## Saving & settings

- Progress **auto-saves to `user://capsule_arena_save.json` every 5 seconds**
  and immediately on key actions: capsule buys/opens/claims, merges, skill-tree
  purchases, party changes, level checkpoints, Keep going, extraction, game
  over and Continue. On desktop the file is in Godot's user-data folder; the
  **Web build uses the same `user://` path, which Godot persists in the
  browser's IndexedDB** for that site/origin, so progress survives reloads and
  refreshes. Clearing site data clears it.
- If browser storage is blocked (for example private browsing or a blocked
  storage permission), the status bar shows **“Browser storage unavailable —
  progress will not persist.”**
- Saved state includes coins (including coins still flying to the counter),
  best level + best wave / money multiplier, capsule purchases and stock, a
  pending capsule result, the free-capsule flag, Quick buy, skill-tree levels,
  every party and inventory character, and an active run: level, hidden wave
  clock, spawn-window countdown, pickup-timer state, time, kills, spawn timer,
  live enemies, ground pickups, run boosts, Rage/Volley timers, the level
  prompt and the chosen run mode (Regular / Run to the Death).
- Loading an active run resumes it at the same level, hidden wave clock, spawn
  countdown and pickup-timer state with the party's HP, position and ability
  timers, plus the saved enemies and ground pickups. Projectiles and visual
  effects are transient. A pending capsule result goes to the inventory. A save
  made on the game-over screen reopens in PREP.
- **Tolerant saves:** character records store only role/race ids and
  progression values (level, XP, stars) — never derived stats — so balance and
  stat changes recalculate automatically. Unknown roles/races fall back to the
  first configured one instead of dropping the character; levels, XP and stars
  clamp to current caps; if the party cap shrinks, extra party members move to
  the inventory; unknown skill-tree nodes are ignored. The file carries
  `format`/`version` fields and a migration hook in `CASaveData.migrate()`.
  When changing the schema, bump `CASaveData.VERSION` and add a migration
  instead of deleting old progress.
- **Settings → Clear current progress** asks for confirmation, resets the
  session (coins, roster, skill tree, best level, capsule purchases, Quick buy)
  and replaces the save with a fresh one.

## Tuning & extending

**All balance numbers live in [`scripts/config.gd`](scripts/config.gd):**
arena view, world size, camera follow, starting coins, flat capsule price + level
rates + bulk count, party cap + **skill-tree costs/effects**, pickups (coin/boost
radii, weights, drop chance, stat amounts), classic boid weights, **global 2×
movement**, level scaling, role stats, race modifiers, skill numbers (incl. Stomp
knockback), enemy scaling/types, money multiplier, caps.

- **New role:** add role stats + `rank` (its line in the flock) +
  `skill1`/`skill3` ids to `CAConfig.ROLES`, then implement those skills.
- **New race:** add modifiers to `CAConfig.RACES`.
- **Party movement:** tune `CAConfig.FLOCK` (neighbour/separation radii,
  weights, seek, role bias, the `min_cruise_fraction` floor, and the
  `enemy_avoid_radius` / `enemy_avoid_weight` short-range avoidance),
  `CAConfig.WORLD` (map size/margins) and `CAConfig.CAMERA` (follow speed);
  each role's `rank` sets its line.
- **Capsule drops:** edit `CAConfig.CAPSULE.level_rates` (the 70/25/4/0.95/0.05
  table), `base_price` (the flat 20-coin single price) and `bulk_count` (10;
  BUY 10 is `base_price × bulk_count`). The **party limit** is `1 + party
  skill-tree level`, capped by `MAX_FIELD` (5); `CAConfig.TEAM.max_field` is
  that max.
- **XP & stars:** edit `CAConfig.XP` (`per_kill`, `base_required`, `growth`),
  `CAConfig.XP.per_member_reduction` (0.10 per party member),
  `CAConfig.XP.min_gain_mult` (0.5 floor), `CAConfig.LEVEL.max` (20) and
  `CAConfig.LEVEL.range_step` (per-level range growth), and `CAConfig.TIER.max`
  (3 stars). The merge preview and
  confirmation flow lives in `main.gd`'s roster/merging section
  (`_request_merge_for_unit`, `_find_any_merge_pair`, `_merge_result`); star
  stat multipliers are `CAConfig.TIER.stat_multipliers`.
- **Run levels:** edit `CAConfig.RUN.waves_per_level` (spawn-phase length in
  hidden waves, 3 by default) and `CAConfig.RUN.clear_delay` (the 5 s pickup
  window after the last enemy dies). The spawn window, last-enemy check,
  **EXTRACT PARTY** / **KEEP GOING** prompt and run-progress reset live in
  `_tick_run()`, `_update_level_clear()`, `_complete_level()`,
  `_open_level_prompt()`, `_on_extract_party()`, `_on_keep_going()` and
  `_clear_run_progress()`.
- **Skill tree:** edit `CAConfig.SKILL_TREE` (labels, descriptions, max levels,
  per-level costs). `main.gd` has `_party_limit()` / `_tree_*_mult()` for the
  effects and `_refresh_tree()` / `_buy_tree_node()` for the UI.
- **Movement speed:** the 2× base is `CAConfig.GLOBAL.move_mult`; the tree Move
  speed node and the Humans conditional multiply it.
- **Coins:** every enemy's base drop is fixed at 1 (`_spawn_enemy`); the money
  multiplier and `_tree_coin_mult()` scale the banked value. Coins are floats,
  so the multiplier's fraction accrues; `_format_coin_amount()` switches from
  one decimal to an integer display at 50.
- **Free capsule:** `CAConfig.START.coins` is **0**. A fresh game or a
  wipe/Continue arms the one-time free capsule only when the inventory is empty
  and `coins < base_price` (20); `_free_capsule_active()` forfeits it as soon as
  the player can afford one, including after earning coins, so spending back
  below 20 does not restore it. Any single purchase (free or paid) consumes it,
  and BUY 10 clears it too. Loading a save preserves the saved flag but applies
  the same inventory/affordability gate; it never re-arms a spent entitlement.
  The golden button styling lives in `_update_buttons`.
- **Coins & boosts:** edit `CAConfig.PICKUPS` (attraction/pickup radii, the
  coin/boost weights — boosts outrank coins — the 5% drop chance, the stat
  amounts and colours); the tree Pickup range / Coin value nodes scale these.
  The enemy base coin is fixed at 1.
- **Coin flight:** edit `CAConfig.COIN_FLY` (`duration` 0.32 s, `radius`,
  `arc_fraction` / `arc_max`). The arc is computed with `Vector2.slerp` around
  a pivot below the chord in `_coin_fly_position()`; the overlay is
  `scripts/coin_fly_layer.gd`.
- **Saving:** `scripts/save_data.gd` (`CASaveData`) owns the path, format,
  version, JSON IO and migration hook. `main.gd` has `_save_progress()`,
  `_load_progress()`, `_sanitize_unit_data()` and the 5 s autosave trigger.
  Bump `CASaveData.VERSION` and add a block in `migrate()` when changing the
  save schema.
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
| [scripts/main.gd](scripts/main.gd) | States, economy, party, XP/levels, star merges and confirmations, run levels/extraction, skill tree, bulk capsules, boids, camera, pickups, combat, UI |
| [scripts/config.gd](scripts/config.gd) | **All balance numbers**, capsule drops, skill tree, pickups, world + flock |
| [scripts/fighter.gd](scripts/fighter.gd) | Party character stats, XP, star tier + velocity |
| [scripts/enemy.gd](scripts/enemy.gd) | Enemy data (incl. knockback) |
| [scripts/skill.gd](scripts/skill.gd) | Skill base class |
| [scripts/skills.gd](scripts/skills.gd) | All six skills |
| [scripts/arena_view.gd](scripts/arena_view.gd) | Camera/world, coins/boosts, world-to-screen conversion, run-boost panel, clicks |
| [scripts/coin_fly_layer.gd](scripts/coin_fly_layer.gd) | Full-screen coin-flight overlay drawn on top of the UI |
| [scripts/ui.gd](scripts/ui.gd) | Theme, level colours, drawing helpers |
| [scripts/avatar.gd](scripts/avatar.gd) | Role/race avatar control |
| [scripts/field_card.gd](scripts/field_card.gd) | Party card: role/race/level, stars, HP/XP bars, both cooldown bars |
| [scripts/star_row.gd](scripts/star_row.gd) | Reusable three-star tier control |
| [scripts/capsule_visual.gd](scripts/capsule_visual.gd) | Capsule machine art |
| [scripts/save_data.gd](scripts/save_data.gd) | Versioned save file IO, schema version and migration hook |
| [export_presets.cfg](export_presets.cfg) | Single-threaded Web preset |
| `docs/` | Exported Web build |

## Validation

- Headless `godot --headless --path . --quit` loads with no script errors.
- **Free capsule & flat price (current build, headless):** a fresh game started
  at `coins=0` with the entitlement armed and the single price 0; buying
  consumed it (`bought=1`, next price 20, BUY 10 200). At 19 coins it was still
  active; at 20 coins it was inactive and the entitlement was cleared, and
  dropping back to 0 coins did not restore it. With enough coins a paid single
  charged 20 (100 → 80), and both prices stayed 20/200 across repeated single
  and BUY 10 purchases. Wipe/Continue with an empty inventory re-armed it at
  19 coins but not at 20+; an inventory spare blocked it. Coin income that
  reached 21 also cleared it, and loading a save with `free_capsule_ready=true`
  at 20 coins cleared it instead of banking it. Save/load still worked
  (`CASaveData.VERSION` remains 3).
- A scripted run confirmed:
  - **BUY 10** spent 200 coins and set 10 capsules **ready** (bought 10,
    inventory still 0); a second buy was ignored; **OPEN 10 CAPSULES** added all
    ten to the inventory and listed them **best-first** (sample: Lv4, Lv4, Lv4,
    Lv2...), with the top row marked **BEST**;
  - with **Quick buy** on, **BUY 10** skipped the ready/reward page (stock 0),
    put all ten pulls in the inventory, and showed a 10-row bottom-right popup
    for 4 s (hidden after 5 s), sorted best-first with the top row **BEST**;
  - the best four joined the party (cap 5);
  - capsule level rolls over **200,000** samples landed at **70.1 / 24.9 / 4.0 /
    0.94 / 0.055 %**, matching 70/25/4/0.95/0.05;
  - buying/opening a capsule **during the run** put the pull in the inventory
    (Add to party / Party are prep-only);
  - a spawned coin paid **+25** after its flight to the counter and a spawned
    boost added **DMG +10%** to `run_buffs`;
  - a forced wipe dropped the party to 0, set **GAME OVER**, kept the 6
    unfielded inventory characters, and cleared the run boosts; **Continue**
    returned to prep.
- New-systems test:
  - the **party limit** started at **1**; clicking an inventory row added the
    character, clicking its party card moved it back, and a second add was
    refused at cap 1;
  - buying **Party size** once raised the cap to **2** (coins 9950);
  - conditionals with the tree bought: **3 elves** (+Elven tempo) → attack ×1.5;
    **3 orcs** (+Orcish fury) → damage ×2.0; **3 humans** (+Human stride) → move
    ×1.5; **3 dwarves** (+Dwarven resilience) → **75 → 78 HP** in 1 s (2% of
    150);
  - **Merge all** merged every matching pair, including chains, until nothing
    was left; PREP-only;
  - the **coin drop** was the fixed base **1 × money_mult 2 → 2**; the
    multiplier's fraction is banked exactly (a 1.06× drop adds 1.06, shown as
    `1.1` below 50 and as an integer at 50+ while the fraction is kept);
  - **Stomp** applied a **340** knockback; a stationary enemy 30 units away was
    pushed to **64** units after 0.1 s;
  - movement: a Lv1 warrior/human had **124** move (62 base × 2) vs the enemy base
    **68**;
  - **Warrior** (renamed from Melee): range **130** (outside the 110-unit
    avoidance) with a short-range **slash** projectile; an enemy at 120 lost
    **11 HP** to it, and a close enemy at 60 still triggered a shot while the
    warrior backed off;
  - the **skill tree** rendered all 9 rows; purchases now work **during a run**
    and apply immediately.
- The camera tracked the living flock centroid (`(1182.8, 1081.9)` vs
  `(1182.4, 1087.8)`, ~6 units) while the boids roamed the 2400 × 1600 map.
- A 20 s movement test with a coin 60 units away and a boost 170 units away
  collected the **boost first** (priority over coins) and held the **60% cruise
  floor** of the doubled speed cap.
- Enemy avoidance: with a stationary enemy **60** units from the party and a
  coin **50** units beyond it, the party backed off to **110** units and left
  the coin uncollected (0 coins, 1 pickup left).
- A mixed party (various-level demo) was rendered to check the grey→green→gold
  level ramp, the 5/5 party cap, the party-card cooldowns, the coin/boost
  pickups, the top-left RUN BOOSTS panel and the rare Lv5 capsule result.
- **XP & star-tier progression (current build):**
  - `CAFighter.xp_required()` is 29 / 35 / 42 / 50 / ... / 772 for levels 1–19
    and 0 at the level-20 cap;
  - XP gain multipliers for 1–5 party members measured 0.9 / 0.8 / 0.7 / 0.6 /
    0.5; a solo Lv1 Warrior gained 0.9 XP per kill and reached Lv2 after 33
    kills with 0.7 XP left (next requirement 35; text `XP 0.7 / 35`);
  - a 5-member party gained 0.5 XP each per kill; after 29 kills the Lv1 hero
    had 14.5 / 29 XP and was still Lv1; the party header showed XP 50%;
  - a Lv20 Warrior has 592.85 HP, 45.79 damage, 0.3241 s attack interval,
    154.7 range, 33.5% crit and 218.24 move (Lv1: 150 HP, 11 damage, 0.72 s,
    130 range, 5% crit, 124 move);
  - `_grant_kill_xp()` gave all living party members the same scaled XP;
  - merging two inventory Warrior/Human characters at Lv3 (XP 4) and Lv5
    (XP 8) — same star tier — showed the confirmation (two consumed cards plus
    the new character) and produced one Lv4, 1-star unit with XP 6;
  - merging a fielded Lv2 Mage with an inventory Lv6 Mage produced a fielded
    Lv4, 1-star unit with XP 5 and full HP, consuming the inventory copy;
  - Merge all on four same-type 0-star units required one confirmation per
    step and chained them into one 2-star unit in three merges;
  - a Lv5 Warrior/Human measured exactly 1.25× / 1.5× / 2× the base HP, damage,
    attack speed, range, crit and move speed at 1 / 2 / 3 stars;
- **Run levels & extraction (current build):**
  - the HUD shows LEVEL and BEST only; there is no WAVE label;
  - a strong party with one Lv1 hero: the 54 s spawn phase produced 29 enemies;
    one enemy was still alive when spawning stopped, so no prompt appeared;
    killing it started a 5.00 s timer and the LEVEL 1 COMPLETE prompt appeared
    5.05 s later;
  - with 5 party members the Lv1 hero received 14.5 / 29 XP from those kills
    (still Lv1);
  - at that prompt, EXTRACT PARTY returned all 5 fielded characters to the
    inventory, reset time/run level/spawn window/timer/kills to 0, kept coins
    153.61, best level 1, best wave 3, multiplier x1.18; the next Start Run
    began at LEVEL 1 with a 54 s spawn window;
  - forcing a wipe showed “Reached level 1 … (best level 1)” on game over, with
    no wave text.
  - START RUN opened the mode dialog with state still PREP; CANCEL closed it;
    REGULAR RUN started with `run_to_death=false` and its cleared level showed
    the LEVEL 1 COMPLETE prompt;
  - RUN TO THE DEATH set the phase strip to **TO THE DEATH**, and after the
    same level clear it auto-advanced to LEVEL 2 with no prompt and no
    extraction overlay (run_to_death=true, best level 1, 54 s spawn window).
- **Coin flight animation (current build):**
  - a 2.5-coin pickup left the balance at 10.0 immediately; after 0.16 s it
    was still 10.0, and after 0.33 s it was 12.5 with the flight queue empty;
  - the path started at the pickup, ended at the COINS label centre, and its
    midpoint was **179 units off the straight chord** (an arc, not a lerp);
  - two pending flights (3.5 + 1.25) were banked by the flush path used at run
    end/extraction; an extraction during a pending 5.0 flight banked it
    (coins 21.25 → 26.25).
- **Save/load (current build):**
  - a run saved at t=20.00 (level 1, wave_clock 20, 34 s spawn window
    remaining, 2 enemies, 3 pickups, best level 0) reloaded exactly: state
    RUNNING, the same counters, 2 enemies and 3 pickups;
  - continuing after that reload reached LEVEL 1 COMPLETE at 29 kills; with 5
    party members the Lv1 hero had 14.5 / 29 XP and stayed Lv1;
  - KEEP GOING; a save at t=74.55 in level 2 (wave_clock 66, 42 s spawn window
    remaining, 3 enemies) reloaded with the same level-2 state;
  - a save taken when the level-2 pickup timer was active (timer 5.00 s, no
    enemies) reloaded with the timer still active and showed LEVEL 2 COMPLETE
    after it ran out;
  - old version-1 running saves without the new clear-phase fields loaded as
    RUNNING with derived level 2, wave_clock 54.1 and a 53.9 s spawn window;
    an old prompt-open save reopened the LEVEL 1 COMPLETE prompt;
  - an old version-2 save without a run-mode field loaded as a regular run;
  - a RUN TO THE DEATH run saved after clearing level 1 (run_level 2) reloaded
    as RUNNING with run_to_death true, phase **TO THE DEATH**, and the Lv1
    hero's fractional 14.5 / 29 XP intact;
  - Clear current progress reset memory and wrote a fresh save; reloading was
    fresh;
  - a synthetic version-99 save with an unknown role/race, level 99, tier 99,
    excessive XP, an unknown tree node and over-cap values loaded with
    fallbacks/clamps; no progress was wiped. An earlier overflow case moved 2
    of 7 party members into the inventory when the cap was 5;
  - corrupt JSON fell back to a fresh session.
- **Web build (rebuilt 2026-12-15):**
  - served `docs/` locally and loaded it in headless Edge; the game rendered
    with the new top bar (no WAVE label) and the party header `0 / 1 · XP 100%`;
  - clicked **Quick buy** and then the **FREE CAPSULE** button; a Warrior
    appeared in the inventory with `XP 0 / 29` and the machine changed to
    Bought 1 / Next 20;
  - reloaded the page: **Progress loaded.**, Quick buy, the inventory Warrior,
    Bought 1 and next price 20 were all restored (IndexedDB-backed `user://`
    persistence works in the Web build).
- The Web export loads (`index.wasm`/`index.pck` served, Godot boot screen).
