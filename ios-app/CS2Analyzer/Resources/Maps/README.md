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

The other official maps (`cs_italy`, `cs_office`, `de_anubis`, `de_cache`, `de_dust`, `de_dust2`,
`de_inferno`, `de_nuke`, `de_overpass`, `de_train`, `de_vertigo`) are taken from the same folder.
The rest have no file there:

| Map | Source of the numbers | Note |
|---|---|---|
| `de_cbble` | `SteamTracking/GameTracking-CS2` on GitHub (a newer copy of the same game files) | The game ships two pictures: `_psd` (T spawn and some rooms are missing) and the complete `_tga`. The numbers fit both, `_tga` is better |
| `de_edin`, `de_jura` | `2mlml/cs2-radar-images` (overview texts of the Workshop maps) | `de_jura` is a 2048 px picture, its scale is per pixel of that size |
| `de_dogtown` | `2mlml/cs2-radar-images` | The scale in the text (2.0323243) is half of what its 1024 px picture needs, so it is doubled here. `marcosolina/csgo_util` found the same on a real game |
| `de_lake` | `marcosolina/csgo_util` (checked there on real games) | Two Workshop maps have this name and the same picture but different coordinates. The numbers are for the current one (item 3219506727, games since the end of April 2026). For the older one (item 3070563536) they are `posX` 1200, `posY` -700, `scale` 5.2; with the current numbers its players fall outside the radar |

`imageSize` is the side of the picture in pixels; the numbers are valid only for that size. Workshop
maps come in versions with a different crop: the outline of the local `de_dogtown` and `de_jura` pictures was
compared with the pictures the numbers belong to. Take the picture and the numbers from one version.

Only `de_mirage` and `de_ancient` are checked in the app on real demos.

`de_nuke`, `de_train` and `de_vertigo` have a lower level with its own picture. The app does not
support levels yet: players on the lower level are drawn on the upper picture.

## How to add the images

1. Copy the radar of the map, for example `overviews/de_mirage.png`, from the installed
   game (`Counter-Strike Global Offensive.app` → `Contents/...` → `csgo/pak01_dir`;
   textures in the game are stored as `.vtex_c`/compiled material, so first they have to be
   extracted and converted to PNG with a tool like Source 2 Viewer).
2. Put the resulting `<map>.png` next to the `.json` in this folder
   (`ios-app/CS2Analyzer/Resources/Maps/`). The folder is synchronized (Xcode 16), so
   the PNG gets into the build by itself, without editing the project.
3. The images are in `.gitignore`: `git status` does not show them and `git add` does not pick them up.
