# Slack Water

A single-player sailing game set in the 1998 Anniversary Globe. Kit Aronsen leaves Falmouth alone aboard the 32-foot cutter *Meridian*. Sail a watch at a time, plot the passage on paper, patch what breaks and listen for the other skippers on HF. After Kit’s voyage, Inès Lacombe can cast off nine days behind the fleet aboard *Pétrel*.

## Your first watch

Choose **Cast off** to take the tiller at Falmouth. Two yellow race marks lie off the harbor. Steer past each within 16 metres. The cockpit shows its bearing, range and how fast you are closing. Beyond the marks, the same display shows the passage bearing, speed made good along it and the day’s run.

Drag the view to look around. Drag the tiller or use **A/D** to steer. Open the sail icon to trim the mainsheet while you watch the boat accelerate. Tap the vane icon to hold your current heading, then use **−5° / +5°** to adjust the course. Taking the tiller releases the vane.

| Control | Use |
| --- | --- |
| W / S | Haul in / ease the mainsheet |
| V | Hold the current heading or release the vane |
| Clock, Q or T | Open watch notes and pass time |
| Tab | Choose a boat station |
| 1–6 | Cockpit, deck, chart table, radio, log, bunk |
| C | Study the full passage chart |
| L / Papers | Glance down at the chart or log while sailing |
| Escape | Put down the current instrument or open the pause menu |
| F10 | Open Debug voyage for weather, wind, encounters, events and gear failures |

The clock runs in real time under way. Use **Sail until** to skip to the next watch or **Sail to dawn** to cover a longer stretch on your chosen course. A story event can interrupt either passage. Routine jobs are optional. Take a noon sight for a better fix, inspect a worn fitting before it parts, or listen in when the fleet calls at 18:00. The speed log records the day’s run even when you stay at the helm.

The game saves after actions, periodically under way and when the app goes into the background. **Resume** returns to the saved watch. You can continue sailing if you retire from the race.

## Run or build locally

1. Install Git LFS, clone the repository, and run `git lfs pull`.
2. Open `project.godot` in Godot 4.7.2 and press **F5**, or run `godot --path .`.
3. Run the import, startup and voyage checks with `GODOT_BIN=godot python3 .github/scripts/build.py check`.
4. Use the included macOS, Linux, Windows or Android export preset to build the game. All game media ships locally. The optional fleet voice setting uses an available on-device English voice.

The Blender models and their authoring script, generated raster materials and ElevenLabs recordings are included. The exact art prompts are in [the artwork notes](tools/image_prompts.md). The chart uses public-domain Natural Earth coastlines. Font licenses are under `assets/fonts/`.

## Builds

[Download the latest build](https://github.com/maccam912/sailinggame/releases/latest) for Android (ARM), Linux (x86-64), Windows (x86-64), or macOS (Universal). macOS builds are ad-hoc signed.

Each successful revision introduced by a push to `main` gets its own GitHub release and SHA-256 checksums. Pull requests run the Godot import and startup checks. A manual run on `main` builds the current revision. Published releases are keyed by source commit, so reruns leave an existing release intact.

CI stamps builds as `0.1.<code>`, with an Android version code of `(workflow run number × 1000) + position in push`. The first build of a push is position 1. The Android package ID is `dev.maccam912.sailinggame`. The repository's Actions secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEY_PASSWORD` keep APKs signed with the same key across builds. The signing key uses the alias `sailinggame`.
