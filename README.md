# GARUDA STRIKE: Battle for Sentosa Valley

A 3D third-person war RPG for **Godot 4**, playable on **PC** (keyboard + mouse) and **Android** (full touch controls).

You're a soldier of the Garuda Force, sent to retake Sentosa Valley from the Iron Legion. Capture the village, blow up the radio tower and ammo depot, level up, buy better guns, then take down Colonel Draven and his heavy tank.

Everything is made from scratch with code and scripts, no outside assets: 3D models, PBR textures, sound effects, ambience and music.

![Squad heading to the village](docs/screenshots/02_regu_menuju_desa.jpg)

| | |
|---|---|
| ![Main menu](docs/screenshots/01_menu_utama.jpg) | ![Village battle](docs/screenshots/03_pertempuran_desa.jpg) |
| ![Iron Fortress gate](docs/screenshots/04_benteng_besi.jpg) | ![Phone touch controls](docs/screenshots/11_hp_kontrol_sentuh.jpg) |

> This is a beta. Expect bugs. The in-game text is in Indonesian.

---

## Play on Android

Needs Android 7.0+ and a 64-bit (ARM64) phone.

1. Download `GarudaStrike.apk` from the **Releases** page and open it.
2. If Android blocks it, allow "Install unknown apps" for your browser or file manager.
3. Updates install over the old version without losing your save, as long as the APK is signed with the same key.

**Touch controls**

| Control | Action |
|---|---|
| Left half of screen | Move (push the stick to the top edge to sprint) |
| Right half of screen | Look / aim |
| Big bullet button | Shoot (hold for auto fire) |
| Crosshair button | Aim down sights (tap to toggle) |
| Arrow buttons | Reload, jump, crouch |
| Grenade / heart buttons | Throw grenade / use medkit |
| Tap the weapon panel | Switch weapon |
| Tap the minimap | Open the map |
| Gold button near people or items | Talk / use / pick up (hold if it says HOLD) |

The game autosaves when you leave the app.

### If it's laggy

The game starts on **Low** graphics with a **30 FPS** cap on phones. Both can be raised in Settings, but weaker phones should stay on Low. Also:

- Turn off battery saver mode, it throttles the CPU and GPU.
- Close other apps, and don't play while charging if the phone gets hot.
- Turn on **Show FPS** in Settings if you want to report numbers.

v1.2 cut the work per frame a lot (distance LODs for terrain, trees, rocks and soldiers, simpler phone shaders, cheaper AI and effects). It was measured on a PC with software rendering, not on a real phone, so results will vary.

---

## Play on PC

1. Install **Godot 4** (tested on 4.8).
2. Open Godot, click **Import**, and pick `project.godot`.
3. Press **F5**. The first run imports the textures and sounds, which takes about half a minute.

Pick a quality level in **Settings** (Low to Ultra). Ultra turns on SDFGI global illumination and needs a strong GPU.

| Key | Action |
|---|---|
| W A S D | Move |
| Mouse | Look / aim |
| Left click / Right click | Shoot / aim down sights |
| Shift | Sprint |
| Space | Jump |
| C or Ctrl | Crouch |
| R | Reload |
| 1-5 or mouse wheel | Switch weapon |
| G | Throw grenade |
| Q or H | Use medkit |
| E | Talk / use / pick up |
| V | Swap camera shoulder |
| Tab or I | Character screen |
| M | Map |
| Esc | Pause |

---

## How to play

You start at **Garuda Camp**. Talk to the officer marked **!** to get missions. **?** means a mission is ready to turn in.

**Main missions** (from Major Hendra)
1. **Operation Dawn**: capture Karang Village.
2. **Eyes and Ears**: destroy the radio tower on Eagle Hill. While it stands, the enemy can call reinforcements.
3. **Fire in the Warehouse**: blow up the three ammo piles at the East Depot.
4. **Head of the Snake**: storm the Iron Fortress, destroy the *Giant* tank and take out Colonel Draven.

**Side missions:** collect 5 intel documents (Lt. Sari) and take down 30 Legion soldiers (Sgt. Bayu).

Clearing a zone captures it: the flag changes, you get XP and credits, and friendly troops hold it. Two squad mates fight with you and respawn at camp after a minute. If you die, press Space (or tap the screen on phones) to get pulled back to camp for 10% of your credits.

**RPG stuff**
- Level up to 20. Each level gives a skill point for 5 skills: Vitality, Marksman, Endurance, Logistics and Armor.
- 5 weapons (pistol, assault rifle, shotgun, sniper rifle, rocket launcher), each upgradeable 3 times at Corporal Dewi's shop.
- Medkits, grenades and armor plates. Enemies drop ammo, credits, and sometimes medkits and grenades.
- Difficulty: Easy, Normal, Hard.
- Save from the pause menu. "Continue" loads the last save. Captured zones, destroyed buildings and collected documents are saved too.

**Enemies:** Legion soldiers, heavy gunners, snipers (watch for the scope glint), officers, the colonel, and the tank (only explosives hurt it). They see and hear you, take cover, throw grenades and search where they last saw you.

---

## Project layout

```
project.godot, export_presets.cfg   project and Android export settings
scripts/   game code (world, actors, combat, game logic, UI, autoloads)
shaders/   terrain, water, grass, foliage, sky, screen effects
assets/    textures and audio made by the scripts in tools/
tools/     Python asset generators (needs numpy, scipy, Pillow, soundfile)
```

Handy command line flags (put them after `--`):

| Flag | What it does |
|---|---|
| `--playtest` | Auto-simulates a battle and prints what the AI does |
| `--touch --phone` | Test the phone layout on a PC |
| `--lite` | Force the phone graphics path on a PC |
| `--perftest` | Measure CPU time, draw calls and triangles (run it in a window, not `--headless`) |

Compile check for all scripts: `godot --headless --path . -s res://scripts/debug/check_all.gd`

To build the APK yourself, set up the Android SDK and JDK 17 in **Editor Settings > Export > Android**, then **Project > Export > Android**. See the [Godot docs](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html).

---

## Known limitations

- Not AAA graphics. Everything is generated from code, so it looks like a stylized low-poly game.
- Animations are procedural (no motion capture).
- Never played on a real PC or phone by a person during development. Everything was tested automatically (AI, combat, menus, save/load, touch controls), but real-device performance and game balance are unverified. Balance numbers are in `scripts/game/data.gd`.
- One map, no gamepad support, and dialogue is text only.
