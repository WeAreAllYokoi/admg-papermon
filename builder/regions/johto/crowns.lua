-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Trees with a shape of their own, and log posts, by the block at the top left of each. `at` is its tileset and number, `rows` the blocks of the same tileset its
-- leaves are painted on, `leaves` the part of that picture they fill: left, top, width and height in pixels. `x` and `z` are where the trunk
-- stands, in blocks from the corner of `at`. `size` and `high` scale the tree, `sink` lowers it.
-- `falls` is the kind of what comes off it (S.petals). blocks.lua says what the ground there is.
local function spruce(at, x, z, rows, leaves, size, high, sink)
  return {at = 'mahoganytown ' .. at, x = x, z = z, rows = rows, leaves = leaves, size = size, high = high, sink = sink, shape = 'pine', green = true}
end
local function maple(at, rows)
  return {at = 'route38farmland ' .. at, x = 1, z = 1.41, rows = rows, leaves = {1, 6, 30, 26}, size = 1.02, high = .95, shape = 'pine', falls = 48}
end
-- A small pointed bush with berries. `leaves` is the block its picture is taken from, if a big tree covers part of its own.
local function bush(at, leaves)
  local n = tonumber(leaves or at:match('%S+$'), 16)
  return {at = at, x = .5, z = .72, rows = {{n}}, leaves = {1, .3, 14, 11.5}, size = .46, high = .36, shape = 'pine', point = .75, turf = true}
end
-- A round tile that runs down Tin Tower's roof
local function ridge(n) return {at = 'powerplantgeneratorroom ' .. n, x = .5, z = .5, rows = {{tonumber(n, 16)}}, size = 1, high = 1, shape = 'ridge'} end
-- A Gym's sign, by the block its foot is on. `top` is the one above it, on the Gym's wall.
local function sign(at, top)
  return {at = at, x = .5, z = .42, rows = {{top}, {tonumber(at:match('%S+$'), 16)}}, size = 1, high = 1, shape = 'sign', turf = true}
end
-- Half of a sign that's two blocks wide. `tall` is the row each column of its picture begins at, `low` the one below the board, and
-- `feet` where its foot stands.
local function half(at, top, tall, foot)
  local s = sign(at, top)
  s.tall, s.low, s.feet = tall, 21, {foot}
  return s
end
-- Posts of sawn logs: where each stands in its block, in pixels
local function logs(at, ...) return {at = at, shape = 'logs', spots = {...}} end
local one, two = {4, 12}, {12, 12}
return {
  -- The trees that stand in the Lake of Rage
  spruce('88', 1, 1.3, {{0x88, 0x89}, {0x90, 0x91}}, {4, 2, 24, 22}, .8, .72, .55),
  spruce('8E', 1.32, 1.1, {{0x8E, 0x8F}, {0x96, 0x97}}, {12, 10, 18, 17}, .62, .6, .5),
  spruce('B2', .8, .7, {{0xB2, 0xB3}, {0xBA, 0xBB}}, {4, 2, 18, 17}, .62, .6, .5),
  spruce('8C', .7, 1.1, {{0x8C, 0x8D}, {0x94, 0x95}}, {2, 10, 18, 17}, .62, .6, .5),
  -- Single trees in autumn
  maple('50', {{0x48, 0x49}, {0x50, 0x51}}),
  maple('68', {{0x60, 0x61}, {0x68, 0x69}}),
  -- Cherrygrove City's cherry trees
  {at = 'cherrygrovecity 3B', x = 1, z = 2.2, rows = {{0x3B, 0x3C}, {0x43, 0x44}}, leaves = {2, 2, 28, 24}, size = .92, high = .72, shape = 'round', falls = 47},
  {at = 'cherrygrovecity 23', x = 1, z = 2.2, rows = {{0x23, 0x24}, {0x2B, 0x2C}}, leaves = {2, 2, 28, 24}, size = .92, high = .72, shape = 'round', falls = 47},
  {at = 'cherrygrovecity 3D', x = 1.5, z = 2.5, rows = {{0x3D, 0x3E, 0x3F}, {0x45, 0x46, 0x47}}, leaves = {3, 2, 42, 29}, size = 1.38, high = .92, shape = 'round', falls = 47},
  {at = 'cherrygrovecity D', x = 1.5, z = 2.5, rows = {{0x0D, 0x0E, 0x0F}, {0x15, 0x46, 0x17}}, leaves = {3, 2, 42, 29}, size = 1.38, high = .92, shape = 'round', falls = 47},
  -- Violet City's bonsai on its island
  {at = 'violetcity 4C', x = .94, z = 1.62, rows = {{0x4C, 0x4D}, {0x54, 0x55}}, size = 1, high = 1, shape = 'bonsai'},
  -- Berry bushes
  bush('johtogeneral 5'), bush('johtogeneral 1D7', '5'), bush('johtosouth 5'), bush('johtosouth 1D7', '5'), bush('johtonorthwest 5'),
  bush('johtonorthwest 1D7', '5'), bush('kantogeneral 5'), bush('kantogeneral 1D7', '5'), bush('olivinecity 5C'), bush('route40 5C'),
  bush('johtonortheast 5'), bush('johtonortheast 22A', '5'), bush('johtonortheast 22B', '5'), bush('safarizonejohto FC'), bush('safarizonejohto FE'),
  bush('johtogeneral 1B6', '5'), bush('johtogeneral 1B7', '5'), bush('johtosouth 1B6', '5'), bush('johtosouth 1B7', '5'), bush('johtosouth 22A', '5'),
  bush('johtosouth 22B', '5'), bush('johtonorthwest 1B6', '5'), bush('johtonorthwest 1B7', '5'), bush('johtonorthwest 22A', '5'), bush('johtonorthwest 22B', '5'),
  {at = 'ilexforest 4', x = .5, z = .72, rows = {{4}}, leaves = {1, 0.3, 14, 9.5}, size = .46, high = .36, shape = 'pine', point = .75, turf = true},
  -- The sign of the Ruins of Alph's research centre
  half('ruinsofalphoutside 8E', 0x86, {21, 21, 10, 9, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8}, -3),
  half('ruinsofalphoutside 8F', 0x87, {8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 9, 10, 21, 21}, -2),
  -- The Gyms' signs
  sign('johtosouth 168', 0x160), sign('johtonortheast 168', 0x160), sign('cianwoodcity 18', 0x10), sign('goldenrod 8C', 0x84),
  sign('mahoganytown B', 'johtonortheast 160'), sign('olivinecity 113', 'johtogeneral 160'), sign('violetcity 134', 0xFB),
  sign('ecruteakcity 118', 0x110),
  ridge('86'), ridge('87'), ridge('95'), ridge('C2'), ridge('C5'),
  -- Blackthorn City's dead trees
  {at = 'blackthorn 28', x = 1, z = 2.45, shape = 'bare', size = 1, high = 1},
  -- Log posts along gardens and streets
  logs('bellchimetrail 10', one, two), logs('bellchimetrail C', two), logs('bellchimetrail D', one), logs('bellchimetrail 14', two), logs('bellchimetrail 15', one),
  logs('bellchimetrail 18', {4, 4}, {12, 4}, one, two), logs('bellchimetrail 19', {4, 4}, {12, 4}, one, two),
  logs('johtogeneral 20', one, two), logs('johtogeneral 21', one, two), logs('johtogeneral 1EE', one, two), logs('johtogeneral 1EF', one, two),
  logs('johtonorthwest 20', one, two), logs('johtonorthwest 21', one, two), logs('johtonortheast 20', one, two), logs('johtonortheast 21', one, two),
}
