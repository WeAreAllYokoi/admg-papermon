# Maps of your own in 3D

This tool turns a map you've drawn as a Godot scene into the 3D map files this mod draws. Kanto and Hoenn are built on
the player's PC from their own game. A map you've drawn yourself isn't in that game, so you build its files yourself, in
the same format. The mod loads only the maps its own setup has built, so a map from this tool doesn't show up in the
game by itself.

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
- `ground`: what each square is, row by row. `water` lies at the sea's height, except a pond in raised
  ground, which lies level with it. `dark grass`, `sand`, `dirt`, `snow` and any name with `rock` in it say which ground
  runs on behind a cliff's edge. Behind any other, the cliff's square shows its own.
- `cliff_tiles`: for each cliff picture, what each tile is. The key is `column,row`, and the names are listed further
  down.
- `changes_of_height`: stairs, as `[x, y, "stairs", "up"]`. The last word says which way they climb: `up`, `left` or
  `right`. Each square of stairs has its tile on the layer `Cliffs`.
- `objects`: everything that stands on the ground, with its `name`, `kind`, `layer`, `x`, `y`, `w` and `h`.

A scene without cliffs or stairs can leave out `cliff_tiles` and `changes_of_height`.

### Layers

The ground is drawn from these layers, the lowest first: `Sea`, `Sand`, `Grass`, `Dark grass`, `Snow`, `Rock ground`,
`Rock edges`, `Paths`, `Paving`, `Road` and `Garden paths`. `Sea` has to be there, and every square needs a tile on at
least one of them. `Cliffs` holds cliffs and stairs. `Shadows` is left out, because the light casts its own. Any other
layer is for things, and an object has to name it. To add a ground layer, put its name in `LAYERS` in `ground.py`.

### Cliff tiles

- The hill's edge: `top-left corner`, `top edge`, `top-right corner`, `left side`, `right side`, `bottom-left corner`,
  `bottom-right corner`.
- Its front: `front face`, or a name with `front face` in it. One that ends in `left end` or `right end` is a corner. If
  a picture has `front face 3 squares tall, row 1 from the top, middle` and the same for row 2, its rock is taken from
  those.
- Corners that turn inwards: `inner corner, lower ground to the bottom left`, and the same with `bottom right`, `top
  left` and `top right`.
- No cliff of their own: `floor`, and any name that starts with `stairs` or `cave mouth`.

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

Any other kind, such as `tree` or `rock`, is only a word for you to read. `name` picks the shape, except for buildings
and lamps, which go by their picture's file.

The cliffs' real heights come from how tall they're drawn: a face two squares high stands higher than a face of one.

## Shapes

`plants.py` has a shape for each plant, rock and small thing, by the name in the marks. `buildings.py` has one for each
building and lamp, by its picture's file. Most wear the pixels of their own picture. If the scene has something without
a shape, the tool stops and names it. Bridges and boats have none.

Run the tests with `python -m unittest discover tools/bake`.
