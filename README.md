# Doba kamenná

3D hra o přežití v pravěku. Domovem je jeskyně s ohništěm, vedle teče řeka a kolem je les plný zvěře i šelem.
Sbíráš suroviny, vyrábíš nástroje, lovíš, chytáš ryby a staráš se o oheň. Pomáhá ti čtyřčlenná tlupa.
Sedmý den přijde zima. Kdo se dočká jara, vyhrál a může hrát dál. Smrt je konečná.

## Spuštění

Potřebuješ [Godot 4.8](https://godotengine.org).

```bash
godot --path .
```

První spuštění na novém počítači vyžaduje jednou `godot --headless --path . --import`.

## Ovládání

| Klávesa | Co dělá |
|---|---|
| W A S D, myš | chůze a rozhlížení |
| Shift, mezerník | běh, skok |
| E | sebrat, použít, mluvit (někdy držet) |
| Levé tlačítko | úder, použití nástroje |
| Pravé tlačítko + levé | míření a hod oštěpem nebo harpunou |
| 1–6 | klín, sekera, oštěp, harpuna, pochodeň, kopací hůl |
| Q | sníst nejlepší jídlo |
| Tab | vak a výroba |
| Esc | zavřít nabídku, pauza |

## Rady do začátku

- Sežeň klacky, pazourek a lýko, vyrob pěstní klín a oštěp.
- Dej každému z tlupy práci. Se sekerou v zásobách nosí i dřevo ze stromů.
- Oheň drží šelmy dál. Když v noci vyhasne, můžou přijít vlci.
- Medvěda, lva a mamuta nech být, dokud nejsi připravený.
- Na mamuta si připrav jámu, postup je níž.
- Na zimu potřebuješ plášť, dřevo a pečené jídlo.
- Spí se u ohně a po probuzení se hra uloží.

## Jak na mamuta

1. Vyrob kopací hůl (2 klacky a lýko) a na rovné louce s ní vykopej jámu. Má osm vrstev, každou odkopeš podržením E. Kdo z tlupy má práci „za mnou“, pomůže.
2. Na dno zaraž kůly (6 klacků) a jámu zakryj větvemi (8 klacků).
3. Zraň mamuta oštěpem a stůj tak, aby jáma byla mezi vámi. Sám ji obejdi, jinak se propadneš na kůly.
4. Pád ho těžce zraní a uvězní asi na dvě minuty. Dobij ho oštěpy z boku nebo z dálky, na toho, kdo stojí před ním, se ohání. Tlupa s oštěpy pomůže, pokud poblízku nezuří druhý mamut.

Do zakryté jámy může spadnout i jiná zvěř, jen zajíc je moc lehký.

## Vývoj

Architektura je v [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Testy například:

```bash
godot --headless --path . -s tests/test_core.gd
godot --headless --fixed-fps 60 --path . res://tests/test_player.tscn
godot --headless --fixed-fps 60 --path . -s tests/test_pit.gd
godot --headless --fixed-fps 60 --path . -s tests/test_playthrough.gd -- strategy=competent seed=1
```

Testy pracují s uloženou hrou. Pusť je s jiným `HOME`, ať o svoji nepřijdeš.
