# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""
Builds a map in Papermon's 3D from a map drawn as a Godot scene.

    python tools/bake/bake.py <scene folder> <map name> --models <models folder> --out <folder> [--area 160,90,80,90]

The files are in the format this mod draws. They hold the scene's own art and Papermon's shapes, so both credits go with
them.
"""

import argparse
import pathlib

import field
from ground import Ground
from scene import Scene
from sheet import Sheet
from terrain import Terrain
from things import Things, in_front

MARGIN = 24  # squares of the land round a map that are built with it, so that neighbouring maps meet


def build(scene, name, models, folder, area=None):
    left, top, wide, deep = area or (0, 0, scene.wide, scene.deep)
    if left >= scene.wide or top >= scene.deep or left + wide <= 0 or top + deep <= 0:
        raise ValueError(
            f"The area {left},{top},{wide},{deep} is outside the scene, which is {scene.wide} by {scene.deep}."
        )
    box = left - MARGIN, top - MARGIN, left + wide + MARGIN, top + deep + MARGIN
    ground = Ground(scene, Terrain(scene), Sheet(), box)
    things = Things(ground, field.Models(models))
    return field.write(folder, name, ground, things, (left, top, wide, deep), in_front(ground))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scene", type=pathlib.Path)
    parser.add_argument("name")
    parser.add_argument("--models", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument(
        "--area", type=lambda text: tuple(map(int, text.split(","))), help="left,top,width,height in squares"
    )
    args = parser.parse_args()
    path = build(Scene(args.scene), args.name, args.models, args.out, args.area)
    print(f"{path}: {path.stat().st_size / 1048576:.1f} MB")


if __name__ == "__main__":
    main()
