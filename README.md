# Papermon 3D Field

Kanto, Hoenn, Johto and Alola in 3D, for Emerald Expansion on [ADMG-101](https://github.com/ADMG-101).

**Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon).**

## Thank you, Nexhas28

Everything you'll love about how this mod looks is the work of [Nexhas28](https://github.com/Nexhas28), who put months into
[Papermon](https://github.com/Nexhas28/papermon). The light through the trees, the water and its reflections, the streets that join up,
every furnished room, the windows that light up in the evening: Nexhas28 designed and built all of it, for FireRed, with a care that shows in every
map. Papermon is a work of art, and Nexhas28 shared it with its source so that others could build on it. This mod exists because of that.

Please visit the original:

- [Papermon](https://github.com/Nexhas28/papermon): the project, with screenshots and a guide. If you enjoy this mod, give it a star.
- [The launch trailer](https://github.com/Nexhas28/papermon/releases/download/v1.10.4/Papermon-Launch-Trailer.mp4)
- [Nexhas28 on GitHub](https://github.com/Nexhas28)

Thanks also to Petya Bouianov, whose Emerald voxel mod gives Hoenn its buildings and heights, and to the makers of Pokémon Heart and Soul
(https://github.com/PokemonHnS-Development/pokehns-expansion), whose Johto this is.

Papermon's files are kept here unchanged. Some are adjusted as they're loaded: the circle of light in dark caves, a door in Vermilion, the
colours of Hoenn's flowers and chairs, what Johto's own blocks need, the light, which can also draw lava and move more plants, and the lens,
which adds the low view's sky. The mod adds what Papermon needs to run in ADMG-101: a renderer for the game window, a one-time setup that
builds every map from the player's own game, Hoenn and Johto. Any mistakes in that are ours, not Nexhas28's.

## What it does

- Kanto is drawn as Papermon draws it: buildings, trees, water with reflections, shadows, indoor light, and 3D item balls, boulders,
  signs and ships. Only its trees move differently: in every region they stand still, and a soft breeze passes through
  every 12 seconds.
- Hoenn has the same light, water, trees, grass, bushes, grassy ledges and potted plants. Its buildings, rooms and heights come from the Emerald voxel mod by
  Petya Bouianov.
- Johto has the same light, water, trees and grass, in its own colours, and autumn and cherry trees. Papermon's models are used wherever they
  fit, such as its Pokémon Centers. The rest, such as Johto's towers, has models of our own. A game needs FireRed's maps too, because
  Johto's shapes use some of FireRed's pictures.
- Alola is in 3D with the Wild Alola mod, which adds its islands and brings their 3D maps. Any other mod can
  [bring 3D maps of its own](tools/bake/README.md#put-the-maps-in-your-mod).
- F9 switches between 2D and 3D in the field, and so does Settings > Game view in the pause menu. On a map that has only one
  of the two, Game view is greyed out and F9 does nothing. The game remembers the choice.
- Kanto, Hoenn, Johto and Alola each have their own setting. With Kanto, Hoenn or Johto turned off, the game draws it as it always has. With
  Alola turned off, you see the painting that Wild Alola shows without this mod.
- Outdoors, the camera is low behind the player, under a sky with drifting clouds, sunsets and stars. + and - zoom from near the ground to
  high above it, and so do Y and X on a controller. Whatever hides the player turns see-through. Houses and caves keep Papermon's view from
  above.
- The Camera setting also has Papermon's own three views for everywhere: 3D, Original and HGSS.
- With Expansion's day and night on, the field follows the game's clock, and windows light up in the evening. The
  Time of day setting can keep it in daylight.
- With the Falling petals and leaves setting, which starts off, a few petals or leaves fall from Johto's pink, orange and
  yellow trees when the breeze passes. Reduce motion turns them off.
- In that view the game's weather is in the sky and between the houses: closed clouds, soft shadows, rain, snow, ash and sand that
  scenery hides, fog and mist, and a bolt when lightning flashes long. A mod's weather shows as it's described with the SDK's
  `WeatherLook`. Papermon's own views keep the game's flat weather.
- The Reduce motion setting keeps plants, water, lava and clouds still and turns off lightning, for players who get motion sickness or
  are bothered by flashes.

## Setup

The mod holds no maps. The first time it runs it builds Kanto, Hoenn and, if the game has it, Johto from the player's own game, which can take over ten minutes, and keeps them until the
game or the mod changes. The launcher does this before the game opens. If the game is started another way, the mod does it beside the
running game, which stays in 2D until each region is ready.

If another mod changes one of the game's maps, the setup builds that map again and keeps the original for when the mod is removed.

## Folders

| Folder | Holds |
|---|---|
| `src` | The mod: setup, what it reads from the game, and `Field`, the renderer |
| `builder` | What runs Papermon's builders with no window, and Hoenn's and Johto's maps |
| `viewer` | Draws chosen views outside the game, for comparing pictures, and checks that every built map loads |
| `tools/bake` | Builds maps drawn in Godot in 3D |
| `third_party` | Papermon, the Emerald voxel mod and LÖVE, each with its license |

## Building

Building needs the .NET 10 SDK and access to the package feed that provides `ADMG101.ModApi`, `ADMG101.ModApi.Godot` and
`EmeraldExpansion.Sdk`, the ADMG-101 organization's GitHub Packages. Set `ADMG_PACKAGES_USER` to your GitHub user name and
`ADMG_PACKAGES_TOKEN` to a personal access token (classic) with the `read:packages` scope. Then run:

```text
dotnet build src/PapermonField.csproj -c Release
```

The mod's package is `src/bin/Release/net10.0/package/admg-papermon.zip`.

## License

Copyright (C) 2026 Nexhas28 for Papermon, and WeAreAllYokoi for what this mod adds.

GPL-3.0 with Papermon's attribution term: see [LICENSE](LICENSE) and [ATTRIBUTION.md](ATTRIBUTION.md). The Emerald voxel mod is MIT. This mod
holds no ROM data.
