# Requirements and user stories

The requirements come from the original "That Car Just Blinked" 14-day build guide. The user stories below were written up on 10 December 2026 from that guide, to track the final sprint.

## Original MVP

One walkable mall parking lot, six players, six creatures across three rows, one horn button, a short chase, three garage display spots, a collection book, and two horn upgrades. Each creature has a clue that works with the sound off.

## User stories

| ID | Priority | Story | Done when | Status |
| --- | --- | --- | --- | --- |
| US01 | High | As a new player, I want a practice car so I learn the loop quickly. | I can honk, catch it and see it earn coins. | Done |
| US02 | High | As a player, I want to honk at a suspicious car to reveal it. | Range and horn tier are checked by the server; wrong guesses give feedback. | Done |
| US03 | High | As a player, I want to chase and catch a creature. | A catch pays once; a miss lets me try again. | Done (changed to tow hook and reel) |
| US04 | High | As a player, I want each species to have its own visual clue. | Six clues, readable with sound off. | Done |
| US05 | High | As a player, I want a garage that earns coins from my best creatures. | The best three show on stands and pay while I play. | Done |
| US06 | High | As a player, I want to buy louder horns to reach new rows. | Two purchases open Rows B and C. | Done (prices changed) |
| US07 | High | As a returning player, I want my progress saved. | Coins, horn and collection survive a rejoin; bad data cannot overwrite a save. | Done |
| US08 | Medium | As a collector, I want a book of what I have found. | Found and undiscovered species with counts and clues. | Done |
| US09 | Medium | As a phone player, I want large controls that do not cover the screen. | Usable on a small screen. | Done in emulator; real phone not tested |
| US10 | Medium | As a friend, I want to point out a car to others. | A preset ping on a selected car. | Done |
| US11 | Medium | As a server of six players, I want fair shared hunting. | Six garages; one owner per catch. | Partly: tested with two players, not six |
| US12 | Medium | As a player, I want to mute sound and reduce effects. | Both toggles work. | Done |
| US13 | Low | As a player, I want upgrades to spend extra coins on. | Luck, Polish and Shoes upgrades. | Done (added after the guide) |
| US14 | Low | As a player, I want badges, and a game page with icon and thumbnails. | Badges award once; listing art approved. | Postponed |

## Changes from the original plan

| Change | Why |
| --- | --- |
| Catching by touch became a tow hook and reel | Running into a car took little skill; the reel adds timing. |
| Horn prices 90/450 became 150/2,500; garage rates retuned | A simulation showed everything could be bought in about 14 minutes. |
| Coin upgrades and repeat-catch bonuses added | Players needed a reason to keep catching after filling the book. |
| Block cars replaced with Blender models | The block cars did not read as finished. |
| Public release postponed | The game is kept private until real playtests, a phone test and listing art are done. |
| Driving, trading, rebirths, offline earnings, second map left out | The guide listed these as later work. |
