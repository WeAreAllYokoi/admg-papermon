-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- How the crowns of whole woods lie in their picture, by the map's main tileset or by the sheet of a coloured tree (trees.lua). Papermon's
-- pine fits FireRed's. `first` and `last` are the crown's top and bottom row, `half` is half its width, and `rise` the rows a round crown
-- takes to get that wide. `high` lowers the round shape to the height of the picture's.
local autumn = {shape = 'round', first = 6.8, last = 31, half = 15, rise = 11, high = .84}
return {
  johtosouth = {shape = 'pine', first = 8.6, last = 33, half = 13.2},
  johtonorthwest = {shape = 'round', first = 11.7, last = 31, half = 15.4, rise = 9, high = .74},
  general__orange = autumn, general__yellow = autumn, general__pink = autumn,
}
