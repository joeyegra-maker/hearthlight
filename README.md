# Hearthlight

A short, cozy 3D game built with **Blender 4.5** and **Godot 4.4**. It has a web build and an Android build for phones and tablets.

**Version 1.5 — the house is now enterable.** The storybook house has gone dark. Find five glowing hearth embers — four around the garden and one inside the house — then climb the porch and light the big hearth lantern before dusk runs out.

![Hearthlight title screen](docs/screens/01_title.png)

![Hearthlight gameplay](docs/screens/02_playing.png)

![Hearthlight victory screen](docs/screens/03_win.png)

![The front door prompt on the porch](docs/screens/05_door_prompt.png)

![The warm main room inside the house](docs/screens/06_interior.png)

![Hearthlight on a phone, inside the house, with touch controls](docs/screens/07_android_inside.png)

## What is new in V1.5

- **A working front door.** Walk up to the door on the porch and open it with `F` (or `Enter`), or with the new `DOOR` button on touch screens. A prompt tells you when you can open or close it.
- **A full interior room.** The house now has a warm main room with a fireplace and a real flickering fire, a plank floor, a rug, a bed, a table with chairs, a bookshelf, hanging lanterns, candles, curtains and windows that look out onto the garden.
- **Walk in and out.** Use the same movement and controls. Walls, the door, the fireplace, the bed, the table, the chairs, the shelf and other furniture stop you. The camera moves indoors to a room view and returns to the garden view when you step outside.
- **The fifth ember is inside**, on the rug near the hearth. The dusk timer, the win flow and the lose flow all work while you are indoors.
- **Version 1.5** on Android: `versionName` 1.5, `versionCode` 15.

## Play now

### Android phone or tablet

Download the latest **Hearthlight.apk** from the [Releases page](https://github.com/joeyegra-maker/hearthlight/releases). Version 1.5 is [release v1.5.0](https://github.com/joeyegra-maker/hearthlight/releases/tag/v1.5.0). It is an arm64 build for Android 5.0 and newer, in landscape.

- Move the APK to your phone, then open it.
- If Android asks, allow **Install unknown apps** for your browser or file manager.
- The APK is signed with a debug key. That is fine for sideloading, but it is not a Play Store build.

Every push to `main` runs the tests and builds a fresh APK in GitHub Actions. Each release (`v*` tag) gets the APK attached by [`.github/workflows/android.yml`](.github/workflows/android.yml).

### Web build

The web build is in `build/web`. Export it, then serve it with the included local server:

```bash
godot --headless --path . --export-release "Web" build/web/index.html
python3 tools/serve_web.py
```

Then open <http://127.0.0.1:3000/>. The server adds the cross-origin headers Godot needs, so use it instead of opening `index.html` directly.

On a desktop, you can also open `project.godot` in **Godot 4.4** and press **F5** to run the game.

## How to play

| Input | Action |
| --- | --- |
| `W A S D` or arrow keys | Move around the garden and inside the house (keyboard) |
| `Space` | Jump |
| `E` | Light the hearth lantern when you are beside it on the porch |
| `F` or `Enter` | Open or close the front door when you are beside it |
| `R` | Restart at any time |
| `Enter` | Start from the title screen, or start again from the end screen |
| Left stick (touch) | Move around the garden and inside the house |
| `JUMP` button (touch) | Jump |
| `LIGHT` button (touch) | Light the hearth lantern when beside it on the porch |
| `DOOR` button (touch) | Open or close the front door when beside it |
| `RESTART` button (touch) | Start a new run |

On a phone or tablet, hold and drag the left stick to move, and tap the round buttons on the right. The game shows those controls on touch screens and keeps the keyboard layout on desktop.

- You have **80 seconds** to find all **five embers** and light the hearth.
- Four embers are in the garden. The **fifth ember is inside the house**, on the rug in front of the hearth. Walk in through the front door to reach it.
- Each ember you collect makes the house glow a little warmer and lights one pip in the top-left corner.
- The hearth lantern will not light until you carry all five embers. If you press `E` or tap `LIGHT` too early, it tells you how many are missing.
- The front door only closes when you are clear of the doorway. If you stand in the opening, the game asks you to step clear first.
- If the timer reaches zero — outside or inside the house — you can try again immediately.
- There is no fail from falling or enemies. It is a short exploration and delivery game.

## What is in the project

```text
blender/
  build_house.py       Script that models the whole house and renders the preview
  house.blend          Editable Blender scene (house model + preview camera/lights)
  house_preview.png    Cycles render of the model
assets/
  models/house.glb     Game-ready house exported from Blender (StorybookHouse + FrontDoor)
  fonts/               Fraunces + Nunito (SIL Open Font License, licences included)
scripts/
  main.gd              Game flow, camera, HUD, menus, door prompt, beacon, particles, UI
  player.gd            Third-person controller and procedural character animation
  world_builder.gd     Garden, pond, well, trees, fence, lights, sky, imported house, front door
  interior_builder.gd  The warm main room inside the house: walls, fire, furniture, lanterns
  ember.gd             Glowing collectible, light pillar and pickup feedback
  sfx.gd               Small synthesised sound effects (no audio files)
  touch_controls.gd    On-screen stick, JUMP, LIGHT, DOOR and RESTART for touch screens
scenes/main.tscn       Main scene (everything is assembled by the scripts)
tests/test_game.gd     Headless smoke test for game flow, house, door and touch controls
tools/serve_web.py     Local web server with the right headers
.github/workflows/android.yml  Builds, tests and attaches the Android APK
docs/screens/          Browser screenshots
build/                 Export output (not committed; the APK lives in Releases)
```

## How the house was made

The house is fully modelled by `blender/build_house.py`. It uses flat-shaded and smooth primitives, bevels and custom gabled wall and roof geometry. Main parts:

- Cream gabled walls on a stone foundation with corner stones and timber framing. The wall block is hollow, so the house has a real room inside.
- Real openings cut through the walls: the front doorway and eight rectangular windows on the front, back and sides.
- Teal shingle roof with raised courses, ridge cap, brass ends and barge boards
- Brick chimney with stone bands and two chimney pots
- Front door with a glowing door window, wreath, brass knob and kick plate. The door leaf is exported as its own object, `FrontDoor`, with its origin on the left hinge so Godot can swing it open. The frame and doormat stay with the house.
- Rectangular windows with shutters, mullions, sills, flower boxes and blooms
- Round gable windows
- Porch deck, steps, posts, brackets, shingled awning and two hanging lanterns
- Shrubs and flower beds around the base

Rebuild the model, GLB and preview render with:

```bash
blender -b --python blender/build_house.py
```

The Blender scene uses **X = width, Y = depth (front is -Y), Z = up**. In Godot this becomes **X = width, Y = up, -Z = front**.

The exported `house.glb` holds two objects: `StorybookHouse` (about 46,800 triangles, 27 materials) and `FrontDoor` (8 materials). Godot loads it at runtime. The house walls, porch deck, porch posts, interior room and all furniture get box colliders from `world_builder.gd` and `interior_builder.gd`, with a real gap at the doorway. The hidden ramp over the porch steps lets the capsule character walk up smoothly.

Inside the house, the room is built in Godot by `interior_builder.gd` to match the outside: cream walls, dark timber beams, teal curtains and blankets, ochre and coral wood, stone hearth, and warm lantern light. The exterior window glass is made clear and warm so it glows from the garden and shows the garden from inside.

## Verification

Headless game-flow test:

```bash
godot --headless --path . -s res://tests/test_game.gd
```

The smoke test has **105 checks**. It covers the title state, starting, timer countdown, movement, jumping, walking up the porch ramp, the front door (prompt, wrong-key hint, opening with `F`, the leaf swinging, the closed door blocking), walking inside, the indoor camera, the timer running indoors, walls blocking, furniture blocking (table/chair and hearth), the indoor ember, walking back out, closing the door, refusing to close the door on the player, the "needs more embers" hint at the beacon, collecting all five embers (including the indoor one), winning, restarting, losing when time runs out both outside and indoors, trying again, and the touch controls (stick movement, JUMP, LIGHT, DOOR and RESTART).

Re-export the web build:

```bash
godot --headless --path . --export-release "Web" build/web/index.html
```

Re-export the Android APK (Godot 4.4.1 with Android export templates, JDK 17, Android SDK Platform 34, Build-Tools 34.0.0 and Platform-Tools):

```bash
mkdir -p .android
keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
  -keystore .android/hearthlight.keystore -storepass android \
  -dname "CN=Hearthlight, O=Hearthlight, C=US" -validity 9999 -deststoretype pkcs12
godot --headless --path . --import
godot --headless --path . --export-release "Android" build/android/Hearthlight.apk
```

Set the Android SDK and Java SDK paths in Godot's editor settings first. The project also enables ETC2/ASTC texture import (`rendering/textures/vram_compression/import_etc2_astc`), which Android export requires.

What was checked on the V1.5 work:

- The headless test passes all 105 checks, including the door, the interior, the indoor ember, losing indoors and the touch `DOOR` button.
- The web build was rebuilt and played in Chromium with keyboard input: the door prompt appeared on the porch, `F` opened the door, walking inside switched to the room camera, and the timer and HUD worked inside.
- In Chromium with touch emulation at 1024 × 640, the touch title showed the `DOOR` row, a real touch drag on the left stick walked to the front door, tapping `DOOR` opened it, and a second stick drag walked into the room (screenshot `docs/screens/07_android_inside.png`).
- Screenshots in `docs/screens/`: exterior with the door prompt (`05_door_prompt.png`), the interior room (`06_interior.png`) and the touch layout inside (`07_android_inside.png`).
- The Android export completes as version 1.5 (version code 15) and `apksigner verify` reports a valid v1/v2/v3 signature.

## Real parts and placeholders

- **Real model:** the house is real Blender geometry with its own materials, saved in `blender/house.blend` and exported as `assets/models/house.glb`. The hinged front door is part of that model.
- **Game world:** the garden and the interior room are real Godot geometry built from shared meshes. The house shell is the imported Blender asset.
- **Characters and props:** the lamplighter, embers, hearth beacon, fire and particles are made from primitive meshes in GDScript rather than separate sculpted assets.
- **Sound:** all effects are short tones generated at runtime in `sfx.gd`. There is no music, voice or recorded audio.

## Known limits

- Keyboard on desktop; touch screens get the on-screen stick and buttons. There is no gamepad or mouse-look.
- The follow camera has a fixed direction. Outside it follows from above and behind; inside it clamps to a fixed room view. It does not orbit freely.
- The door on the porch is the only working door. The back door and the round gable windows are decoration.
- The interior is built inside Godot rather than in the Blender file.
- No save data, settings menu or high-score table. A run is about 30–90 seconds.
- The Android APK is arm64 only, landscape only, and signed with a debug key. It is not on the Play Store.
- The Android build has not been run on a real phone in this workspace; the build, signature, package details and touch-control logic were checked instead.
- The web build was checked in Chromium at desktop size, and the touch layout was checked at a mobile-sized viewport with touch emulation. Mobile browsers were not tested on real phones.
- The 43 MB web export is dominated by the Godot WebAssembly runtime, not by the game assets.

## Credits

- Fonts: [Fraunces](https://fonts.google.com/specimen/Fraunces) and [Nunito](https://fonts.google.com/specimen/Nunito), both under the SIL Open Font License 1.1. Licence texts are in `assets/fonts/`.
- Everything else was made for this project with Blender and Godot.
