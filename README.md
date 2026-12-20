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
  you what is happening. Between casts the top holds the place and hour (opens today's sea),
  practice view (eye), collection and tackle (backpack; hold it 1.5 s for the hidden tuning screen). With the lure out only
  the eye stays. Lines of advice come up only until five squid have been landed.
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
- `EgiPaint.swift`: paints each lure's cloth in code from its colors and pattern (back, belly, tape, weave, eye, feather). No photo is
  used for a lure in the app; only the kit's measured outline (`Assets/egi.json`) is. Run `tools/bake_squid.py` again only if the squid photos change.
- `SquidMesh.swift`, `EgiMesh.swift`, `MeshGeometry.swift`: Swift ports of the kit's geometry. No rendering code.
- `Actors.swift`: RealityKit entities for the squid and the lure.
- `FishingSceneView.swift`: the play scene (shore, sea, rod, underwater, camera). It only reads the simulation: squid behavior is drawn from
  `Squid.mode`, `interest`, and `touchCooldown`; nothing visual feeds back into game logic.
- `SquidModelView.swift`: the landing card viewer.
- `Waterfront.swift`, `Vessel.swift`: the fishing village and the boats across the water, their painted textures,
  lamps, and reflections. Meshes are merged by material (`Kit`) to hold 60 fps on a phone; check on a device after adding to them.
- `Scenery.swift`, `Noise.swift`, `SurfaceTexture.swift`: rocks, tetrapods, seaweed, far islands, and the
  sand, rock, and concrete textures. All made in code; no downloaded art.

Not ported yet: the two long tentacles, the funnel, ink, and the kit's chromatophore skin shader
(the color change is a simple tint for now).

## Files

- `Gear.swift`: gear models and the catalog. Names are made up in Korean and translated; never use a real product, brand or boat name; search before adding one
- `WareView.swift`: one piece of gear up close, from the shop, the tackle box or the trip screen: its model, its strengths next to what is in use, who would bite
- `Species.swift`: the kinds that live here and their habits (where they swim, what draws them, how they fight). The simulation
  only reads these numbers, so a new kind is a new set of habits plus its photos baked by `tools/bake_squid.py <id>`
  and `tools/make_catch_picture.py <id>`. The octopus, swordtip and flying squid are stretched and recolored from the kit's two
  by `tools/make_kin.py` (`art-source/kin/`). Adding to the kit's CC0 photos, they need no credit either.
- `Simulation.swift`: pure game logic (sinking, squid behavior, bite, fight)
- `FishActor.swift`: fish as solids, from the outline and picture `tools/make_fish.py <id>` draws in code. `SeaActor` is what squid and fish share.
- `Individual.swift`: sex, length, build and color of one animal, all worked out from its exact weight and the day. Nothing more is saved, so never change its numbers: it would change what people have caught
- `LureModel.swift`: worms, metal jigs, minnows and tairabas, all made in code. `Habits.takes` says which lures are food to a kind; others are not even looked at
- `Sea.swift`: the five places (breakwater and harbor free; rocks, boat and offshore for a `fare` paid on each trip, good for the day) with their depth, reach and animals, and the sea of a given day:
  water color, tide, current and how far out the squid have gathered (`school`). High water and dusk bring them in, low
  water sends them to the deep. Most squid are within a few meters of the school, so a short cast pays only when they are in;
  after each one landed the school moves on. The scene shows it as a line of foam with small fish leaping.
- `SeaSheet.swift`: the trip: place and hour, roughly which kinds are where (`GroundsMap.swift`), the rig for the one wanted, and the
  day's weather, wind, waves, color, current and depth. Every line of advice there has to stay true of the simulation.
- `Contest.swift`: the monthly contest on Game Center (five heaviest squid, in grams), shown at the head of the collection. It needs a
  recurring leaderboard `com.leeo.EgingLab.month` in App Store Connect: 30 days from 1 January 2027 (KST), three decimals so grams read as kg, high to low, best score
- `tools/icon/`: draws the app icon from the game's own lure (`main.swift` renders it with Mac Catalyst, `compose.py` puts it on the sea)
- `Refusal` (`Simulation.swift`, `Tackle.swift`): an egi too big, too small or unseen, or a thick line in clear daylight, is looked at and
  never taken. What everyone starts with must always hold a rig that is taken,
  but for the few fish whose kind of lure is only in the shop (`RefusalTests`)
- `Market.swift`, `MarketSheet.swift`: the day's price for each kind, selling from the catch log, and the shop. A sold squid stays in
  the log. Tackle with a `price` is the shop's; the rest everyone has from the start, and none of it may move into the shop.
  A snag or a broken line takes the lure (`stock`); rod, reel and line wear with each fight (`health`) and are mended for money. Worn out they
  still fish, and `GearCatalog.endless` never runs out, so nobody is ever stuck.
  The money is only the game's own: it has nothing to do with the tip jar.
- `Dangle.swift`: the lure swinging under the rod tip as the phone is moved sideways, before a cast.
- `Tackle.swift`: picks the rig for a kind by `EgingSimulation.worth`, the same numbers it bites by.
- `Rain.swift`: rain before the eyes, and lightning. The sky behind cloud is made in `FishingSceneView.clouded`, fog and the rings of the
  drops in `buildWeather`; `GameModel.blow` drives the wind's sound, the lure in the wind and the thunder. Each hour of a day has its own
  weather. `-days 3` shows the sea three days on, `-sky fog` (fair, overcast, fog, rain, storm) puts that weather over it.
- `Brag.swift`: the picture of a catch to send to friends, and the screen asking for support once it was sent.
- The bail: it is open after a cast, and a tap opens it again if that is turned on in the tackle box (off at first). Line runs free, so the egi drops 1.4 times as fast and straight
  down but the hand feels half as much; shut, it falls slowly in an arc. Winding or a jerk shuts it. It stays shut in a fight.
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
