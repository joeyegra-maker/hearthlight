# Hearthlight

A short, cozy 3D game built with **Blender 4.5** and **Godot 4.4**. It has a web build and an Android build for phones and tablets.

The storybook house has gone dark. Find five glowing hearth embers around the garden, then climb the porch and light the big hearth lantern before dusk runs out.

![Hearthlight title screen](docs/screens/01_title.png)

![Hearthlight gameplay](docs/screens/02_playing.png)

![Hearthlight victory screen](docs/screens/03_win.png)

![Hearthlight on a phone with touch controls](docs/screens/04_android.png)

## Play now

### Android phone or tablet

Download the latest **Hearthlight.apk** from the [Releases page](https://github.com/joeyegra-maker/hearthlight/releases). It is an arm64 build for Android 5.0 and newer, in landscape.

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
| `W A S D` or arrow keys | Move around the garden (keyboard) |
| `Space` | Jump |
| `E` | Light the hearth lantern when you are beside it on the porch |
| `R` | Restart at any time |
| `Enter` | Start from the title screen, or start again from the end screen |
| Left stick (touch) | Move around the garden |
| `JUMP` button (touch) | Jump |
| `LIGHT` button (touch) | Light the hearth lantern when beside it on the porch |
| `RESTART` button (touch) | Start a new run |

On a phone or tablet, hold and drag the left stick to move, and tap the round buttons on the right. The game shows those controls on touch screens and keeps the keyboard layout on desktop.

- You have **80 seconds** to find all **five embers** and light the hearth.
- Each ember you collect makes the house glow a little warmer and lights one pip in the top-left corner.
- The hearth lantern will not light until you carry all five embers. If you press `E` or tap `LIGHT` too early, it tells you how many are missing.
- If the timer reaches zero, you can try again immediately.
- There is no fail from falling or enemies. It is a short exploration and delivery game.

## What is in the project

```text
blender/
  build_house.py       Script that models the whole house and renders the preview
  house.blend          Editable Blender scene (house model + preview camera/lights)
  house_preview.png    Cycles render of the model
assets/
  models/house.glb     Game-ready house exported from Blender
  fonts/               Fraunces + Nunito (SIL Open Font License, licences included)
scripts/
  main.gd              Game flow, camera, HUD, menus, beacon, particles, UI
  player.gd            Third-person controller and procedural character animation
  world_builder.gd     Garden, pond, well, trees, fence, lights, sky, imported house
  ember.gd             Glowing collectible, light pillar and pickup feedback
  sfx.gd               Small synthesised sound effects (no audio files)
  touch_controls.gd    On-screen stick, JUMP, LIGHT and RESTART for touch screens
scenes/main.tscn       Main scene (everything is assembled by the scripts)
tests/test_game.gd     Headless smoke test for game flow and touch controls
tools/serve_web.py     Local web server with the right headers
.github/workflows/android.yml  Builds, tests and attaches the Android APK
docs/screens/          Browser screenshots
build/                 Export output (not committed; the APK lives in Releases)
```

## How the house was made

The house is fully modelled by `blender/build_house.py`. It uses flat-shaded and smooth primitives, bevels and custom gabled wall and roof geometry. Main parts:

- Cream gabled walls on a stone foundation with corner stones and timber framing
- Teal shingle roof with raised courses, ridge cap, brass ends and barge boards
- Brick chimney with stone bands and two chimney pots
- Front and back doors with a glowing door window, wreath, brass knob and kick plate
- Rectangular windows with shutters, mullions, sills, flower boxes and blooms
- Round gable windows
- Porch deck, steps, posts, brackets, shingled awning and two hanging lanterns
- Shrubs and flower beds around the base

Rebuild the model, GLB and preview render with:

```bash
blender -b --python blender/build_house.py
```

The Blender scene uses **X = width, Y = depth (front is -Y), Z = up**. In Godot this becomes **X = width, Y = up, -Z = front**.

The exported `StorybookHouse` mesh has about 50,000 triangles and 28 materials. Godot loads it at runtime from `assets/models/house.glb` and builds a static trimesh collider from the mesh. The hidden ramp over the porch steps is added in `world_builder.gd` so the capsule character walks up smoothly.

## Verification

Headless game-flow test:

```bash
godot --headless --path . -s res://tests/test_game.gd
```

The smoke test covers title state, starting, timer countdown, movement, jumping, walking up the porch ramp, the "needs more embers" hint at the beacon, collecting all five embers, winning, restarting, losing when time runs out, trying again, and the touch controls (stick movement, JUMP, LIGHT and RESTART).

Re-export the web build:

```bash
godot --headless --path . --export-release "Web" build/web/index.html
```

Re-export the Android APK (Godot 4.4.1 with Android export templates, JDK 17, Android SDK Platform 34, Build-Tools 34.0.0 and Platform-Tools):

```bash
mkdir -p .android
keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
  -keystore .android/hearthlight.keystore -storepass android \
  -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
godot --headless --path . --import
godot --headless --path . --export-release "Android" build/android/Hearthlight.apk
```

Set the Android SDK and Java SDK paths in Godot's editor settings first. The project also enables ETC2/ASTC texture import (`rendering/textures/vram_compression/import_etc2_astc`), which Android export requires.

What was checked on the Android work:

- The headless test passes all 66 checks, including the touch controls.
- The export completes and `apksigner verify` reports a valid v1/v2/v3 signature. The APK is `com.joeyegra.hearthlight` version 1.0, arm64-v8a, min SDK 21, target SDK 34.
- In Chromium with touch emulation at 1024 × 640, the touch title screen showed touch instructions, Begin started the run, a real touch drag on the left stick moved the player, and the RESTART button started a fresh run.
- The APK was not installed on a physical Android phone or emulator in this workspace.

## Real parts and placeholders

- **Real model:** the house is real Blender geometry with its own materials, saved in `blender/house.blend` and exported as `assets/models/house.glb`.
- **Game world:** all environment pieces are real Godot geometry built from shared meshes. The house is the imported Blender asset.
- **Characters and props:** the lamplighter, embers, hearth beacon and particles are made from primitive meshes in GDScript rather than separate sculpted assets.
- **Sound:** all effects are short tones generated at runtime in `sfx.gd`. There is no music, voice or recorded audio.

## Known limits

- Keyboard on desktop; touch screens get the on-screen stick and buttons. There is no gamepad or mouse-look.
- The follow camera has a fixed direction; it follows smoothly but does not orbit freely.
- No save data, settings menu or high-score table. A run is about 30–90 seconds.
- The Android APK is arm64 only, landscape only, and signed with a debug key. It is not on the Play Store.
- The Android build has not been run on a real phone in this workspace; the build, signature, package details and touch-control logic were checked instead.
- The web build was checked in Chromium at desktop size, and the touch layout was checked at a mobile-sized viewport with touch emulation. Mobile browsers were not tested on real phones.
- The 42 MB web export is dominated by the Godot WebAssembly runtime, not by the game assets.

## Credits

- Fonts: [Fraunces](https://fonts.google.com/specimen/Fraunces) and [Nunito](https://fonts.google.com/specimen/Nunito), both under the SIL Open Font License 1.1. Licence texts are in `assets/fonts/`.
- Everything else was made for this project with Blender and Godot.
