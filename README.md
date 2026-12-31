# Xenogears HD FMV

The movies of Xenogears upscaled ×4 by AI on your own graphics card, from your own discs, for
**[Xenogears HD](https://github.com/Vermili0n/xenogears-hd)** by Vermili0n.

*En français : [README.fr.md](README.fr.md)*

> **This repository holds no part of the game**: only a script and a scene plan (numbers and letters).
> The movies are made on your PC from your own discs. They are for your own use: please do not share them.

## What you get

- All 29 movies of both discs (31 minutes) at 1280 × 896, four times the original 320 × 224. Xenogears HD plays
  them in place of the originals, held to its own movie frame and with the game's own sound.
- Each scene upscaled with the model that suits it (Real-ESRGAN):
  - **drawn (anime) scenes**: `realesr-animevideov3`, made for video, steady from one frame to the next;
  - **3D scenes, logos and end credits**: `realesrgan-x4plus`, which keeps textures and lettering where the anime
    models turn 3D into a painting.
- The model changes only at a cut, never inside a shot.

## What you need

- Windows 10 or 11, 64-bit, and Xenogears HD (checked with 1.8, 1.9.1 and 2.1; since 1.9, the movie subtitles show over
  the HD movies too, checked with the French translation v1.1).
- Your **Xenogears (USA)** discs as **BIN + CUE** in the `Games` folder of Xenogears HD. Fan translations that keep
  the American movies work too: the French translation v1.1 was checked, its movies are the same frame for frame.
  A CHD image must be turned into BIN/CUE first (`chdman extractcd`).
- **Java 8 or newer**, for jPSXdec ([adoptium.net](https://adoptium.net)).
- A graphics card with **Vulkan** (NVIDIA, AMD or Intel) and an up-to-date driver. The faster the card, the shorter the wait.
- About **15 GB free** while it runs (the frames), about **830 MB** for the movies at the end.

## How to

1. Download this repository (**Code → Download ZIP**) and unpack it, ideally **inside the Xenogears HD folder**
   (next to `Play.cmd`): the script then finds the game by itself.
2. Double-click **`Convert-Movies.cmd`**. The first run downloads the three tools (about 150 MB) from their official
   pages and checks their SHA-256.
3. Wait: about **40 minutes** on an RTX 4090 Laptop GPU. The 3D scenes are the slow part.
4. Play. The movies are in `movies\usa.disc1` and `movies\usa.disc2` of Xenogears HD. The same files also appear
   (as hard links, no extra space) under the other names the game may ask for: `usa.disc1.patched` and
   `usa.disc2.patched` for patched discs such as translations, and `usa.undub.disc1`, `usa.undub.disc2` and their
   `.patched` twins for the undub (Japanese voices, Xenogears HD 1.9 and later).

Already made your movies with an earlier version of this script? Run it again: the movies already there are kept,
only the missing links are added.

Options, after `Convert-Movies.cmd` or `Convert-Movies.ps1`:

| Option | What it does |
|---|---|
| `-GameDir "<folder>"` | The Xenogears HD folder, when the script is not inside it |
| `-Only 1:13,2:00` | Only these movies (`<disc>:<movie>`; 1:13 is the opening, 1:16 the title) |
| `-Gpu 1` | The graphics card Real-ESRGAN uses (by default: its own choice, usually the dedicated card) |
| `-Tile 100` | Real-ESRGAN's tile size, when the graphics card runs out of memory (by default: its own choice) |
| `-Quality 9` | Theora quality, 0 to 10 (9 by default) |
| `-Force` | Make again the movies already there |
| `-KeepWork` | Keep the frames in `work\` |

## How it works

1. **jPSXdec** decodes each movie of the disc into PNG frames (no sound: the game plays its own).
2. The frames of each scene go to the model the plan gives it, and **Real-ESRGAN** upscales them ×4 on the graphics card.
3. **FFmpeg** encodes the movie as Ogg Theora at 15 frames per second, the format Xenogears HD's Godot engine plays.
   Frame 1 is the movie's start, so the game's own timing (video time = (frame − 1) / 15) needs no extra file.
   Encoding runs on the processor while the graphics card goes on with the next movie.

Measured on an RTX 4090 Laptop GPU:

| Step | Speed |
|---|---|
| Drawn scenes (`realesr-animevideov3`) | 45 to 70 frames per second |
| 3D scenes (`realesrgan-x4plus`) | 6 to 9 frames per second |
| Both discs, 27 972 frames | about 40 minutes |

## Movies of only a few KB?

On some graphics cards the 3D model (`realesrgan-x4plus`) gives plain black pictures without any error. The script now
checks every picture: it tries again with small tiles, then makes those 3D scenes with the drawn scenes' model, which
keeps less texture. The log (`work\log.txt`) names the graphics cards and the movies concerned.

Movies made by an earlier version are not checked again: run `Convert-Movies.cmd -Force` once to replace them. If your PC
has two graphics cards, try the other one with `-Gpu` and its number in the log's list.

## The scene plan

`plan/scenes.json` lists, per disc and per movie: its frame count, a check (the MD5 of one decoded frame's pixels, to warn
when a disc differs) and its ranges `[first frame, last frame, model]` (`A` drawn, `G` 3D). It was made by cutting each movie
at its shot changes (FFmpeg scene detection, threshold 0.25) and looking at every shot. Corrections are welcome.

## Tools downloaded on the first run

| Tool | Version | Source | License |
|---|---|---|---|
| jPSXdec | 2.1 | [github.com/m35/jpsxdec](https://github.com/m35/jpsxdec) | see its documentation |
| Real-ESRGAN ncnn Vulkan | 20220424 | [github.com/xinntao/Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN) | BSD-3-Clause |
| FFmpeg | 9.1, full build (shared) by gyan.dev | [github.com/GyanD/codexffmpeg](https://github.com/GyanD/codexffmpeg) | GPL v3 |

They go to `tools\` next to the script, never into Xenogears HD.

## Undo

Delete the `movies` folder of Xenogears HD (or only `usa.disc1`, `usa.disc2`, their `.patched` twins and the
`usa.undub.*` folders).
The game then plays its original movies again.

## Credits

- **Vermili0n** for Xenogears HD, which plays replacement movies in sync with the game.
- **thousandwheels-coder** for trying the movies on his Android port and for the undub's folder names.
- **m35** for jPSXdec, **Xintao Wang and the Real-ESRGAN authors**, **the FFmpeg developers** and **Gyan Doshi** for the builds.
- Xenogears and its movies © Square Enix. Fan project, not affiliated with or endorsed by Square Enix.

The scripts and the scene plan are under the MIT license.
