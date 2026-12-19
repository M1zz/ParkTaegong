# EgingLab (prototype)

2D prototype for an eging "gear test" game: every egi, rod, reel, and line maps to simulation
parameters, and the differences come through in Core Haptics.

## Run

Open `EgingLab.xcodeproj` and run the `EgingLab` scheme on a real iPhone (haptics do not play in the
simulator). Signing uses team QGAQ3AY3R3, bundle ID `com.leeo.EgingLab`.

The project is generated from `project.yml` with XcodeGen. Source folders are synced and `Assets/` is
copied into the app as a folder, so adding or removing files needs no regeneration; run `xcodegen` only after editing `project.yml`.

## Tests

Headless simulation tests with a scripted angler and a seeded random source (`EgingLabTests`):

```
xcodebuild -project EgingLab.xcodeproj -scheme EgingLab \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Feel: haptics and sound

The game is played by feel. By default the camera stays above the water; "연습 (물속 보기)" turns on
practice mode, where it follows the lure under water.

- `Feel.swift` (pure logic, tested): turns the simulation's state into two continuous vibration
  layers every frame. Weight (dull): rod loading on the cast, the faint life of a sinking line, reel
  ripple, a jerk's heft, a squid's weight, each jet of a hooked squid. Texture (crisp): line hissing
  out on the cast, grit when the squid's arms are close to tearing. A lure on the bottom is a dead
  line: no vibration at all.
- `HapticRecipe` in `GameModel.swift`: the one-shot taps per event (bottom knock, touch tick, bite
  weight, hookset, drag click, reel gear tick).
- No words on the play screen. The rod, the line, the reel (spool and line counter), and the hand tell
  you what is happening. Two round icons at the top: practice view (eye) and tackle (backpack; hold it
  1.5 s for the hidden tuning screen). Time of day and water color will come with the fishing spot.
- The landing is the payoff: the surface erupts, time slows for an instant, the squid swings up under
  the rod tip in front of you (`updateLanding` in `FishingSceneView.swift`), with a slam in the hand,
  its weight kicking on the line, and crashing water. The result card waits 3.2 s for it.
- The phone is the rod: tipping its top back toward you lifts (the line goes heavy, and in a fight the
  squid comes in), tipping it away drops the tip (the line goes slack and you feel nothing).
- Jerking is a flick of the phone (CoreMotion), also used to set the hook; there is no button for it.
- Difficulty: a squid up to about 0.5 kg can be wound straight in; from 0.8 kg winding through its runs
  parts the line within seconds, and the hand turns rough first. Near the shore every one bolts once more.
  One squid at a time comes to the egi.
- Squid tire of an egi with every bite on it (`weariness`) and forget while others are thrown. `EgiTally` keeps each
  egi's hit rate: casts that drew a bite, shown in the tackle sheet and on the result card.
- A squid landed without the practice view ever on since the splash counts as caught by feel (`blind`), gold in the collection.
- Winding is rubbing: put a thumb down anywhere on the sea and move it in any shape (`DragWinder`, 220 points to a turn),
  with a gear tick every sixth of a turn. The reel on the rod in front of the angler
  turns with it, handle, rotor and spool (`HandReel.swift`); under a squid the handle lags the thumb and all but stops while it runs. The drag is
  set on the reel's page in the tackle sheet. To cast, tip the phone back and snap it forward (`CastSnap`), or double-tap the sea.
- `Sound.swift`: sounds made in code, no audio files: the reel's whir as you wind (pitch follows the
  handle, rougher under load), gear ticks, the bail opening and closing, drag clicks, line through the
  guides, cast swish, splash, the landing, sea.
- Hidden tuning screen: hold the tackle (backpack) icon for 1.5 s. Sliders set the strength of each
  signal (saved between launches), and each event can be played with any rod and line sensitivity,
  showing the exact values sent to Core Haptics.

None of this can be felt in the simulator. The numbers are first guesses to be tuned on a real iPhone.

## Squid, lure, and the play scene

The whole screen is one 3D scene. Before the cast you stand on a breakwater with the rod in hand:
sky, moving sea, the lure hanging from the tip. Tip the phone back to load the rod, snap it forward, and the lure flies out
and splashes down (`Phase.flying`; the splash haptic fires on landing). The camera then goes under
with the lure and follows it at real size, seen from the side: squid come in, follow, reach, take it,
and fight. A small 2D cross-section shows where everything is across the whole cast. In blind mode
the camera stays above the water and the map is hidden, as in real fishing. The landing card shows
the caught squid at a size that follows its weight (a 30 cm mantle is about 1 kg); drag to turn it.

The squid and lure are built in code from photos, not loaded from model files:

- `art-source/squid-kit/`: the CC0 "squid kit" this is ported from (photos, measured outlines, and the
  original three.js code, from https://cda-social.github.io/fish/gallery.html). No credit is required.
- `tools/bake_squid.py`: blends the three squid photos (back, belly, side) into the textures in `Assets/`.
- `tools/bake_egi.py`: turns the lure photo into a neutral cloth texture, tinted per lure color in the app.
  Run either again only if the source photos or outlines change.
- `SquidMesh.swift`, `EgiMesh.swift`, `MeshGeometry.swift`: Swift ports of the kit's geometry. No rendering code.
- `Actors.swift`: RealityKit entities for the squid and the lure.
- `FishingSceneView.swift`: the play scene (shore, sea, rod, underwater, camera). It only reads the simulation: squid behavior is drawn from
  `Squid.mode`, `interest`, and `touchCooldown`; nothing visual feeds back into game logic.
- `SquidModelView.swift`: the landing card viewer.
- `Scenery.swift`, `Noise.swift`, `SurfaceTexture.swift`: rocks, tetrapods, seaweed, far islands, and the
  sand, rock, and concrete textures. All made in code; no downloaded art.

Not ported yet: the two long tentacles, the funnel, ink, and the kit's chromatophore skin shader
(the color change is a simple tint for now). The kit also has a golden cuttlefish.

## Files

- `Gear.swift`: gear models and the catalog (all brands are fictional)
- `Species.swift`: the kinds that live here and their habits (where they swim, what draws them, how they fight). The simulation
  only reads these numbers, so a new kind is a new set of habits plus its photos baked by `tools/bake_squid.py <id>`.
- `Simulation.swift`: pure game logic (sinking, squid behavior, bite, fight)
- Pumping: past about half a kilo the reel alone brings in little (`winch`). Raising the phone draws the squid, and
  lowering it leaves `slack` that has to be wound up. Raising into a run wears the line faster than winding into one.
- `EgingLabWatch/`, `WatchLink.swift`, `Shared/WristCrank.swift`: winding with the wrist. The watch counts turns from
  which way the hand is pulled and sends the running total to the phone. It stays awake in an extended runtime session
  of the physical therapy kind, which App Review may question. Debug: `-wind 2` on the watch, `-scene fight -live YES` on the phone.
- `Haptics.swift`: Core Haptics wrapper
- `GameModel.swift`: frame loop, event-to-haptic mapping, motion input
- `GameView.swift`, `GearSheet.swift`: SwiftUI UI (reel crank, tackle sheet, result card)
- 3D files: see "Squid, lure, and the play scene" above
- `HapticLabView.swift`: hidden haptic tuning screen
- `EgingLabTests/SimulationTests.swift`: headless simulation tests

## Status

Builds with Xcode 27 for iOS 17+ with no warnings. Simulation behavior is covered by the tests above.
Haptic intensities are still untuned guesses; tune them on a real iPhone with the hidden screen.
