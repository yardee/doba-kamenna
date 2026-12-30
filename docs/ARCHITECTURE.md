# Doba kamenná – architektura a rozhraní modulů

Godot 4.8, GDScript, Forward+. Vše (modely, terén, zvuky) vzniká procedurálně v kódu, žádné stažené assety.
Hráč přežívá v pravěku: jeskyně s ohništěm, vedle řeka, tlupa ovládaná počítačem, zvěř a šelmy.
Oblouk hry: pozdní léto → podzim → zima (dny 7–14) → jaro = vítězství, dá se hrát dál. Smrt je konec.
Veškerý text pro hráče je česky s diakritikou. Nic modernějšího než doba kamenná (žádný kov, látka, provaz jen lýkový).

## Pravidla kódu
- Žádné `class_name`; skripty se odkazují přes `preload("res://...")`. Autoload je jen `Game`.
- Statické typy, kde to jde. Komentáře jen u toho, co není z kódu zřejmé, anglicky. Žádné popisné komentáře.
- Reference na systémy jen přes `Game.*` a vždy s kontrolou `if Game.fire:` apod.
- Uzly se staví v `_ready()` z kódu. Hlavní skripty systémů jsou `extends Node3D` (audio Node, hud CanvasLayer, player CharacterBody3D).
- Jednotky: metry, sekundy, °C. Postavy i zvířata hledí směrem **-Z** (Godot forward), počátek je mezi chodidly.
- Kolize: vrstva 1 = terén, skály, kmeny; vrstva 2 = hráč, lidé, zvířata. Postavy mají mask 1|2.
- Skupiny: `player`, `tribe`, `animals`, `interactable`, `resource`, `fish`.

## Jádro (hotové, neměnit): scripts/core/
`items.gd`, `inventory.gd`, `crafting.gd`, `vitals.gd`, `game.gd`. Přečti si je, jsou krátké.

## Společné „duck“ rozhraní
**Damageable** (hráč, tribesman, animal): `take_damage(amount: float, from: Node3D) -> void`, `is_dead() -> bool`.
**Interactable** (skupina `interactable`): `get_prompt(player) -> String` (prázdný = teď nejde), `interact(player) -> void`,
`hold_time(player) -> float` (0 = hned, jinak se drží E), `interact_radius() -> float` (vzdálenost od global_position).
**Ukládání**: `save_data() -> Dictionary`, `load_data(d: Dictionary)`; jen typy bezpečné pro JSON (vektor = pole čísel). Čísla se z JSON vrací jako float.

## Svět: scripts/world/
`world.gd` – konstanty `FIRE_POS`, `STASH_POS`, `PLAYER_SPAWN`, `CAVE_ENTRANCE` (Vector3), `HALF_SIZE := 150.0`, `WATER_Y := 0.0`, a:
- `height_at(x: float, z: float) -> float` výška podlahy/terénu, `ground_point(x, z) -> Vector3`
- `is_water(x, z) -> bool` (terén pod hladinou), `water_depth(x, z) -> float`
- `is_in_cave(pos: Vector3) -> bool`
- `find_path(from: Vector3, to: Vector3) -> PackedVector3Array` (AStarGrid2D nad mřížkou 2 m; vyhne se strmým svahům, hluboké vodě, kmenům a skalám; projde vchodem jeskyně; z nedostupného cíle vezme nejbližší dostupný bod; prázdné = nejde). Musí být levné.
- `nearest_resource(kind: String, pos: Vector3, max_dist: float, who: Node = null) -> Node3D` nevytěžený a nezabraný někým jiným než `who`, jinak null
- `nearest_shore(pos: Vector3) -> Vector3` místo na souši u vody; `random_river_point() -> Vector3` bod v hloubce ≥ 0.8 m
- `random_land_point(center: Vector3, rmin: float, rmax: float) -> Vector3` schůdný, mimo vodu a jeskyni
- `save_data/load_data` (stav surovin a jámy)
- `pits` (`pits.gd`): `refusal(c: Vector2i) -> String` proč tu kopat nejde, `start(c) -> pit`, `at(pos, r)`, `holding(pos)` jáma, ve které tělo stojí, `breaking(pos)` zakrytá jáma, která se pod tělem propadne

`pit.gd` – jedna jáma: `work(seconds)`, `set_stakes`, `set_cover`, `collapse()`, `occupant`. Terén vynechá čtverec 8×8 m (`gen.holes`) a jáma ho nahradí vlastní sítí s kolizí. `height_at` ji zná, `gen.height_at` a `gen.surface_at` vracejí zem bez ní.
Odkrytá jáma je v mřížce překážka (bit 2). Zakrytá má bit 8: kdo jde rovně, přes ni přejde, cesty ji obejdou. Kolizní vrstva 3 (hodnota 4) je plot jen pro tlupu.
Zvíře v jámě má stav `trapped`; ven ho pustí jen `animal._leave_pit()`. Kořist z jámy se počítá hráči.

Mapa: jeskyně je v kopci na severu (−Z), vchod ústí na jih (+Z). Ohniště uprostřed jeskyně, zásoby (`STASH_POS`) u stěny. Uvnitř aspoň 9×11 m, strop aspoň 3.5 m, kvůli kameře ze třetí osoby. Řeka teče pár desítek metrů od vchodu, brod je mělký. Les, louka, skály s pazourkem, rákos u vody, okraj světa uzavírají hory.

`resource_node.gd` – jedna surovina, skupiny `resource` a `interactable`: `var kind` ∈ `tree, deadwood, rock, flint, bush, reed`;
`is_depleted() -> bool`; `var claimed_by: Node`; `harvest(tool_id: String) -> Dictionary` jeden úder/sběr, vrací získané předměty `{id: n}` (prázdné, když nástroj nestačí nebo zatím nic neupadlo); `needs_tool() -> String`; `interact` = hráč bere rukou (tree bez sekery jen řekne, co chybí).
Výnosy: tree (sekera, ~5 úderů) drevo 3 + klacek 2 + vlakno 1, strom padne; deadwood klacek 1–2; rock kamen 1–2; flint pazourek 1–2; bush bobule 4–6 (v zimě nic); reed vlakno 2–3. Vše časem doroste (0.8–2 dny).

`sky.gd` – slunce, měsíc, hvězdy, mlha, WorldEnvironment podle `Game.hour`/`Game.winter()`, sníh (částice kolem kamery) a zasněžení terénu přes globální shader parametr/materiál světa (`Game.world.set_snow(amount: float)`).

## Modely: scripts/models/
`humanoid.gd` (Node3D) – `setup(look: Dictionary)` klíče `skin, hair, fur: Color`, `beard: bool`, `female: bool`, `height: float`;
`set_motion(speed: float, on_floor: bool)`; `set_swimming(on: bool)`; `play(action: String)` ∈ `attack, throw, gather, chop, eat, drink, hurt, warm, sleep, die`, nesmyčkové samy skončí, `warm`/`sleep` drží do `stop_action()`; `hold(item_id: String)` ukáže nástroj v pravé ruce ("" = nic), pochodeň hoří a svítí; `set_cloak(on: bool)`; `signal action_hit` v okamžiku zásahu/odhodu.
`animal_model.gd` (Node3D) – `setup(species: String)` ∈ `zajic, jelen, divocak, vlk, medved, lev, mamut`; `set_motion(speed: float)`; `play(action)` ∈ `attack, hurt, die, eat, alert`; `signal action_hit`.
`tool_model.gd` – `static func build(item_id: String) -> Node3D`, model předmětu (klin, sekera, ostep, harpuna, pochoden, i suroviny); násada podél +Y, hrot nahoře, úchop v počátku.

## Zvířata: scripts/animals/
`animal_manager.gd` – spawn a despawn mimo dohled, četnosti podle dne/noci/zimy; `spawn(species: String, pos: Vector3) -> Node3D`; `nearest(pos, max_dist, filter: Array[String] = []) -> Node3D` živé zvíře; `save_data/load_data`.
`animal.gd` (CharacterBody3D, skupina `animals`) – `species`, damageable, stavy klid/pastva/útěk/varování/útok/v jámě; po smrti zůstane mršina jako `interactable`: s `klin` se stáhne (drží se E 2.5 s), dá maso, kůži, kosti. `is_carcass() -> bool`, `butcher() -> Dictionary` (jednou).
`fish.gd` (skupina `fish`) – plave v řece, plaší se; `catch_fish() -> bool`.
Zajíc a jelen utíkají, divočák se brání, vlci chodí ve smečce hlavně v noci, medvěd hájí území, lev loví, mamut je klidný, dokud ho někdo nezraní. Hoří-li oheň, šelmy nejdou blíž než ~12 m; k držiteli hořící pochodně váhají. Když oheň nehoří, vlci mohou v noci do jeskyně.

## Hráč: scripts/player/
`player.gd` (CharacterBody3D, skupina `player`) – `inventory` (Inventory 30 kg), `vitals` (Vitals), `equipped: String`, `look_target() -> Object`, `current_prompt: String`, `hold_progress: float` 0..1, `equip(id)`, `eat(id)`, `drop(id, n)`, `is_torch_lit() -> bool`, damageable, `save_data/load_data`, `signal damaged(amount)`.
Vlastní kamera ze třetí osoby (SpringArm3D, v jeskyni se zkrátí), světlo ani HUD neřeší.
Ovládání přes `physical_keycode` (česká klávesnice!): WASD, myš, Shift běh, mezerník skok, E použít/držet, levé tlačítko útok/použití nástroje, pravé míření a levé pak hod oštěpem, 1–6 výběr nástroje, Tab batoh a výroba (HUD), Q sníst nejlepší jídlo, Esc pauza (HUD).
`projectile.gd` – hozený oštěp/harpuna, zapíchne se a jde sebrat.

## Tlupa: scripts/tribe/
`tribe.gd` – `members: Array`, `alive_count() -> int`, `save_data/load_data`. Čtyři lidé: Bor, Ura, Tama, Kel.
`tribesman.gd` (CharacterBody3D, skupiny `tribe`, `interactable`) – `display_name`, `vitals`, `job: String`, `set_job(job)`, `const JOBS` = `{id: česky}`: `drevo, kamen, sber, lov, ryby, ohen, nasleduj, odpocinek`; `status_text() -> String`; damageable. `interact` volá `Game.hud.open_tribesman(self)`.
Suroviny nosí do `Game.stash`, jí z ní, přikládají, v noci a v mrazu jdou k ohni, před šelmami utíkají nebo je brání.

## Oheň: scripts/fire/fire.gd (interactable)
`fuel: float` (sekundy hoření, max 600, start 240), `is_lit() -> bool`, `add_fuel(item_id: String) -> bool` (jen přidá, předmět odebírá volající; hodnota `fuel` v Items), `ignite() -> void`, `extinguish()`, `heat_at(pos: Vector3) -> float` (u ohně ~26, do 9 m k nule, 0 když nehoří), `cook(item_id: String) -> String` (výsledné id nebo ""), `signal went_out`, `signal lit`, `save_data/load_data`. `interact` volá `Game.hud.open_fire(self)`; když je vyhaslý, rozdělá se třením: klacek 1 + vlakno 2 a držení E 6 s.
V zimě spotřebuje víc.

## Zvuk: scripts/audio/audio.gd
Syntéza do AudioStreamWAV: `play(name: String, pos = null, volume_db := 0.0)`; jména `chop, tree_fall, stone, pickup, craft, hit, hurt, growl, howl, roar, trumpet, splash, eat, drink, step, whoosh, fire_out, ignite, ui, death`. Plynulé smyčky: praskání ohně, řeka, vítr, ptáci ve dne, cvrčci v noci, jemné bubny v nebezpečí. Neznámé jméno nesmí spadnout.

## UI: scripts/ui/hud.gd (CanvasLayer, process_mode ALWAYS)
`open_tribesman(t)`, `open_fire(f)`, `open_inventory()`, `open_stash()`, `close_menus()`, `is_menu_open() -> bool`. Úvodní obrazovka, HUD, batoh a výroba, zásoby, nabídka ohně, práce pro lidi, pauza, smrt, vítězství. Menu přepíná `Game.set_state("menu"/"playing")` a zachycení myši. Interaktivní uzel zásob na `STASH_POS` tvoří svět a volá `Game.hud.open_stash()`.
Hra začíná `Game.new_game()`, pokračuje `Game.continue_game()`. Spánek je v nabídce ohně: `Game.time_scale` se zrychlí do rána, probudí nebezpečí, zranění či vyhasnutí; probuzení uloží hru.

## Doplňky k rozhraní
- `player.hotbar` má vždy 6 míst v pořadí klin, sekera, ostep, harpuna, pochoden, hul; chybějící nástroj je "".
- Interaktivní uzel může mít `prompt_key(player) -> String`: "E", "mouse" nebo "".
- Každý nástroj si drží vlastní opotřebení; opotřebené kusy se přesouvají přes `Inventory.take()` a `mark()`.
- Tráva je po buňkách s vlastními hranicemi; rostliny u kamery mizí přes `shaders/fade.gdshaderinc`.
- Kvalitu obrazu (FSR) řídí `scripts/ui/video.gd`.
- Automatická pauza při ztrátě okna je vypnutá, když příkazová řádka obsahuje `tests/`.
