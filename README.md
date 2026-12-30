# SHOHIN.CARS — Babylon.js Desert Rally

SHOHIN.CARS is a mobile-first browser 3D rally game built on **Babylon.js**. The active game and GitHub Pages deployment use Babylon.js only; the old Godot starter is no longer part of the build or deployment pipeline.

## Run the game

Open the published GitHub Pages site:

https://shohintajikistan.github.io/SHOHIN.CARS/

The game loads Babylon.js from its official public CDN. No API key, account, paid service, or local installation is required. An internet connection is required to load the engine.

## Controls

- Touch: hold left/right, GAS, BRAKE, and NITRO.
- Keyboard: WASD or arrow keys; Space activates nitro.
- Camera: third-person chase camera; drag on the canvas to look around.

## Current prototype

- Babylon.js WebGL 3D scene with mobile-friendly rendering.
- Desert ground, road segments, lane markings, cacti, rocks, sky lighting, and fog.
- Player vehicle, five rival vehicles, wheel rotation, chase camera.
- Touch and keyboard controls, speed display, race distance and progress.
- 27 km race progression.

## Project status

This is an early playable prototype, not a finished AAA racing game. The current vehicle geometry is procedural placeholder geometry; detailed licensed/production car assets, robust vehicle physics, proper AI racing, engine audio, tire marks, dust effects, and a full 27 km authored route still need development.

## Engine and deployment

- Runtime: Babylon.js (browser/WebGL).
- No Godot export, no Three.js runtime, no build-time API keys.
- GitHub Actions validates the inline JavaScript and deploys the repository root to GitHub Pages.
- Run the source validation locally with `node scripts/check-project.mjs`.

## Device target

The game is being optimized for Android phones with mid-range hardware. Visual quality and object density will be balanced against frame rate and memory use.
