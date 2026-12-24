# Emerald voxel mod

The Emerald voxel mod by Petya Bouianov: <https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod>, at commit
`3dbf04bff6643b6be5dcb1abc58c10baf407fcb6` (also in `UPSTREAM_COMMIT`).

Licence: MIT (`LICENSE`, the repository's own). `THIRD_PARTY_NOTICES.md` is the mod's own notice for the code it took
from others.

Kept, unchanged: the mod's `mod/lib/` and `mod/data/` folders, whole, as `lib/` and `data/`, and
`mod/THIRD_PARTY_NOTICES.md`. Left out: the rest of the repository, including the mod's `main.lua`, models, tests and
tools. The setup
loads these files (`builder/voxelhost.lua`), with a few changes made to their text as it does (`EXPOSE` in `builder/hoenn.lua`), and turns what they build into Papermon's kind of map (`builder/hoenn.lua`).
