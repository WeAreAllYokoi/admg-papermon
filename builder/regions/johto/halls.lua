-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Tilesets of towers and ruins. The game calls their maps caves. `whole` keeps Papermon's own room out: Olivine's port looks like Vermilion
-- City's, but it has another plan.
-- The shaded edges of the pits in Violet City's Gym are floor too, and so are the burnt edges of the Burned Tower's boards
local function flat(list)
  for _, n in ipairs({107, 366, 367, 371, 372, 373, 374, 375, 376, 377, 378}) do list['ecruteaktheater ' .. n] = true end
  for _, n in ipairs({8, 9, 10, 11, 12, 14, 16, 18, 22, 24, 25, 26}) do list['burnedtower ' .. n] = true end
  return list
end
local function steel(list)
  local rule, out = {high = 16, wall = true, floor = 'goldenrodundergroundrocket 1'}, {}
  for _, n in ipairs(list) do out['goldenrodundergroundrocket ' .. n - 640] = rule end
  return out
end
return {
  burnedtower = true, dragonsdenshrine = true, powerplantgeneratorroom = true, ruinsofalphb1f = true, ruinsofalphwriting = true,
  departmentstore = 'whole', goldenrodcitytrainstation = 'whole', portindoor = 'whole',
  -- Places modelled whole, each by a file of its own
  scenes = {goldenrodcitytrainstation = 'station'},
  -- Walls that stand across a room with floor behind them: the blocks of their upper half
  cross = {goldenrodundergroundrocket = {[649] = true, [650] = true, [651] = true, [734] = true, [735] = true, [767] = true, [672] = true, [709] = {9, 17}}},
  -- Walls with a steel lid on them, half as high as the others: on this map these blocks are things of `things.lua`
  folded = {JO_GOLDENROD_CITY_UNDERGROUND_SWITCHES = steel {657, 1020, 1022, 1023}},
  -- Rooms whose walls are Papermon's whole, even where a block has no name. Only that block is made from its picture.
  alone = {lighthouse = true, goldenrodundergroundtunnel = true, goldenrodundergroundstorage = true, houselab = true, pokemonleague = true, goldenrodundergroundrocket = true},
  -- Rooms of those tilesets that aren't like the others
  apart = {GOLDENROD_CITY_UNDERGROUND_SWITCHES = true, GOLDENROD_CITY_RADIO_TOWER = true},
  -- Rooms of any other type
  maps = {JO_NEW_BARK_TOWN_LAB = true},
  -- The colours of walls that aren't in FireRed's
  trims = {pokemoncenterwhite = {wall = 0xf4f4f0, base = 0xd6d6ce, accent = 0xe6e6de, line = 0xffffff, rail = 0xb5a5ad, skirt = 0xf4f4f0}},
  -- The colour on top of walls whose picture has no cap, where the caps beside them have another than Papermon's
  caps = {JO_GOLDENROD_CITY_UNDERGROUND_TUNNEL = 0xadada5},
  -- Blocks FireRed's tileset has the floor under furniture in and this one hasn't, and the floor to show there
  under = {JO_GOLDENROD_CITY_FLOWER_SHOP = {[0x2a3] = 648}},
  -- The dark under a Gym's floor, which never lies under a thing
  pit = {['azaleatowngym 120'] = true, ['azaleatowngym 133'] = true},
  -- Rooms that aren't one hall with cut corners, whatever their tileset
  crossing = {JO_RECEPTION_GATE = true},
  -- Ice columns that are grey crystals, with the floor they stand on
  crystal = {JO_POKEMON_LEAGUE_KARENS_ROOM = 0x310},
  -- A League room without columns: its first and last row, its side aisles, its floor
  rail = {JO_POKEMON_LEAGUE_KOGAS_ROOM = {3, 9, 2, 10, 0x2a8}},
  -- Pictures a tileset has of its own for blocks of the first tileset that Papermon paints with
  shown = {mtsilversnow = {[8] = 0x281, [9] = 0x281, [0x10] = 0x281, [0x11] = 0x281, [0x71] = 0x286, [0x79] = 0x296}},
  -- Sky that the game keeps as water
  dry = {['johtogeneral__mtsilversnow 856'] = true, ['johtogeneral__mtsilversnow 857'] = true, ['johtogeneral__mtsilversnow 908'] = true},
  -- Sides of a cliff with bare rock at their foot
  rocky = {['cianwoodcity 154'] = true, ['cianwoodcity 165'] = true},
  -- The tops of walls seen from above
  coping = {['johtobuilding 530'] = true},
  -- Floor with a corner of a kerb on it, which can't be the floor under anything else
  uneven = {['blackthorngym 35'] = true, ['blackthorngym 145'] = true, ['blackthorngym 141'] = true, ['blackthorngym 201'] = true, ['blackthorngym 193'] = true},
  -- Blocks inside a rock that the game counts as walkable
  rock = {['blackthorngym 145'] = true, ['blackthorngym 35'] = true, ['blackthorngym 17'] = true, ['blackthorngym 140'] = true},
  -- Blocks nobody can walk on that are no furniture: the port's sea, the shaded floor behind a gate's counters
  flat = flat {['portindoor 17'] = true, ['gatestandard 1'] = true, ['gatestandard 2'] = true, ['gatestandard 3'] = true,
    -- The outer halves of doormats
    ['pokemondaycare 170'] = true, ['pokemondaycare 178'] = true, ['pokemondaycare 186'] = true,
    ['ecruteaktheater 335'] = true, ['ecruteaktheater 343'] = true, ['ecruteaktheater 342'] = true,
    ['pokemonleague 84'] = true, ['pokemonleague 85'] = true,
    ['pokemonleague 89'] = true, ['pokemonleague 90'] = true, ['pokemonleague 121'] = true, ['pokemonleague 122'] = true},
}
