# That Car Just Blinked

A Roblox collecting game. Some of the parked cars in a mall lot are secretly creatures. Watch for the one that twitches, honk at it, hook it, reel it in, and show it off in your garage.

Solo semester project (Phase 3).

## What you need

- Windows or macOS with [Roblox Studio](https://create.roblox.com/) (free) and a Roblox account.
- An internet connection (Roblox downloads the car meshes, images and sounds).
- No API keys, passwords or environment variables.

## Run it

1. Unzip the project.
2. Open `game/ThatCarJustBlinked.rbxl` in Roblox Studio.
3. Press **Play** (F5).

Saving: from a local file, Studio cannot reach Roblox's data store, so the game uses a temporary profile that is not saved. This is expected. In a published experience with *Game Settings > Security > Enable Studio Access to API Services* on, progress saves.

## How to play

1. You arrive outside your garage with a horn. The practice car in front of you wags its wiper.
2. Select it and press **HONK**. It comes alive and bolts.
3. Chase it. When you are close, press **HOOK**.
4. Hold **REEL**. Let go when the engine revs, or the cable snaps.
5. Caught creatures earn coins from your garage. Spend them on louder horns and upgrades.
6. Watch carefully in the public rows: honking an ordinary car jams your horn.

| Action | Mouse and keyboard | Touch | Gamepad |
| --- | --- | --- | --- |
| Move / jump | WASD / Space | Thumbstick / jump button | Left stick / A |
| Select a car | Point and click | Tap | Aim the camera, X |
| Honk, hook, reel | H or the on-screen button | On-screen button | Y or R2 |
| Close a menu | Esc | CLOSE | CLOSE |

| Row | Creatures | Clue | Horn needed |
| --- | --- | --- | --- |
| A | Wagback, Sneaker Sedan | Wiper wags; a tyre taps | Pocket (free) |
| B | Yawn Van, Cone Crab | Shutter yawns; roof cones pinch | Double (150) |
| C | Stretch Limo, Busipede | Middle stretches; stop sign folds | Depot (2,500) |

## Project layout

| Path | Contents |
| --- | --- |
| `game/` | The Roblox place file (the application) |
| `src/` | A readable copy of every script, in the same folders as in Studio |
| `docs/` | Requirements and user stories, sprint board, testing summary, screenshots |

The place file is what runs. `src/` is exported from it for reading and review. Inside the place, `ServerStorage/Backups` holds the snapshots taken before large changes; they do not run and are not copied to `src/`.

### Main scripts

| Script | Job |
| --- | --- |
| `ServerScriptService/CarHunt/HuntServer` | The server: honks, chases, catches, shop, saving. Owns all coins. |
| `.../HuntServer/HuntRules` | Game rules with no side effects (tested) |
| `.../HuntServer/ChaseBrain`, `LotDirector` | How creatures run, and which cars are alive |
| `.../HuntServer/ProfileStore` | Versioned, validated player saves with session locking |
| `ReplicatedStorage/CarHunt/Shared` | Tuning (`BlinkConfig`), species and prices (`FieldGuide`), tow reel (`TowReel`) |
| `ReplicatedStorage/CarHunt/Client` | HUD, menus and effects |
| `StarterPlayer/StarterPlayerScripts/HuntClient` | Input and screen updates |
| `ServerStorage/Tests/RunTests` | Automated tests |

## Run the tests

In Studio (not playing), open **View > Command Bar** and run:

```lua
print(require(game.ServerStorage.Tests.RunTests:Clone())())
```

Expected last line: `TOTAL: 30 passed, 0 failed`.

## Developer switches (Workspace attributes)

- `StudioNewPlayer`: play as a brand-new player without reading or writing a save.
- `ShowMetrics`: print gameplay timing messages to the Output window.

Both are off in the submitted build.

## Tools and credits

Roblox Studio and Luau; Blender (car models, built by Python scripts); Google Gemini "Nano Banana" (2D images); Claude, an AI assistant (help with code, models, testing and documents). Sounds are from Roblox's licensed audio library.
