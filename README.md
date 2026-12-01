# Sailing Game

Single-player sailing game starter built with Godot 4.7.2. The main scene is a 3D root with a camera and a placeholder title. It uses Godot's Compatibility renderer.

## Developing locally

1. Install Git LFS and run `git lfs install` before cloning. After cloning, run `git lfs pull` to hydrate any binary assets.
2. Open `project.godot` in Godot 4.7.2 and press **F6** to run an open scene or **F5** to run the project.
3. Put scenes in `scenes/` and game assets under `assets/`. Git LFS tracks the binary media and models listed in `.gitattributes`. Godot scenes, scripts, and UID files stay in Git.

For a headless check with Godot on your PATH:

```sh
GODOT_BIN=godot python3 .github/scripts/build.py check
```

## Builds

[Download the latest build](https://github.com/maccam912/sailinggame/releases/latest) for Android (ARM), Linux (x86-64), Windows (x86-64), or macOS (Universal). macOS builds are ad-hoc signed.

Each successful revision introduced by a push to `main` gets its own GitHub release and SHA-256 checksums. Pull requests run the Godot import and startup checks. A manual run on `main` builds the current revision. Published releases are keyed by source commit, so reruns leave an existing release intact.

CI stamps builds as `0.1.<code>`, with an Android version code of `(workflow run number × 1000) + position in push`. The first build of a push is position 1. The Android package ID is `dev.maccam912.sailinggame`. The repository's Actions secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEY_PASSWORD` keep APKs signed with the same key across builds. The signing key uses the alias `sailinggame`.
