# Maps of your own in 3D

This tool turns a map you've drawn as a Godot scene into the 3D map files this mod draws. Kanto, Hoenn and Johto are
built on the player's PC from their own game. A map you've drawn yourself isn't in that game, so you build its files
yourself, in the same format, and ship them in the mod that adds the map.

The result is yours and Papermon's together: your art, worn by shapes that are partly Papermon's. Papermon's
[license](../../LICENSE) and [credit](../../ATTRIBUTION.md) go with the files, beside the credits of your own art.

## Run it

It was made with Python 3.13, and needs NumPy, Pillow and Papermon's own shapes. The mod's setup makes the shapes from
your game the first time you play with it, in the `models` folder of its Kanto files.

```text
python tools/bake/bake.py <scene folder> <map name> --models <models folder> --out <folder> --area 160,90,80,90
```

`--area` cuts one map out of a larger scene: left, top, width and height, in squares. The land 24 squares round it is
built too, so two maps cut from one scene meet without a seam.

You get `<map name>.field`, and the shapes it uses in `models`.

## Put the maps in your mod

Your mod adds the map with the SDK's [`game.Maps.Add`](https://github.com/WeAreAllYokoi/eesdk/blob/main/wiki/Maps.md).
Give the 3D file exactly the same name, capitals too: a map added as `cove` needs `cove.field`. Put the files in a folder
named `papermon` in your mod's package:

```text
papermon/cove.field
papermon/models/<every shape>.model
```

Players with Papermon 3D Field on then see the map in 3D, with nothing to build. Without it, they see the map as your
mod shows it.

- The map has to be as wide and as high as the `--area` you built.
- If your mod also shows the map itself, with `world_content.json` or `IWorldContent`, the mod higher in the player's list
  is the one that shows it. Add `"load_below": ["papermon-field"]` to your `mod.json`, so that yours starts below this one.
- The picture stays as you built it. If a script changes the map's blocks, the 3D doesn't show that.
- These 3D maps don't show on a game server.

## Things that move

A train, a lift or a boat can be a solid thing that your mod moves. Put its name in the marks' `moving`, and write its
file with `write_moving` in `field.py`, from a mesh you've built with `mesh.py` and the picture it wears:

```python
import field
from mesh import Mesh, rgb

mesh = Mesh()
mesh.box((0, 0, 0), (3, 1, 2), rgb(90, 96, 120))
field.write_moving(folder, "lift", mesh, picture)
```

You get `things/lift.object`, which goes in your package as `papermon/things/lift.object`. The mesh is in squares and
stands where it is when your mod says 0, 0. Its name can have letters, digits, dots, hyphens and underscores.

The picture is RGBA, and at most 510 pixels wide and high. Keep it small: the characters in view and all moving things
of a map share one sheet of 512 by 512 pixels, and what doesn't fit isn't drawn.

Your mod then says where it is at a given time. Papermon 3D Field asks for every picture it draws:

```csharp
mod.Provide<Func<TimeSpan, (float X, float Y, float Height)?>>(ModKey.Of(mod.Manifest.Id, "lift"), time =>
    (12, 7.5f, 1 + MathF.Sin((float)(time.TotalSeconds % 10) * MathF.Tau / 10)));
```

`X` and `Y` count squares from the map's top left corner. `Height` is how far it is above the ground of the square nearest
to `X` and `Y`, or above what stands on that square, so let it move over level ground with nothing on it. Return null
while it isn't there. Work it out from the time alone, because the function isn't called on the game's thread. It's
the time your Godot scenes get from their `GameClock` node. The thing is only drawn: what stops the player is still up
to your map's blocks. If your mod provides nothing under that name, the log says so once.

## The game's own tiles

Your map's picture can use tiles from the player's game without your mod having to carry them. Paint them with
pointers from the [Game tiles add-on](https://github.com/WeAreAllYokoi/eesdk/blob/main/wiki/Maps.md), put its
`table.json` in your package, and name it in the map file's description, the block `META`:
`"gameTiles": "table.json"`. The mod fills in the pictures of the map and of its moving things when the map loads.
`bake.py` doesn't write `gameTiles`, because it takes the colours of its shapes from the pictures, so this is for map
files you write with a tool of your own.

## What the scene folder holds

| File | What's in it |
|---|---|
| `sheets\` | The tile pictures, 16 by 16 pixels a tile |
| `plan.json` | The pictures in order, and the tile on each square of each layer |
| `<name>.height.json` | A height for each square, row by row. One cliff is one step |
| `<name>.marks.json` | What everything is, as below |

In `plan.json`, each of `sheets` is `{"file": "ground.png"}`. Each of `layers` has a `name` and its `cells`, and a cell
is `[x, y, sheet, column, row]`.

The marks are what makes the 3D right, because a flat picture doesn't say what stands up:

- `size`: the scene's width and height in squares.
- `ground`: what each square is, row by row. `water` lies at the sea's height, except a pond in raised ground, which
  lies a little below it. `high water` is a stream or pool as high as the land it's on, `lava` moves and glows, and
  `ice` mirrors. `dark grass`, `sand`, `desert sand`, `dry earth`, `tan earth`, `dirt`, `snow` and any name with
  `rock` in it say which ground runs on behind a cliff's edge. Behind any other, the cliff's square shows its own.
- `cliff_tiles`: for each cliff picture, what each tile is. The key is `column,row`, and the names are listed further
  down.
- `exact`: `true` if the heights are real ones, in squares. Without it, a cliff counts as one step and gets its height
  from how tall it's drawn.
- `falls`: water or lava that pours over a cliff inside the scene, as
  `{"x": 42, "y": 27, "w": 3, "h": 3, "what": "water"}`: the left end of its lip, its width, the rows it's drawn over,
  and `water` or `lava`.
- `ramps`: slopes along the end of a cliff, square by square, as `[x, y, left, right]`: the heights of the square's left
  and right edge. A slope's sides lean like the cliff's where the ground beside them is lower, so make it two rows
  deep or more, and don't let characters walk on its front row: the ground there drops away under their feet.
- `cave`: `true` for a cave. It gets the light of Papermon's caves, and needs no `Sea`. That light is blue, so rock
  that's at least as blue as it's red is toned against it. `ways_out` lists the points
  where daylight comes in, as `[x, y]`: `[5.5, 29.5]` is the middle of a square. The light of
  a way out, lava, water or ice fades above a height of one square and is gone at two.
- `lamps`: in a cave, light that falls on the ground from above, as `[x, y, across, deep, red, green, blue]`: its
  middle, how many squares away it has faded each way, and its colour from 0 to 1. `[8.5, 6.4, 5, 3, 0.5, 0.44, 0.3]` is a
  dim, warm one.
- `shade`: in a cave, how much red, green and blue to take out of its light, from 0 to 1. `[0.2, 0.18, 0.1]` is a
  little darker. Without it, a cave is as bright as Papermon's.
- `moving`: the names of the things your mod moves about the map, as described under
  [Things that move](#things-that-move).
- `changes_of_height`: stairs, as `[x, y, "stairs", "up"]`. The last word says which way they climb: `up`, `left` or
  `right`. Each square of stairs has its tile on the layer `Cliffs`.
- `objects`: everything that stands on the ground, with its `name`, `kind`, `layer`, `x`, `y`, `w` and `h`.

A scene without cliffs or stairs can leave out `cliff_tiles` and `changes_of_height`.

### Layers

These layers are ground, drawn in the order `plan.json` lists them: `Sea`, `Deep sea`, `Sand`, `Grass`, `Dark grass`,
`Jungle floor`, `Snow`, `Ice`, `Rock ground`, `Rock edges`, `Desert sand`, `Dry earth`, `Tan earth`, `Paths`,
`Paving`, `Road`, `Garden paths`, `Trails`, `River`, `Healing spring`, `Red rock` and `Lava`. `Sea` has to be there,
except in a cave, and every square needs a tile on at least one of them. `Deep sea` needs `Sea` too, and shows where
nothing is drawn over it. All lava moves the most evenly hot tile of the layer `Lava`, so a scene with lava needs one
there. `Healing spring` holds pools with stones round them, and the stones are raised into a low rim: every pixel
drawn there is stone, unless its blue is at least 40 more than its red. Keep white glints out of the water, and
blue-grey out of the stones. Mark a pool's squares as `water`, or on raised ground as `high water`, which lies level
with it. Characters walk through the rim, not over it. `Cliffs` holds cliffs and stairs. `Shadows` is left out,
because the light casts its own. Any other layer is for things, and an object has to name it. To add a ground layer,
put its name in `LAYERS` in `ground.py`.

### Cliff tiles

- The hill's edge: `top-left corner`, `top edge`, `top-right corner`, `left side`, `right side`, `bottom-left corner`,
  `bottom-right corner`.
- Its front: `front face`, or a name with `front face` in it. One that ends in `left end` or `right end` is a corner. If
  a picture has `front face 3 squares tall, row 1 from the top, middle` and the same for row 2, its rock is taken from
  those. If it has `front face 2 squares tall, row 1 from the top` and row 2, cliffs look as those two are drawn, with
  the grass or snow on their edge.
- Corners that turn inwards: `inner corner, lower ground to the bottom left`, and the same with `bottom right`, `top
  left` and `top right`.
- No cliff of their own: `floor`, and any name that starts with `stairs` or `cave mouth`.

A hill's outer corners are rounded. Past the curve, the corner's square shows the lower ground beside it, or where two
kinds of ground meet there, the one that's drawn under the cliff. If none of them is, it's plain ground from beside the
corner. A corner stays square on a hill one square wide, at stairs, a slope or a fall, where the lower squares round it
differ in height, and on the scene's own edge.

Where only more cliff lies behind a tile, one from a picture called `<rock>_cliffs.png` takes its ground from
`<rock>_floor.png` on the layer `Rock ground`. In that layer's pictures, `edge` in the file's name marks a border. A
picture with `snow` in its name is never taken for water.

### Kinds of object

| Kind | What it does |
|---|---|
| `building` | Gets solid ground under it, and hides a player from further off than other things do |
| `lamp` | Gets a small round shadow |
| `sign` | Becomes a board that wears its picture |
| `flat` | Lies on the ground |
| `cave mouth` | Becomes an opening in the cliff: blue if its picture is `mound.png` |

Any other kind, such as `tree` or `rock`, is only a word for you to read.

The cliffs' real heights come from how tall they're drawn: a face two squares high stands higher than a face of one.

## Shapes

Plants, rocks and small things get their shape by the name in the marks. Buildings, lamps and street furniture
get theirs by their picture's file. If the scene has something without a shape, the tool stops and names it. Bridges
have none. The names are listed in `makers`, in `wild.py` and `plants.py`.

The trees and palms in `wild.py` can have pictures of any height: the crown and the trunk are looked for in the same
parts of each. If one of those parts is clear, or has only the colour of the ground round the foot, the tool stops and
names the tree. A trunk has to be redder than it's green or blue.

| File | What it has shapes for |
|---|---|
| `wild.py` | Wild land: great trees, palms, ferns, bushes, flower beds, water plants, cacti, snowy trees, rocks and beach finds |
| `plants.py` | Other plants and rocks, benches, umbrellas and small things |
| `falls.py` | Waterfalls and lava falls |
| `rims.py` | The stones round a healing spring |
| `forms.py` | The bare forms that `plants.py` and `wild.py` dress in their pictures |
| `buildings.py` | A beach village: a shop, a school, a healing center, houses and lamps |

`House` in `buildings.py` has what buildings are made with: walls, roofs, blocks, posts and rims. To add a building,
write a function that puts it together and list it under its picture's file. Most shapes wear the pixels of their own
picture.

Run the tests with `python -m unittest discover tools/bake`.
