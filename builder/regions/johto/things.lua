-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Things that are rebuilt from their own picture (things.lua next to shapes.lua does it). Cells of one row that touch make one thing.
--   of       the tileset, and `blocks` its numbers
--   high     how high the thing's top lies, in pixels. The picture shows that much of its front, and the rest is its top.
--   stand    instead: the whole picture stands upright, this many pixels thick
--   float    its edges hang in the air where the picture leaves the ground under them free, like an awning on poles
--   lift     how high its underside is above the ground
--   model    instead: a model of `pieces.lua`, over the floor that `under` names: a block, false for none, or 'sky' far below. A table
--            gives it by block, and [1] is for the rest. Without it, the ground is found as for the others. `also` are more blocks, with their tileset.
--   wet      a model that stands in water
--   whole    only where the four blocks of a rock stand together: `blocks` has the upper two, then each pair that can lie under them
--   ground   the block of the ground it stands on, where its neighbours show something else, or a table of them by block
--   bare     colours that are the ground's, such as its shade
--   upright  parts of the picture that stand on top: left, top, right and bottom in pixels from the thing's corner, `every` so many pixels again
return {
  -- The rock where the Burned Tower's Pokémon stand
  {of = 'burnedtower', blocks = {0x5C}, model = 'top', under = false},
  -- The ship's long tables
  {of = 'ssaqua', blocks = {80, 81, 84, 88, 89, 320, 322}, high = 8},
  -- The lanterns of the temples and old towns
  {of = 'bellchimetrail', blocks = {0x52, 0x75, 0x106, 0x10E, 0x111, 0x112, 0x10B, 0x5A, 0x113, 0x116}, model = 'lantern'},
  {of = 'blackthorn', blocks = {0x18, 0x19, 0x6A, 0x20, 0x21}, model = 'lantern'},
  {of = 'ecruteakcity', blocks = {0x37, 0x47, 0x2F, 0x3F, 0x52, 0x17, 0x13D, 0x13E, 0x0F, 0x5A, 0x65, 0x144}, model = 'lantern'},
  {of = 'ruinsofalphoutside', blocks = {0xB4, 0xB0, 0xB5, 0xB1}, model = 'lantern'},
  {of = 'safarizonejohto', blocks = {0x2B, 0x33, 0x3B}, model = 'lantern'},
  {of = 'violetcity', blocks = {0xFE, 0xFF, 0x6F, 0x8F, 0x7F, 0x5F, 0xF7, 0xD7, 0x9F, 0xAF, 0x10E, 0x77, 0x97, 0x87, 0x67, 0x106, 0xCF, 0xC7, 0xDF, 0xA7, 0xB7},
    model = 'lantern'},
  -- The Dragon's Den: the shrine, the posts round it and the dragons
  {of = 'cavedragonsden', blocks = {0x78, 0x79, 0x7A, 0x7B, 0x7C, 0x7D, 0x7E, 0x7F, 0x80, 0x81, 0x82, 0x83, 0x84, 0x85, 0x86, 0x90, 0x91, 0x92, 0x93, 0x94, 0x95, 0x96, 0x98, 0x99, 0x9A, 0x9B, 0x9C, 0x9D, 0x9E,
    0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA8, 0xA9, 0xAA, 0xAB, 0xAC, 0xAD, 0xAE, 0xB0, 0xB1, 0xB2, 0xB4, 0xB5, 0xB6}, model = 'shrine', under = 'johtonortheast 454', door = 'cavedragonsden 127'},
  {of = 'cavedragonsden', blocks = {0xC5, 0xC6, 0xC7, 0xCD, 0xCF, 0xD3, 0xD4, 0xD5, 0xD7}, model = 'palisade',
    under = {'johtonortheast 454', ['cavedragonsden 197'] = 'johtonortheast 445', ['cavedragonsden 198'] = 'johtonortheast 446',
      ['cavedragonsden 199'] = 'johtonortheast 447', ['cavedragonsden 205'] = 'johtonortheast 453', ['cavedragonsden 207'] = 'johtonortheast 455',
      ['cavedragonsden 213'] = 'johtonortheast 453', ['cavedragonsden 215'] = 'johtonortheast 455'}},
  {of = 'cavedragonsden', blocks = {0xED, 0xEE, 0xF5}, model = 'dragon', wet = true,
    under = {'johtonortheast 454', ['cavedragonsden 238'] = 'johtonortheast 299'}},
  -- Mt. Mortar's low ledges
  {of = 'cavegray', blocks = {0x30, 0x3C, 0x3D, 0x41, 0xE9, 0xFD, 0xFE}, model = 'ledge', under = 'cavegray 89'},
  -- National Park: hoops, posts and lamps, benches, bins, the flower bed and the fountain
  {of = 'nationalpark', blocks = {0x5A, 0x5B, 0x63, 0x64, 0x65, 0x6B}, model = 'lamp',
    under = {'johtogeneral 1', ['nationalpark 90'] = 'nationalpark 12', ['nationalpark 101'] = 'nationalpark 20'}},
  {of = 'nationalpark', blocks = {0x20, 0x21, 0x28, 0x29, 0x30, 0x31}, model = 'basin', under = 'nationalpark 12'},
  {of = 'nationalpark', blocks = {0x4A, 0x4B, 0x52, 0x53}, model = 'jet', wet = true, under = 'nationalpark 70'},
  {of = 'nationalpark', blocks = {0x06, 0x0E}, model = 'hoop', under = 'johtogeneral 1'},
  {of = 'nationalpark', blocks = {0x01}, stand = 4},
  {of = 'nationalpark', blocks = {0x2B, 0x2E}, high = 6},
  {of = 'nationalpark', blocks = {0x1B}, high = 10},
  {of = 'nationalpark', blocks = {0x08, 0x09, 0x0A, 0x10, 0x11, 0x12, 0x18, 0x19, 0x1A, 0x44, 0x4C, 0x54}, model = 'bed',
    under = 'nationalpark 12'},
  {of = 'olivinecity', blocks = {0xC8, 0xC9, 0xCA, 0xCB, 0xD0, 0xD1, 0xD2, 0xD3, 0xD8, 0xD9, 0xDA, 0xDB, 0x123, 0x124, 0x125}, model = 'flags'},
  -- Big rocks in the sea
  {of = 'johtogeneral', blocks = {0x1DB, 0x1DC, 0x1F3, 0x1F4, 0x1E3, 0x1E4}, model = 'searock', whole = true, wet = true, under = 'johtogeneral 299'},
  {of = 'johtonortheast', blocks = {0x1DB, 0x1DC, 0x1E3, 0x1E4}, model = 'searock', whole = true, wet = true, under = 'johtonortheast 299'},
  {of = 'johtosouth', blocks = {0x1DB, 0x1DC, 0x1E3, 0x1E4}, model = 'searock', whole = true, wet = true, under = 'johtosouth 299'},
  {of = 'cianwoodcity', blocks = {0xC0, 0xC1, 0xD0, 0xD1}, model = 'searock', whole = true, wet = true, under = 'johtonortheast 299'},
  -- The same rocks on the beaches of Route 41's islands. Those on their stone are in rocks.lua.
  {of = 'cianwoodcity', blocks = {0xC2, 0xC4, 0xD2, 0xD4, 0xEB, 0xD4, 0xE2, 0xE4}, model = 'searock', whole = true, under = 'johtonortheast 277'},
  -- A stone in the sea on Route 41
  {of = 'cianwoodcity', blocks = {0xD8}, model = 'seastone', wet = true, under = 'johtonortheast 299'},
  -- A stone in Cherrygrove City's pond
  {of = 'cherrygrovecity', blocks = {0x98}, model = 'pondstone', wet = true, under = 'johtogeneral 417'},
  -- Olivine City: the awnings, the sea wall and its two small stone lighthouses
  {of = 'olivinecity', blocks = {0xD4, 0xD5, 0xD6, 0xDC, 0xDD, 0xDE, 0xE4, 0xE5, 0xE6}, high = 18, float = true},
  {of = 'olivinecity', blocks = {0x9B, 0x9C, 0x9D, 0x9E, 0xA3, 0xA4, 0xA5, 0xA6, 0xAB, 0xAC, 0xAD, 0xAE}, model = 'beacon', under = 'olivinecity 187'},
  {of = 'olivinecity', blocks = {0xB6, 0xBD}, high = 6},
  {of = 'portindoor', blocks = {0xEB, 0xEC, 0xF3, 0xF4, 0x103, 0x104}, stand = 4},
  -- Cianwood City's drying racks
  {of = 'cianwoodcity', blocks = {0x95, 0x96, 0x9D, 0x9E, 0x4F}, stand = 3},
  -- The Safari Zone's stalls and crates
  {of = 'safarizonejohto', blocks = {0x25, 0x27, 0x28, 0x29, 0x2A, 0x2D, 0x2F, 0x30, 0x31, 0x32, 0x38, 0x39, 0x3A, 0xE0, 0xE2, 0xE3, 0xE4, 0xE5, 0xEB, 0xED}, high = 22, float = true},
  {of = 'safarizonejohto', blocks = {0xE1, 0xE9, 0xEA}, high = 11},
  {of = 'safarizonejohto', blocks = {0x33, 0x3B}, stand = 6},
  -- Ilex Forest's shrine, Azalea Town's well
  {of = 'ilexforest', blocks = {0x23, 0x24, 0x25, 0x26, 0x2B, 0x2C, 0x2D}, high = 20},
  {of = 'azaleatown', blocks = {0x58, 0x59, 0x5A, 0x60, 0x61, 0x62, 0x68, 0x69, 0x6A, 0x70, 0x71, 0x72}, high = 9},
  -- Wheat
  {of = 'route38farmland', blocks = {0x81, 0x82, 0x83, 0x89, 0x8A, 0x8B}, high = 9},
  -- The gallery on Bellchime Trail
  {of = 'bellchimetrail', blocks = {0x78, 0x79, 0x7A, 0x7B, 0x7C, 0x7D, 0x7E, 0x80, 0x81, 0x82, 0x83, 0x84, 0x85, 0x86, 0x88, 0x8E, 0xDF, 0xE7, 0xEF}, high = 34},
  -- The railway over Route 32
  {of = 'route32', blocks = {0x68, 0x6B, 0x6C, 0x6D, 0x70, 0x73, 0x74, 0x75, 0x78, 0x7B, 0x7C, 0x7D, 0x80, 0x83, 0x84, 0x85, 0x8B, 0x8C, 0x8D, 0x91, 0x92, 0x93, 0x94, 0x9A, 0x9B, 0x9C, 0x9D, 0xA2, 0xA3}, high = 48, lift = 24},
  -- Goldenrod City's rails that run north and south, Violet City's bridges
  {of = 'goldenrod', blocks = {0x98, 0x9A, 0xA8, 0xAA, 0xC4, 0x163}, high = 10, bare = {0x7b7b84}},
  {of = 'violetcity', blocks = {0x05, 0x07, 0x0D, 0x0F, 0x37, 0x3D, 0x3E, 0x3F, 0x45, 0x46, 0x47, 0x4F, 0x56, 0x57}, high = 5,
    ground = {['violetcity 5'] = 'violetcity 9', ['violetcity 7'] = 'violetcity 9', ['violetcity 69'] = 'violetcity 9', ['violetcity 70'] = 'violetcity 9',
      ['violetcity 61'] = 'johtogeneral 422', ['violetcity 62'] = 'johtogeneral 422', ['violetcity 55'] = 'johtogeneral 465',
      ['violetcity 63'] = 'johtogeneral 465', ['violetcity 71'] = 'johtogeneral 465', ['violetcity 79'] = 'johtogeneral 465',
      ['violetcity 86'] = 'johtogeneral 0', ['violetcity 87'] = 'johtogeneral 0'}},
  -- The roof of the Department Store
  {of = 'shoprooftop', blocks = {0xD7, 0x111}, under = 'sky'},
  {of = 'shoprooftop', blocks = {0xB8, 0xB9, 0xDD, 0xC8, 0xC1, 0xD0, 0xC2, 0xD2, 0xD8, 0xDA, 0xD1, 0xD9,
    0x108, 0x109, 0x12D, 0x110, 0x118, 0x120, 0x122, 0x128, 0x12A, 0x121, 0x129}, model = 'edge',
    under = {'shoprooftop 56', ['shoprooftop 184'] = 'sky', ['shoprooftop 185'] = 'sky', ['shoprooftop 221'] = 'sky',
      ['shoprooftop 264'] = 'sky', ['shoprooftop 265'] = 'sky', ['shoprooftop 301'] = 'sky'}},
  {of = 'shoprooftop', blocks = {0x08, 0xC3, 0xBB, 0x113, 0x10B, 0x74, 0x75, 0x76, 0x7C, 0x7D, 0x7E}, model = 'front', under = 'sky'},
  {of = 'shoprooftop', blocks = {0xA5, 0xAD}, model = 'drinks', under = 'shoprooftop 56'},
  {of = 'shoprooftop', blocks = {0xE3}, model = 'bin', under = 'shoprooftop 56'},
  {of = 'johtobuilding', blocks = {516, 517}, model = 'bench', under = 'shoprooftop 56'},
  {of = 'shoprooftop', blocks = {0xBA, 0x62, 0xA2, 0xA6}, also = {'johtobuilding 518', 'johtobuilding 519', 'johtobuilding 496', 'johtobuilding 506',
    'johtobuilding 504', 'johtobuilding 508', 'johtobuilding 509', 'johtobuilding 507'}, model = 'well',
    under = {'shoprooftop 56', ['johtobuilding 496'] = false, ['johtobuilding 506'] = false, ['johtobuilding 504'] = false,
      ['shoprooftop 98'] = false, ['shoprooftop 162'] = false, ['shoprooftop 166'] = false}},
  {of = 'shoprooftop', blocks = {0xFB, 0x103, 0x19, 0x1A, 0x21, 0x22}, model = 'stairs',
    under = {false, ['shoprooftop 251'] = 'shoprooftop 56', ['shoprooftop 259'] = 'shoprooftop 56'}},
  -- The stools and railings in Olivine's port
  {of = 'portindoor', blocks = {0x06}, high = 7},
  {of = 'portindoor', blocks = {0x84, 0x85, 0x86, 0x8D, 0x8E}, stand = 3, high = 12, bare = {0x949c9c, 0x6b7373, 0xb5bdbd}},
}
