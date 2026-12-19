# Map radars (stage I3)

The repository holds only the calibration (`<map>.json`), without the radar images:
they come from the game files (Valve copyright). Without an image the app shows
a warning instead of the radar; the data and the tests are not affected.

## Where the calibration numbers come from

`posX`, `posY`, `scale` for `de_mirage` and `de_ancient` are `pos_x`, `pos_y`, `scale`
from the game files `resource/overviews/<map>.txt` (HLTV overview format). These text
files (not the images) are in a public mirror of CS2 resources, which comes as a
transitive dependency of `parser` (the `demoparser2` core, the crate used by
`parser-core`):

```
~/.cargo/git/checkouts/demoparser-*/*/src/csgoproto/GameTracking-CS2/game/csgo/pak01_dir/resource/overviews/de_mirage.txt
~/.cargo/git/checkouts/demoparser-*/*/src/csgoproto/GameTracking-CS2/game/csgo/pak01_dir/resource/overviews/de_ancient.txt
```

(the path depends on the `demoparser2`/`PROTO_COMMIT` version; if the file is missing, it appears
after `cargo build` in the repository root).

`imageSize` (1024×1024) is an assumption based on the usual size of CS2/CS:GO radars, not
checked on a real file. Correct it if the image turns out to have another size.

## How to add the images

1. Copy `overviews/de_mirage.png` and `overviews/de_ancient.png` from the installed
   game (`Counter-Strike Global Offensive.app` → `Contents/...` → `csgo/pak01_dir`;
   textures in the game are stored as `.vtex_c`/compiled material, so first they have to be
   extracted and converted to PNG with a tool like Source 2 Viewer).
2. Put the resulting `de_mirage.png` / `de_ancient.png` next to the `.json` in this folder
   (`ios-app/CS2Analyzer/Resources/Maps/`). The folder is synchronized (Xcode 16), so
   the PNG gets into the build by itself, without editing the project.
3. The images are in `.gitignore`: `git status` does not show them and `git add` does not pick them up.
