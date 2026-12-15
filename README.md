# Capsule Arena — Godot edition

An endless autobattler / incremental game with a tilted **2.5D** presentation,
rewritten in **Godot 4.7.2** (2D, GL Compatibility). Gameplay runs on a flat XY
plane; the arena view projects it into a Don't Starve-style tilted field with
upright sprites, ground shadows and depth sorting. Simple shapes and procedural
UI are used as placeholder art.

![Battle tab: empty CAMP arena](preview_start.png)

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

1. **PREP (CAMP)** — start with **0 coins** and a **party limit of 1**. At a fresh
   game or after a wipe/Continue, a free capsule is offered only while your
   inventory is empty and your coins are below the flat single-capsule price
   (20); the buy button turns **gold** when it is. If you can already afford
   one, there is no free capsule and the entitlement is forfeited rather than
   banked. Buy/open the capsule, add characters to the **party**, merge
   duplicates into higher **star tiers**, then **START RUN**. Characters gain
   levels through XP while fielded. The **skill tree** is the coin sink for
   extra party slots and permanent upgrades: it is an invisible 11 × 11 grid
   where only the centre node is available at first. The Upgrades tab panel
   sizes itself around the revealed nodes, shows the next hidden ring as inert
   `?` cells, and buying a node reveals the upgrades next to it.
2. **RUNNING (BATTLE)** — pressing START RUN starts at level 1 immediately; there
   is no mode chooser and no pause between levels. The flock roams and fights
   on its own. Capsules stay on sale (single or **10×**), but mid-run pulls go
   to the **inventory** — adding to the party is prep-only. Enemies drop coins
   and rare run boosts; the flock bends to collect them. Each level has a
   finite spawn phase (3 hidden wave lengths); after that spawning stops and
   the level cannot end until **every living enemy is dead**. The last kill
   starts a **5-second pickup window**, after which the level completes and the
   next level starts automatically. Wave numbers are not shown on the HUD. At
   any time during a run, click **RETREAT** in the top HUD (available on every
   tab): no new levels start, but the current level's remaining waves still
   spawn and are fought; when that level completes, the party extracts safely,
   the inventory is kept, and the run resets.
3. **RUN OVER (RUN ENDED)** — death is permanent: a fallen character is gone, and there is
   no revive. When the party is empty the run ends, spawning stops, and the
   **unfielded inventory** remains. A wipe is the only way to lose fielded
   characters; Retreat is the safe exit.
4. **Next run** starts at **level 1** again. Coins, unfielded roster, skill-tree
   upgrades and the **best-level progression / money multiplier** persist.

> There is no auto-buy and no auto-merge. The only automation is **Quick buy**.

![Squad tab during a live run: party, inventory and hero detail](preview_prep.png)

## Interface & view

The HUD is built for a casual/idle loop: a slim integrated top bar, four bottom
tabs, and a live arena that stays visible behind all of them. The **Battle** tab
has the arena as its whole focus; the other tabs sit over it with a
semi-transparent scrim.

- **Top HUD** — brand, phase chip, **RETREAT** during runs, **COINS**,
  **COIN BONUS**, **BEST** and Settings. The phase chip reads **CAMP** for prep,
  **BATTLE** for a run, **RETREATING** after a retreat order and **RUN ENDED**
  after a wipe. Short action messages are transient toasts rather than a
  permanently filled status strip.
- **Battle** (default tab) — the full-bleed 2.5D arena. With no fielded party it
  shows one clear call to action for Capsules (or Squad); once a party exists, a
  large **START RUN** button sits at the bottom. During a run a compact
  top-left chip shows **LEVEL**, **KILLS**, **PARTY**, level progress and the
  current objective. Switching tabs never pauses the run.
- **Squad** — party cards, stacked inventory and a hero detail panel; the
  add/move/merge buttons act on the selected hero. The header shows party size
  and XP gain.
- **Capsules** — the summon machine, **BUY** / **BUY 10** / **OPEN** actions,
  Quick buy, odds and the free-capsule rule.
- **Upgrades** — the permanent skill grid as a tab rather than a modal.
  **BACK TO BATTLE** or **Esc** returns to the arena.

The arena is still simulated in flat XY, but rendered in 2.5D: a mild
perspective projection tilts the ground plane, upright billboard sprites stand
on it with ground shadows, and entities are y-sorted. Click/tap positions are
converted back through the inverse projection, and fighter selection tests the
visible upright avatar rather than only its ground footprint. Coins fly to the
global COINS chip and Quick buy rewards are a global popup, so both work from
any tab. The arena stays mounted behind every tab (dimmed by a translucent
scrim on Squad, Capsules and Upgrades); Battle is a transparent control layer
over it, so the fight remains visible and alive while browsing.

## Money multiplier

Every new **best wave** adds **+6% permanent coin income**:

```
money multiplier = 1 + best_wave * 0.06
```

It is shown in the top HUD and in the run-over summary, and it applies to every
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
fractional and displayed to one decimal when needed; the Squad tab header
shows the current **XP gain %**. The next level costs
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
/ Move to inventory.

When coins are short, the Capsules tab's price line replaces `Next 20` with the
next shortfall — for example `Need 8 more coins for a capsule.` or
`Need 175 more coins for 10 capsules.` — and the matching BUY button tooltip
uses the same wording. `First free` is shown while the free capsule is active.

The **Quick buy** toggle in the Capsules tab skips the ready/reward pages: a
purchase opens immediately, its pulls go to the inventory, and a small
**rewards popup** appears at the bottom-right of the content area on any tab for
a few seconds (sorted best-first). Turn it off for the full reveal. The toggle
reads **Quick buy: On / Off** so its state is visible without hovering.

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

![Capsules tab during a live run: 10 capsules ready](preview_bulk_ready.png)
![10 capsule results, best first, while the run stays live](preview_bulk.png)
![Quick buy rewards popup over the live Capsules tab](preview_quick.png)

## Map, camera & flocking

The party lives on a **2400 × 1600** map. The **Battle** tab renders a 2.5D
camera window that smoothly follows the living group's centroid and clamps at
the map edges, so the flock and the fight travel across the world instead of
circling a fixed arena. The simulation stays on flat XY; the arena view applies
a tilted perspective (tilt 0.62, perspective 0.00018), draws world tiles and
sparse decorative props, and billboards sprites over the ground. The visible
window is sized by `VIEW_WIDTH`/`VIEW_HEIGHT` in `arena_view.gd`; the camera
clamp uses `CAConfig.ARENA`.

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
  nearest coin normally, but a **boost pickup takes priority** over coins;
- **cleanup approach (lowest target priority):** once every ground pickup (coin
  or boost) is gone and the nearest enemy is outside the **110**-unit avoidance
  radius, the shared target becomes that nearest remaining enemy. The fighters
  close the distance; as soon as one enters the avoidance radius, the
  short-range avoidance above takes over and it breaks away again. This lets the
  party hunt down the last enemies instead of wandering while the map is empty.

`FLOCK`, `WORLD` and `CAMERA` in [`scripts/config.gd`](scripts/config.gd) hold
the radii, weights, map size and follow speed. `main.gd` has `_flock()` and
`_update_camera()`; the arena view applies the projection, depth-sorts the
billboards and culls to the visible world cells.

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
Each **party card shows both ability cooldowns** as a Ready/seconds label plus a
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
- **Merge all** (Squad tab header) previews every merge in the chain one at a
  time, each with its own confirmation; it is PREP-only.
- The flock's speed cap is the **average** of the party's move speeds; a
  **cruise floor (60%)** keeps it from stalling when its steering forces cancel.

## Party / inventory

- Party cards show role, race, level, star tier, labelled HP and XP rows and both
  **ability cooldowns** (name + Ready/seconds + progress bar); before level 3 the
  second row reads **Unlocks at Lv 3**. Click a card to select it for stats,
  skills and cooldowns.
- **Clicks select; buttons change the roster.** Click a party card or inventory
  row to inspect it in the detail panel, then use **Add to party** or **Move to
  inventory**. Roster changes are PREP-only; with the party full the Add button
  is disabled and reads **Party full**.
- **Blocked actions say why.** A disabled **Merge** reads **No match** (or
  **Max stars** at tier 3) and a disabled **Add to party** reads **Party full**;
  the matching tooltip gives the full reason. Empty party slots are inert and
  read **Empty slot**.
- The detail panel keeps **Add to party / Move to inventory** buttons and a
  manual **Merge** (with the same confirmation).
- **Merge all** (Squad tab header) previews every matching pair as a confirmation step;
  PREP only.
- **Buying, opening and the 10× bulk open** work in **PREP and RUNNING**;
  mid-run pulls go to the inventory. **Add to party** (capsule result) and the
  inventory **Add to party** action are **PREP-only**, as are Move to inventory
  and manual merge. Those buttons are hidden during a run.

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
  totals appear in the **top-right RUN BOOSTS** panel in the arena. Boosts apply
  for the current run only and are cleared when it ends.

## Run levels, endless progression & retreat

- **START RUN** starts level 1 immediately; there is no mode chooser. Every run
  is endless until a wipe or a retreat order. Clearing a level automatically
  starts the next one after the pickup window, with no prompt or pause.
- A run is split into **levels**. Each level starts with a finite **spawn
  phase** lasting `CAConfig.RUN.waves_per_level` hidden wave lengths (3 × 18 s
  by default). During that phase enemies spawn at the usual scaling rate.
  **Wave numbers are not shown on the HUD** — **BEST** stays in the top HUD,
  while the in-arena run chip shows the current **LEVEL**, **KILLS** and
  **PARTY**. The internal hidden wave count still drives enemy scaling and the
  money multiplier.
- When the spawn phase ends, spawning **stops**. The level stays active until
  **every living enemy is dead**. Once the last enemy is killed, a **5-second
  pickup window** (`CAConfig.RUN.clear_delay`) runs with no enemies and no
  spawns, so the characters can keep roaming and collect coins/boosts. After
  that window the level completes: the next level begins automatically unless a
  retreat is pending.
- **RETREAT** — the red top-HUD command is available for the whole run, on every
  tab. It orders the run to end: no new levels start, but the current level's
  remaining waves still spawn and are fought normally. When that level
  completes, every fielded character goes to the **inventory** with its level,
  XP and star tier; the run ends, enemies/projectiles/pickups clear, run boosts
  and buffs reset, and progression returns to level 1. The Retreat command
  disappears and the phase chip reads **RETREATING** while the order is pending.
  Coins,
  best level, money multiplier, skill tree and unfielded inventory are kept.
- A total wipe still ends the run permanently and loses the fielded party; only
  Retreat is the safe exit.

![Battle tab: retreat ordered — finishing the current level before extraction](preview_retreat.png)

## Death & game over

- **Death is permanent.** A character whose HP reaches zero is removed from the
  party on the spot — no revive, no bench. It does not return to the inventory.
- When the **party becomes empty** (every member has died), the run ends:
  spawning stops, enemies/projectiles/pickups are cleared, and the run-over
  overlay appears. The **unfielded inventory is untouched**.
- **Continue to prep** returns to the base; buy/open capsules, fill a new party
  from the survivors and any new pulls, then **START RUN** starts again at
  level 1 while keeping the money multiplier and skill-tree upgrades.
- The **party limit is 1 + the number of owned Party size upgrades (max 5)**.
  Capsules and the 10× bulk open are usable during a run (new characters go to
  the inventory); adding to the party, bench and manual merge are prep-only.
- If the wipe leaves **no unfielded survivors**, the next prep offers the free
  capsule again only while coins are below 20; if you can afford one, no free
  capsule is granted. If any inventory spares remain, the normal price applies.

![Upgrades tab during a live run: full skill grid](preview_tree.png)
![Battle tab: a run in progress](preview.png)
![Single capsule reveal during a live run](preview_capsule.png)
![Run over](preview_gameover.png)

## Skill tree (coin sink)

The skill tree is a fixed **11 × 11 grid** of **28 upgrade nodes** that is
mostly invisible. Only the **centre** node (**Party size I**, 50 coins) is
available at first. Buying a node permanently **reveals** the nodes on its four
orthogonally adjacent cells, and revealed nodes stay visible forever, so the
  tree is discovered by buying. Empty cells are never drawn. Valid cells one step
  beyond the revealed frontier are drawn as non-interactive `?` cells, and the
  grid area and panel size themselves around what is shown: compact at first,
  growing to the full **550 × 550** grid (panel **842 × 715**) for the complete
  tree. The hint reads `Buy the centre upgrade to reveal its neighbours.` until
the centre is owned, then `Select an upgrade to inspect it.`; both add
`? = not revealed yet.` The layout, effects and costs live in
`CAConfig.SKILL_GRID`; the whole tree costs **9,110 coins**.

Costs rise with depth: level-4 nodes cost **1.5×** and level-5 nodes **2×**
their original price, so the deep nodes stay a goal through the late levels.
The move line is discounted (30 / 60 / 120 / 360 / 960) because it only buys
quality of life. The four race conditionals have individual prices — Orcish
fury 300, Dwarven resilience 250, Elven tempo 150, Human stride 100.

Open the **Upgrades** tab during CAMP or mid-run. Upgrades are permanent for the
session and bought with coins; **Settings → Clear current progress** clears
them.

| Effect line | Grid | Levels | Effect | Costs |
| --- | --- | --- | --- | --- |
| Party size | P1–P4 | 4 | +1 party slot per level (party starts at 1, max 5) | 50 / 120 / 250 / 750 |
| Coin value | C1–C5 | 5 | +10% coin value per level | 40 / 80 / 160 / 480 / 1,280 |
| Move speed | M1–M5 | 5 | +6% party move speed per level | 30 / 60 / 120 / 360 / 960 |
| Attack speed | A1–A5 | 5 | +6% party attack speed per level | 40 / 80 / 160 / 480 / 1,280 |
| Pickup range | K1–K5 | 5 | +15% coin/boost pickup range per level | 30 / 60 / 120 / 360 / 960 |
| Elven tempo | El | 1 | With 3+ elves in the party: +50% attack speed | 150 |
| Orcish fury | Or | 1 | With 3+ orcs in the party: double all damage | 300 |
| Human stride | Hu | 1 | With 3+ humans in the party: +50% move speed | 100 |
| Dwarven resilience | Dw | 1 | With 3+ dwarves in the party: regenerate 2% HP/s | 250 |

Grid layout — cells are `(col, row)`, row 0 at the top, centre at `(5, 5)`:

```
row 0 :  .  .  .  .  . A4 A5  .  .  .  .
row 1 :  .  .  .  .  . A3  .  .  .  .  .
row 2 :  .  .  .  .  . A2  .  .  .  .  .
row 3 :  .  .  .  . P4 A1 Or  .  .  .  .
row 4 :  .  .  .  . P3 P2 El  .  .  .  .
row 5 : K5 K4 K3 K2 K1 P1 C1 C2 C3 C4 C5
row 6 :  .  .  .  . Hu M1 Dw  .  .  .  .
row 7 :  .  .  .  .  . M2  .  .  .  .  .
row 8 :  .  .  .  .  . M3  .  .  .  .  .
row 9 :  .  .  .  .  . M4  .  .  .  .  .
row10 :  .  .  .  .  . M5  .  .  .  .  .
```

`P1`–`P4` party, `A1`–`A5` attack, `C1`–`C5` coin, `M1`–`M5` move, `K1`–`K5`
pickup, `El`/`Or`/`Hu`/`Dw` the four race conditionals; `.` is an empty cell
that is never drawn.

- A node can be **selected** (to read it) even when the order rule locks it or
  you cannot afford it; only the **BUY** button in the detail panel spends
  coins. The detail panel shows the effect, its level (`Lv 3 of 5`), the cost
  and any blocking reason; BUY is disabled while its prerequisite is missing,
  coins are short, or the rosterless guard applies. Once owned, the BUY button
  is replaced by a single **OWNED** status line, and the node label reads
  **OWNED** (or **ACTIVE** for a live conditional) instead of its cost. Node
  labels keep their full effect colour in every state; blocked nodes use an
  amber-tinted border instead of dimmed text.
- **Keyboard focus:** node buttons accept keyboard focus. Opening the tree
  focuses the selected node, and selecting a node restyles the grid in place
  rather than rebuilding it, so focus stays on the node just chosen.
- **Order rule:** a node above **level 1** in an effect line can only be bought
  after the previous level of that same line is owned. A revealed node that is
  still locked can be selected and read, but its detail line and BUY tooltip
  name the missing prerequisite (for example, `party_3` needs Party size Lv 2).
- **Rosterless guard:** when the party and inventory are both empty and there
  is no ready capsule, no pending capsule result, and no free capsule
  available, an upgrade purchase is blocked if it would leave fewer than
  **20 coins** (one capsule price). This keeps a capsule affordable; the detail
  line and BUY tooltip explain the block. A capsule in stock, a pending result
  or an available free capsule bypasses the guard.
- The four **conditional** skills are bought like any other node; they then
  activate only while the party contains at least **3** of that race. Their
  grid label reads **ACTIVE** while the condition is met, and the detail panel
  shows the live state, e.g. `ACTIVE — 3 of 3 orcs fielded` or
  `Not active — 1 of 3 orcs fielded`.
- Conditionals stack with the flat upgrades (e.g. Human stride multiplies the
  Move speed line).
- The tree can be opened **at any time, including mid-run**; purchases apply
  immediately while the run continues behind the tab. Owned nodes are saved
  (see below), and **Settings → Clear current progress** clears them.
- **Tabs, overlays and level transitions never pause the game.** While a run is
  live, the **Upgrades** tab, single capsule result and 10× results show a gold
  **● RUNNING** line and the fight keeps advancing behind them. Only a wipe
  ends the run before the player orders a retreat.
- **Esc**, or clicking outside an overlay, closes the **10× results** and
  **Merge** confirmation. **Esc** also returns from the **Upgrades** tab to
  Battle. The single capsule result and Run Over still need an explicit button
  choice; Esc does nothing there. The close/cancel buttons show the Esc prompt.

## Saving & settings

- Progress **auto-saves to `user://capsule_arena_save.json` every 5 seconds**
  and immediately on key actions: capsule buys/opens/claims, merges, skill-tree
  purchases, party changes, level advances, retreat orders, extraction, game
  over and Continue. On desktop the file is in Godot's user-data folder; the
  **Web build uses the same `user://` path, which Godot persists in the
  browser's IndexedDB** for that site/origin, so progress survives reloads and
  refreshes. Clearing site data clears it.
- If browser storage is blocked (for example private browsing or a blocked
  storage permission), the toast shows **“Browser storage unavailable —
  progress will not persist.”**
- Saved state includes coins (including coins still flying to the counter),
  best level + best wave / money multiplier, capsule purchases and stock, a
  pending capsule result, the free-capsule flag, Quick buy, the **owned
  skill-tree nodes**, every party and inventory character, and an active run:
  level, hidden wave clock, spawn-window countdown, pickup-timer state, time,
  kills, spawn timer, live enemies, ground pickups, run boosts, Rage/Volley
  timers and the pending **retreat order**.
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
  the inventory; unknown skill-tree node ids are ignored and no effect line is
  loaded above its max level. The file carries `format`/`version` fields and a
  migration hook in `CASaveData.migrate()`. The schema is **version 5**: the
  tree is saved as owned node ids in `meta.tree_owned`, the pending retreat
  order lives in `state.retreat_requested`, and older saves migrate their
  per-effect `tree_levels` counts into owned node ids. New saves do not write
  the legacy run-mode/prompt fields; the old prompt flag is kept only to derive
  levels for pre-counter saves. When changing the schema, bump
  `CASaveData.VERSION` and add a migration instead of deleting old progress.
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
  BUY 10 is `base_price × bulk_count`). The **party limit** is `1 + owned
  Party size upgrades`, capped by `MAX_FIELD` (5); `CAConfig.TEAM.max_field`
  is that max.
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
  automatic next-level advance, Retreat order and run-progress reset live in
  `_tick_run()`, `_update_level_clear()`, `_complete_level()`,
  `_advance_to_next_level()`, `_on_retreat_pressed()`, `_finish_retreat()` and
  `_clear_run_progress()`.
- **Skill tree:** `CAConfig.SKILL_EFFECTS` has one entry per effect line
  (`label`, `short` grid label, `desc`, `max_level`), and
  `CAConfig.SKILL_GRID` holds the grid size, the centre cell and every node
  (`effect`, `level`, `cost`, `cell`). To add or move a node, add/edit its
  entry there: `cell` must be a unique grid cell inside `width × height`, and
  each effect's `level`s must run 1..max_level. Every node must also be
  reachable from the centre through orthogonally adjacent node cells. The node
  on the centre cell is the entry node and the only one revealed at first;
  buying any node reveals its four orthogonal neighbours.
  `CAConfig.validate_skill_grid()` checks those rules (including reachability)
  and `CAConfig.nodes_for_effect()` returns an effect's nodes ordered by
  level. `main.gd` has `_tree_level()` / `_party_limit()` / `_tree_*_mult()`
  for the effects, `_tree_node_revealed()` / `_tree_revealed_ids()` for the
  reveal rule, `_tree_buy_block_reason()` for the order, cost and rosterless
  gates, `_refresh_tree()` / `_buy_tree_node()` for the UI, and
  `_sanitize_tree_owned()` for tolerant loading.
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
| [scripts/main.gd](scripts/main.gd) | States, economy, party, XP/levels, star merges and confirmations, endless run levels/retreat, skill tree, bulk capsules, boids, camera, pickups, combat, UI |
| [scripts/config.gd](scripts/config.gd) | **All balance numbers**, capsule drops, skill tree, pickups, world + flock |
| [scripts/fighter.gd](scripts/fighter.gd) | Party character stats, XP, star tier + velocity |
| [scripts/enemy.gd](scripts/enemy.gd) | Enemy data (incl. knockback) |
| [scripts/skill.gd](scripts/skill.gd) | Skill base class |
| [scripts/skills.gd](scripts/skills.gd) | All six skills |
| [scripts/arena_view.gd](scripts/arena_view.gd) | 2.5D projection, ground/props, billboard sprites, coins/boosts, world-to-screen conversion, run-boost panel, clicks |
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

Entries below are a running build log; labels such as “current build” refer to
the build in which that check was made. Earlier UI checks that mention the old
top bar, modal skill tree or flat arena describe previous layouts.

- Headless `godot --headless --path . --quit` loads with no script errors.
- **Endless runs, Retreat and live background (current build):**
  - Headless run checks: START RUN starts immediately with no mode chooser;
    clearing a level auto-advances to the next level; a second Retreat click is
    harmless; Retreat keeps the current level's waves spawning and leaves the run
    RUNNING until that level completes, then extracts the fielded party to the
    inventory, resets to level 1 and returns to CAMP; a wipe still ends the run
    and hides the Retreat button.
  - Windowed 1280×900 input checks: the empty-state hint and a visible upright
    avatar both receive clicks through the transparent Battle page; the scrim on
    Capsules blocks background arena clicks; clicking START RUN starts directly;
    clicking the top-HUD Retreat orders extraction.
  - Background captures show the live arena behind Squad, Capsules and Upgrades
    under a 50% scrim; the phase chip reads **RETREATING** and the Retreat command
    disappears after the order.
  - New saves write version **5** with `state.retreat_requested` and no
    run-mode/prompt fields. A running save reloaded with the order intact; v4
    migration adds a default retreat field.
  - The complete Upgrades grid still fits at 550×550 in an 842×715 panel, and
    README previews were regenerated from the new UI and live backgrounds.
- **Enemy-approach fallback (current build):**
  - Target checks: no pickups anywhere plus a far enemy selects that enemy; a
    nearby enemy blocks the target; a coin or boost item anywhere on the map
    blocks it; the nearest of two far enemies is chosen; no enemies means no
    fallback target.
  - Steering checks: with a one-hero party, a far enemy and a rear wander goal,
    the fighter accelerated toward the enemy; with an enemy inside the avoidance
    radius it still accelerated away. Existing pickup and close-range-avoidance
    behavior was left in place.
- **Tabbed HUD and 2.5D arena (earlier build):**
  - Headless flow checks pass end to end: a new session opens on Battle; the
    empty-state hint click opens Capsules; a free capsule can be bought, opened,
    revealed and added straight to the party; Start Run opens the mode chooser;
    switching tabs during a live run leaves it RUNNING; Quick buy adds straight
    to inventory and its global reward popup stays visible on the Capsules tab;
    Upgrades opens the tree with live state, and Esc returns to Battle; a level
    prompt shown while on Capsules resumes with Keep going; Clear progress
    returns to Battle with empty pages; the phase chip reads **TO THE DEATH**
    for a death run and **RUN ENDED** plus the run-over overlay after a wipe.
  - The tilted projection round-trips forward/inverse clicks with maximum error
    0.000000 on four sample points. Clicking the visible upright avatar selected
    the expected fighter, and clicking the central empty-state hint opened
    Capsules.
  - Windowed 1280×900 captures of all four tabs (and the
    result/bulk/quick/run-over overlays) show no clipped cards. The complete
    11×11 Upgrades grid measured **550×550** in an **842×715** panel. The README
    preview PNGs were regenerated from the new UI.
- **Balance retune (earlier build, headless):**
  - Enemy scaling relaxed in `CAConfig.ENEMIES`: `hp_growth` 1.10 → 1.07,
    `damage_growth` 1.12 → 1.09, `spawn_interval_min` 0.35 → 0.50,
    `spawn_count_every` 7 → 10.
  - Skill tree re-priced from **6,170** to **9,110** coins: level-4 nodes ×1.5
    and level-5 nodes ×2 (party 50/120/250/750; coin and attack
    40/80/160/480/1,280; pickup 30/60/120/360/960), move discounted
    (30/60/120/360/960), conditionals Orcish fury 300, Dwarven resilience 250,
    Elven tempo 150, Human stride 100.
  - Run-to-death probes of the real simulation (fast-forwarded at 1/30 s;
    keys = levels cleared before the wipe, 2–3 seeds): mixed Lv5 party 16, 16
    with no tree and 14, 16 with the flat tree; Lv5 party with 3 orcs 17, 16,
    16 with Orcish fury vs 10, 13 without; Lv8 ★1 3-orc party 17, 16; Lv14 ★2
    with the full tree 17, 16; Lv18 ★3 with the full tree 16, 17, 17; solo
    Lv1 3, 3; duo Lv2 4, 6; trio Lv3 13, 9; 3-elf party 15, 16 with Elven
    tempo vs 14, 15 without; 3-human 13, 15 vs 15, 15; 3-dwarf 17, 16, 17, 16
    vs 15, 11, 16, 15 (4 seeds).
  - Modelled coins for clearing levels 1→N in one run without the coin tree:
    L10 ≈ 3,670, L12 ≈ 6,220, L14 ≈ 9,330, L16 ≈ 13,290 — the 9,110-coin tree
    is affordable around a level-14/15 clear.
  - Known limit after the retune: the wipe is still a spawn-flood wall at
    level 16–17 (wave 48–52). Every competent five-hero party reaches it, and
    starting level/stars/full tree do not move it (Lv5 and Lv18 ★3 both clear
    16–17), so level/star investment buys income, not depth. The next lever is
    bounding the per-spawn count so the wall is set by survival instead of the
    spawn rate.
- **Invisible-grid skill tree (earlier build, headless):**
  - `CAConfig.SKILL_GRID` holds 28 nodes in 9 effect lines, total cost
    **9,110**; `CAConfig.validate_skill_grid()` reports no problems, every
    effect's nodes are contiguous levels 1..max_level, and all 28 nodes are
    orthogonally reachable from the centre. A deliberately disconnected copy
    of the grid is rejected with an `unreachable from the centre` problem.
  - a fresh tree revealed only `party_1`; buying it (10,000 → 9,950 coins)
    revealed `coin_1`, `move_1`, `party_2` and `pickup_1` and raised the party
    limit to 2;
  - buying `party_2` raised the limit to 3 and revealed `attack_1`, `elves`,
    `party_3`; buying `elves` revealed `orcs`; `coin_1` revealed `dwarves` and
    `pickup_1` revealed `humans`;
  - with all four conditionals owned, 3-elf / 3-orc / 3-human / 3-dwarf parties
    made the matching conditional active (attack ×1.5, damage ×2.0, move ×1.5);
    2 of a race left it inactive;
  - buying an owned node, an unrevealed node, an unknown id or an unaffordable
    node changed nothing (the last flashed `Not enough coins.`); exactly enough
    coins bought the node;
  - order rule: `party_1` → `pickup_1` revealed `party_3`, but buying `party_3`
    before `party_2` was refused with `Requires Party size Lv 2 first.` and
    left coins unchanged; the locked node stayed selectable, and its detail
    line and BUY tooltip named the prerequisite. Sequential `party_1` →
    `party_2` → `party_3` → `party_4` purchases were allowed;
  - rosterless guard: after a no-roster wipe at 60 coins, the 50-coin centre
    was blocked with the guard message and coins stayed at 60; buying and
    opening a 20-coin capsule added a character and restored progress. Ready
    stock, a pending result, a fielded character or an inventory spare
    bypassed the guard; leaving exactly 20 coins was allowed;
  - an order-aware loop bought all **28** nodes for **9,110** coins, ended with
    nothing revealed-unowned, a party limit of 5 and every effect at its max
    level;
  - reveal recursion: `pickup_1` revealed exactly `humans`, `party_3`,
    `pickup_2`; `party_2` → `attack_1`, `elves`; `attack_1` → `attack_2`,
    `orcs`, `party_4`; `attack_2` → `attack_3` only; previously revealed nodes
    stayed revealed;
  - save migration: a v3 save with `tree_levels {"party": 2, "coin": 5,
    "orcs": 1}` became version 4 with `tree_owned` = `party_1`, `party_2`,
    `coin_1`–`coin_5`, `orcs` and no `tree_levels`; over-cap and unknown effect
    counts were clamped/ignored; a missing `tree_owned` sanitized to an empty
    tree; `_sanitize_tree_owned()` dropped unknown ids, duplicates and
    non-string entries and kept no effect above its max level;
  - UI smoke (headless + windowed, 1280×900): a fresh open auto-selected the
    centre, built 1 node button plus 4 non-interactive `?` frontier cells,
    measured **162×162** for the grid and **450×316** for the panel; buying the
    centre (1,000 → 950) built 5 node buttons plus 8 ghost cells, grew the grid
    to **270×270**, showed the owned node as `OWNED` with no BUY button, and
    focused the node again; the complete tree measured **594×594** for the grid
    and **882×748** for the panel. Node labels stayed at full effect colour at
    0 coins; BUY disabled at 10 coins for a 40-coin node while node buttons
    stayed enabled; a node selected by keyboard kept focus; `_update_ui`
    refreshed coins, blocked actions and the conditional state live with and
    without a selection; opening the tree and buying during RUNNING kept the
    state RUNNING and never paused the SceneTree.
  - v4 save round-trip restored the owned nodes, party limit, fielded character
    and post-purchase coins; the v3 `tree_levels` migration still grants the
    first N nodes of each effect, so migrated prefixes satisfy the order rule.
- **Arena hint and copy fixes (earlier build, headless):** the empty-prep arena
  hint points to **OPEN** instead of **BUY** when a capsule is in stock; the
  COIN MULT tooltip names the hidden best wave; the reset dialog and
  level-complete copy say **skill-tree upgrades**.
- **Free capsule & flat price (earlier build, headless):** a fresh game started
  at `coins=0` with the entitlement armed and the single price 0; buying
  consumed it (`bought=1`, next price 20, BUY 10 200). At 19 coins it was still
  active; at 20 coins it was inactive and the entitlement was cleared, and
  dropping back to 0 coins did not restore it. With enough coins a paid single
  charged 20 (100 → 80), and both prices stayed 20/200 across repeated single
  and BUY 10 purchases. Wipe/Continue with an empty inventory re-armed it at
  19 coins but not at 20+; an inventory spare blocked it. Coin income that
  reached 21 also cleared it, and loading a save with `free_capsule_ready=true`
  at 20 coins cleared it instead of banking it. Save/load still worked
  (the save schema is now version 4 — see the skill-tree block above).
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
    (Add to party is prep-only);
  - a spawned coin paid **+25** after its flight to the counter and a spawned
    boost added **DMG +10%** to `run_buffs`;
  - a forced wipe dropped the party to 0, set **GAME OVER**, kept the 6
    unfielded inventory characters, and cleared the run boosts; **Continue**
    returned to prep.
- New-systems test:
  - the **party limit** started at **1**; clicking an inventory row selected the
    character, **Add to party** added it, clicking its party card selected it,
    **Move to inventory** returned it, and a second add was refused at cap 1;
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
  - the **skill tree** rendered all 9 rows (the pre-grid list build); purchases
    now work **during a run** and apply immediately.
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
- **XP & star-tier progression (earlier build):**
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
- **Run levels & extraction (earlier build):**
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
- **Coin flight animation (earlier build):**
  - a 2.5-coin pickup left the balance at 10.0 immediately; after 0.16 s it
    was still 10.0, and after 0.33 s it was 12.5 with the flight queue empty;
  - the path started at the pickup, ended at the COINS label centre, and its
    midpoint was **179 units off the straight chord** (an arc, not a lerp);
  - two pending flights (3.5 + 1.25) were banked by the flush path used at run
    end/extraction; an extraction during a pending 5.0 flight banked it
    (coins 21.25 → 26.25).
- **Save/load (earlier build):**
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
- **Web build (rebuilt 2026-12-15, live background + Retreat + enemy approach):**
  - served `docs/` locally and loaded it in headless Edge at a 1280×900 viewport;
    the empty-state flow worked: **OPEN CAPSULES** → **FREE CAPSULE** → **OPEN
    CAPSULE** → **Add to party** → Battle → **START RUN** started directly with
    no mode dialog;
  - switched to Capsules during the run: the arena stayed visible behind the
    scrim, the phase chip read **BATTLE**, and **RETREAT** was available in the
    top HUD; clicking it changed the chip to **RETREATING**;
  - reloaded the page: the running hero and the pending retreat order came back
    (phase **RETREATING**, run HUD still active), confirming IndexedDB-backed
    `user://` persistence of `state.retreat_requested`;
  - no script or asset-load errors were logged (only the headless-WebGL
    ReadPixels performance warning from screenshots).
  - rebuilt again after the enemy-approach flock fallback and the same
    1280×900 Edge flow passed.
- The Web export loads (`index.wasm`/`index.pck` served, Godot boot screen).
