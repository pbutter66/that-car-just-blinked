# Testing summary

Final round run on 10 December 2026 in Roblox Studio (one player, Windows PC).

## 1. Automated tests: 30 of 30 passed

`ServerStorage/Tests/RunTests` checks the real game modules.

| Area | Tests | What is covered |
| --- | --- | --- |
| Honk rules | 9 | No target, out of range, private car, busy car, weak horn, untrained player, wrong guess |
| Catching | 6 | Reward, no double pay, no award without a chase, no stealing a catch, streak cap |
| Economy | 6 | Prices rise, upgrades stop at max, repeat bonus cap, best-three income |
| Tow reel | 5 | Good timing lands, no holding slips, constant holding snaps, practice cannot snap |
| Movement | 2 | Route ends, touch distance |
| Saving | 2 | Snapshot keeps progress and drops invalid upgrades |

The first run had one failure: a test compared decimals exactly (38 against 38.00000000000001). The test was corrected to allow rounding; no game code changed.

## 2. End-to-end workflow (scripted client, fresh player): passed

| Step | Result |
| --- | --- |
| Join and receive horn | Pass |
| Practice car: honk, hook, reel | Pass (caught; garage began earning) |
| Wrong honks on ordinary cars | Pass (4 refused, horn jammed briefly) |
| Public catch in Row A | Pass (+25 coins) |
| Buy the Double Horn | Pass (227 to 80 coins, tier 2) |
| Collection book and shop screens | Pass |
| Progress after stopping and starting again | Pass (coins, horn, income and upgrade kept) |
| Output window | No script errors |

## 3. Invalid input (messages sent straight to the server): 16 of 16 passed

No arguments, unknown action, number as action, skipping a horn tier, negative, text and table tiers, unknown and malformed upgrades, honking nothing or a non-car, hooking with text, pinging a non-car, an unaffordable upgrade, buying the same horn twice, and 60 rapid honks. None changed coins or purchases, and the server logged no errors.

## 4. Earlier testing during development (8 to 10 December)

- Two-player Studio test, three runs: separate garages and shared hunting worked; one fast-join problem found (below).
- Simulated slow 3G connection: led to lag compensation and easier reel timing.
- Phone layout in Studio's device emulator: menu and button sizes adjusted.
- Mouse and keyboard playthrough: found and fixed the camera entering cars, a door beam blocking the view, and a wrong message after reeling.
- Map check for floating parts: none left.

## Bugs fixed in the final sprint

| Bug | Fix |
| --- | --- |
| Camera went inside parked cars | Cars in the way turn see-through |
| "Select a parked car first" after every reel | Releasing REEL no longer counts as a honk |
| Tiles covered the billboard lettering | Tiles removed, sign rebuilt |
| Trees and props floating or gapped | Rebuilt and grounded |
| Buildings standing on roads | Moved |

## Known issues and limitations

- Not tested on a real phone.
- Not tested with six players (two at most).
- No outside playtesters yet, so clue difficulty and reel difficulty are unconfirmed.
- In two-player tests the second player sometimes arrived without a horn (2 of 3 runs). A re-give was added; it has not been proven fixed.
- On a slow connection, touches can register about a second late.
- Opened as a local file, progress is not saved (see README).
- The Output window shows "Asset is not trusted for this place" for one asset ID. No script in the game refers to it and play is unaffected.
