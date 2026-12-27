-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Regions whose tilesets Papermon doesn't know. A table in regions/<region>/ says what each block is: the FireRed block it stands for,
-- which Papermon's own builder then makes with this region's picture on it. Outdoors and in caves, a block that no table lists is drawn flat. Houses
-- have models of their own, and rooms.lua makes the rest of a room.
--
--   blocks.lua   tileset -> block number -> FireRed's block, as a number (in the pair `main` names) or {pair, number}
--   main.lua     tileset -> the FireRed pair a room or town with it is most like
--   floors.lua   tileset -> block number -> the block whose picture lies under a model that stands there
--   trees.lua    a colour of tree -> its six blocks. In blocks.lua, that colour stands in the place of the FireRed pair.
--   plans.lua    the houses: the blocks of the door, over it and beside it, or one map's own place, and how far the house reaches from there
--   leaves.lua   where the crowns of whole woods lie in their picture
--   houses.lua   the houses' models
--   fixtures.lua models of things in rooms
--   things.lua   single things, rebuilt from their picture (see ../../things.lua)
--   pieces.lua   models for the rows of things.lua that name one
--   crowns.lua   trees with a shape of their own, and log posts
--   rocks.lua    loose rocks in caves that are several lumps, and big rocks on top of cliffs
--   halls.lua    rooms the game calls caves, and what else a room or cave needs told about its blocks
--   station.lua  the Magnet Train's stations
--   mends.lua    single places on a map that can't be built as they are
--   treetops.lua where Pokemon sit on trees
--
-- Blocks nobody has named get numbers from OWN up, because Papermon's rules use nearly every number below, whatever the tileset.
local H = require('host')
local S = {}
local OWN, PRIMARY = 0x400, 640
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function read(name)
  local f = love.filesystem.load('regions/' .. H.region .. '/' .. name .. '.lua')
  return f and f() or {}
end
function S.load(region)
  H.region = region
  S.blocks, S.main, S.floors, S.plans = read('blocks'), read('main'), read('floors'), read('plans')
  S.trees, S.crowns, S.fits = read('trees'), read('crowns'), read('leaves')
  S.models = read('houses')
  S.things = {}
  for _, rule in ipairs(read('things')) do
    for _, n in ipairs(rule.blocks) do S.things[rule.of .. ' ' .. n] = rule end
    for _, name in ipairs(rule.also or {}) do S.things[name] = rule end
  end
  S.rocks, S.mends, S.treetops = read('rocks'), read('mends'), read('treetops')
  S.unknown, S.halls, S.shifted = {}, read('halls'), {}
  S.halls.flat, S.halls.maps = S.halls.flat or {}, S.halls.maps or {}
  S.halls.trims, S.halls.rocky = S.halls.trims or {}, S.halls.rocky or {}
  S.halls.shown, S.halls.dry, S.halls.caps = S.halls.shown or {}, S.halls.dry or {}, S.halls.caps or {}
end
-- Towers and ruins the game calls caves are rooms, with floors and walls and no rock. So is a room it calls a town.
function S.kinds(raw)
  for id, m in pairs(raw) do
    if m.from then S.move(id, m) end
    -- A mod's own map has its rows wherever it likes
    if m.added then S.shifted[id] = true end
    if m.mapType == 4 and S.halls[m.pair:match('__(.+)$')] or S.halls.maps[id] then m.mapType = 8 end
  end
end

-- Where a mod changed a map, what mends.lua, treetops.lua, plans.lua and halls.lua say of its places goes with their squares, to every place
-- they went, and is left out for squares that are gone. A thing or a house also needs its own blocks there. Places past the map's edge stay as far past it.
local PAST = 64
-- For each square a changed map had, the places it has now: {x, y, how far it went east, how far south, whether it has another block}
local function places(m)
  local wide, deep, now = m.was, m.first and m.first.height or m.height, {}
  for z = -PAST, m.height + PAST - 1 do for x = -PAST, m.width + PAST - 1 do
    local u, v = min(max(x, 0), m.width - 1), min(max(z, 0), m.height - 1)
    local from = m.from[v * m.width + u + 1]
    if from > 0 then
      local a, b = (from - 1) % wide, floor((from - 1) / wide)
      -- Past an edge lies what was as far past it before, also where squares were added at that edge or taken off
      if x ~= u then a = x < 0 and x or wide + x - m.width end
      if z ~= v then b = z < 0 and z or deep + z - m.height end
      local key = a .. ' ' .. b
      now[key] = now[key] or {}
      table.insert(now[key], {x, z, x - a, z - b, x == u and z == v and m.changed and m.changed[v * m.width + u + 1]})
    end
  end end
  return now
end
local function copy(q, x0, z0, x1, z1)
  local n = {}
  for k, v in pairs(q) do n[k] = v end
  n[1], n[2], n[3], n[4] = x0, z0, q[3] and x1, q[4] and z1
  return n
end
-- The moves that most of a thing's squares made together, the shortest first
local function moves(now, x0, z0, x1, z1)
  local count, list = {}, {}
  for z = z0, z1 do for x = x0, x1 do
    for _, c in ipairs(now[x .. ' ' .. z] or {}) do if not c[5] then
      local key = c[3] .. ' ' .. c[4]
      if not count[key] then
        count[key] = {n = 0, x = c[3], z = c[4]}
        list[#list + 1] = count[key]
      end
      count[key].n = count[key].n + 1
    end end
  end end
  local out = {}
  for _, c in ipairs(list) do if c.n * 2 > (x1 - x0 + 1) * (z1 - z0 + 1) then out[#out + 1] = c end end
  table.sort(out, function(a, b)
    local p, q = abs(a.x) + abs(a.z), abs(b.x) + abs(b.z)
    if p ~= q then return p < q end
    return a.x < b.x or a.x == b.x and a.z < b.z
  end)
  return out
end
-- Whether one square made that move, with its block
local function went(now, x, z, move)
  for _, c in ipairs(now[x .. ' ' .. z] or {}) do if c[3] == move.x and c[4] == move.z and not c[5] then return true end end
  return false
end
local function moved(now, list, one)
  local out = {}
  for _, q in ipairs(list) do
    local x0, z0, x1, z1 = q[1], q[2], q[3] or q[1], q[4] or q[2]
    if q.courses then
      -- Its first row goes with most of that row's squares
      local cliff, down, best = moved(now, q.courses), {}, 0
      for _, p in ipairs(q.courses) do if p[2] <= q.courses.from and p[4] >= q.courses.from then for x = p[1], p[3] do
        for _, c in ipairs(now[x .. ' ' .. q.courses.from] or {}) do down[c[4]] = (down[c[4]] or 0) + 1 end
      end end end
      for by, n in pairs(down) do if n > (down[best] or 0) or n == down[best] and by < best then best = by end end
      cliff.from = q.courses.from + best
      if #cliff > 0 then out[#out + 1] = {courses = cliff} end
    -- These are one thing each
    elseif one or q.row or q.thing or q.stairs or q.whole or q.foot and not q.level then
      for _, c in ipairs(moves(now, x0, z0, x1, z1)) do out[#out + 1] = copy(q, x0 + c.x, z0 + c.z, x1 + c.x, z1 + c.z) end
    else
      local cells, order = {}, {}
      for z = z0, z1 do for x = x0, x1 do
        for _, c in ipairs(now[x .. ' ' .. z] or {}) do
          -- A height is the ground's, whatever stands on it now. The rest is about the block.
          if not (c[5] and (q.solid or q.free or q.perch or q.fall)) then
            cells[c[1] .. ' ' .. c[2]] = true
            order[#order + 1] = c
          end
        end
      end end
      table.sort(order, function(a, b) return a[2] < b[2] or a[2] == b[2] and a[1] < b[1] end)
      for _, c in ipairs(order) do
        local x, z = c[1], c[2]
        if cells[x .. ' ' .. z] then
          local right, low = x, z
          while cells[right + 1 .. ' ' .. z] do right = right + 1 end
          local function whole(row)
            for u = x, right do if not cells[u .. ' ' .. row] then return false end end
            return true
          end
          while whole(low + 1) do low = low + 1 end
          for v = z, low do for u = x, right do cells[u .. ' ' .. v] = nil end end
          local n = copy(q, x, z, right, low)
          -- The cell it takes its picture from can be gone
          local like = q.like and (now[q.like[1] .. ' ' .. q.like[2]] or {})[1]
          n.like = like and {like[1], like[2]}
          out[#out + 1] = n
        end
      end
    end
  end
  return out
end
function S.move(id, m)
  local now = places(m)
  -- A place modelled whole needs most of every row where it was, with its own blocks. The black round it, block 0, can seem to come from anywhere.
  local deep = m.first and m.first.height or m.height
  S.shifted[id] = deep > m.height
  for z = 0, min(deep, m.height) - 1 do
    local stayed, all = 0, 0
    for i = z * m.width + 1, (z + 1) * m.width do
      local other = m.changed and m.changed[i]
      if other or m.blocks[i] % 1024 ~= 0 then
        stayed, all = stayed + (not other and floor((m.from[i] - 1) / m.was) == z and 1 or 0), all + 1
      end
    end
    if stayed * 2 < all then S.shifted[id] = true end
  end
  if S.mends[id] then S.mends[id] = moved(now, S.mends[id]) end
  if S.treetops[id] then S.treetops[id] = moved(now, S.treetops[id], true) end
  local plans = {}
  for _, p in ipairs(S.plans) do
    if p.map ~= id then plans[#plans + 1] = p
    else
      local x, z = p.x - p.left, p.y - p.deep + 1
      for _, c in ipairs(moves(now, x, z, x + p.wide - 1, p.y)) do
        -- A house is known by its door
        if went(now, p.x, p.y, c) and went(now, p.x, p.y - 1, c) then
          local n = {}
          for k, v in pairs(p) do n[k] = v end
          n.x, n.y = p.x + c.x, p.y + c.z
          plans[#plans + 1] = n
        end
      end
    end
  end
  S.plans = plans
  local rail = S.halls.rail and S.halls.rail[id]
  if rail then
    local c = moves(now, rail[3], rail[1], rail[4], rail[2])[1]
    S.halls.rail[id] = c and {rail[1] + c.z, rail[2] + c.z, rail[3] + c.x, rail[4] + c.x, rail[5]}
  end
end

-- The tileset a block belongs to, and its number in it
local function owner(pair, mid)
  local first, second = pair:match('^(.-)__(.+)$')
  if mid < PRIMARY then return first, mid end
  return second, mid - PRIMARY
end

-- What a block of a tileset pair stands for: a FireRed pair and number, or nothing
local function stands(pair, mid)
  local tileset, number = owner(pair, mid)
  local bank = S.blocks[tileset]
  local entry = bank and bank[number]
  if type(entry) == 'number' then
    local _, second = pair:match('^(.-)__(.+)$')
    return S.main[second] or S.main[tileset] or 'pallet_outdoor', entry
  elseif entry then return entry[1], entry[2] end
end

-- Everything about one map and its neighbours: which FireRed pairs it needs, with this region's pictures in their places
local plan
local function numbers(pair)
  local p = plan.pairs[pair]
  if p then return p end
  p = {pair = {}, mid = {}}
  plan.pairs[pair] = p
  plan.order[#plan.order + 1] = pair
  return p
end
local function look(pair, mid)
  local p = numbers(pair)
  if not p.mid[mid] then
    local home, number = stands(pair, mid)
    if not home then
      -- Each unknown block of any tileset on the map has a number of its own, the same in every pair that has the tileset
      local tileset, n = owner(pair, mid)
      local block = tileset .. ' ' .. n
      if not plan.unknown[block] then
        plan.unknown[block] = OWN + plan.count
        plan.count = plan.count + 1
      end
      home, number = plan.own, plan.unknown[block]
      S.unknown[block] = true
    end
    p.pair[mid], p.mid[mid] = home, number
    plan.sheets[home] = plan.sheets[home] or {}
  end
  -- Later only a block from farther off that nobody has met adds a picture
  if plan.settled and plan.sheets[p.pair[mid]][p.mid[mid]] then return p.pair[mid], p.mid[mid] end
  -- Two blocks can stand for the same one. The one used most gives it its picture, and each cell still shows its own (`placements`).
  local seen = p.count or {}
  p.count = seen
  -- The map itself goes before those round it
  seen[mid] = (seen[mid] or 0) + (plan.first and 1e6 or 1)
  local sheet = plan.sheets[p.pair[mid]]
  local shown = sheet[p.mid[mid]]
  if not shown or shown.count < seen[mid] then sheet[p.mid[mid]] = {pair = pair, mid = mid, count = seen[mid]} end
  return p.pair[mid], p.mid[mid]
end

-- The cliff's blocks in FireRed's numbers
local cliff = {}
for _, n in ipairs({104, 105, 106, 107, 108, 109, 112, 113, 114, 115, 117, 120, 121, 122, 123, 124, 125, 128, 129, 130, 136, 137, 138, 139, 144, 145, 146, 169, 178, 179, 184, 185, 186, 187}) do cliff[n] = true end
local jumps = {[0x38] = {1, 0}, [0x39] = {-1, 0}, [0x3a] = {0, -1}, [0x3b] = {0, 1}}
-- Cliff that the map leaves open and nobody can get to, by the game's own rules for walking. Papermon would take it for low ground.
function S.closed(l, m, inMap)
  local w, h, seen, todo, closed = m.width, floor(#m.blocks / m.width), {}, {}, {}
  local function open(x, y) return x >= 0 and y >= 0 and x < w and y < h and floor(m.blocks[y * w + x + 1] / 1024) % 4 == 0 end
  local function level(x, y) return floor(m.blocks[y * w + x + 1] / 4096) end
  local function kind(x, y) return S.behavior(m.pair, m.blocks[y * w + x + 1] % 1024) end
  local function wet(b) return b >= 0x10 and b <= 0x1b end
  local function add(x, y, e)
    local k = (y * w + x) * 16 + e
    if not seen[k] then
      seen[k], seen[-1 - y * w - x] = true, true
      todo[#todo + 1] = {x, y, e}
    end
  end
  for _, q in ipairs(m.warps) do
    for _, d in ipairs({{0, 0}, {0, 1}, {0, -1}, {1, 0}, {-1, 0}}) do
      local x, y = q.x + d[1], q.y + d[2]
      if open(x, y) or d[1] == 0 and d[2] == 0 and x >= 0 and y >= 0 and x < w and y < h then add(x, y, level(x, y) % 15) end
    end
  end
  if m.connections and next(m.connections) then
    local function edge(x, y) if open(x, y) and level(x, y) <= 3 and level(x, y) ~= 2 then add(x, y, level(x, y)) end end
    for x = 0, w - 1 do edge(x, 0) edge(x, h - 1) end
    for y = 0, h - 1 do edge(0, y) edge(w - 1, y) end
  end
  -- An open cell on the level at which the game draws characters over trees
  function l.raised(x, y) return open(x, y) and level(x, y) == 4 end
  if not todo[1] then return closed end
  local k = 1
  while k <= #todo do
    local x, y, e = unpack(todo[k])
    for way, d in pairs(jumps) do
      local a, b = x + d[1], y + d[2]
      if a >= 0 and b >= 0 and a < w and b < h then
        if kind(a, b) == way then
          if open(a + d[1], b + d[2]) then add(a + d[1], b + d[2], level(a + d[1], b + d[2]) % 15) end
        elseif open(a, b) then
          local t = level(a, b)
          if e == 0 or t == 0 or t == 15 or t == e or wet(kind(a, b)) or wet(kind(x, y)) then add(a, b, t == 15 and e or t) end
        end
      end
    end
    k = k + 1
  end
  for y = 0, h - 1 do for x = 0, w - 1 do
    if open(x, y) and not seen[-1 - y * w - x] and cliff[select(2, look(m.pair, inMap(l, x, y)))] then closed[y * w + x] = true end
  end end
  return closed
end
-- The layout of a map, as Papermon asks for it (host.lua makes the plain one)
function S.layout(l, m)
  local inMap, border = l.midAt, m.border
  if l.pair:find('__cave') then
    -- The block over a cave's door has the top of the hole in its picture. The door brings its own, so plain rock lies there.
    local mid = l.midAt
    function inMap(self, x, y)
      local n = mid(self, x, y)
      return n == 652 and mid(self, x, y + 1) == 660 and 665 or n
    end
    l.midAt = inMap
  end
  local mends = S.mends[l.mapId]
  if mends then
    local mid, coll = l.midAt, l.collAt
    local function mend(x, y, kind)
      for _, q in ipairs(mends) do if q[kind] and x >= q[1] and y >= q[2] and x <= q[3] and y <= q[4] then return q end end
    end
    function inMap(self, x, y)
      local q = mend(x, y, 'row')
      return q and q.row[(x - q[1]) % #q.row + 1] or mid(self, x, y)
    end
    function l:collAt(x, y)
      if mend(x, y, 'free') then return 0 end
      local q = mend(x, y, 'solid')
      return q and (q.solid == true or q.solid[inMap(self, x, y)]) and 7 or coll(self, x, y)
    end
  end
  local below = inMap
  function inMap(self, x, y)
    if not l.tops then
      l.tops = {}
      for _, t in ipairs(S.rocks.tops or {}) do
        local function is(i, j, n)
          local tileset, number = owner(m.pair, below(self, i, j))
          return tileset == t.of and number == t.blocks[n]
        end
        for j = 0, m.height - 2 do for i = 0, m.width - 2 do
          if is(i, j, 1) and is(i + 1, j, 2) and is(i, j + 1, 3) and is(i + 1, j + 1, 4) then
            for k = 0, 3 do l.tops[(j + floor(k / 2)) * m.width + i + k % 2] = {t, first = k == 0} end
          end
        end end
      end
    end
    local top = x >= 0 and x < m.width and l.tops[y * m.width + x]
    return top and PRIMARY + top[1].on or below(self, x, y)
  end
  -- The big rock that has its first block on a cell
  function l:topAt(x, y)
    inMap(self, 0, 0)
    local top = x >= 0 and x < m.width and l.tops[y * m.width + x]
    return top and top.first and top[1]
  end
  if not ({[4] = true, [8] = true, [9] = true})[m.mapType] then
    local coll, closed = l.collAt, nil
    function l:collAt(x, y)
      local c = coll(self, x, y)
      if c ~= 0 or not S.behavior then return c end
      closed = closed or S.closed(self, m, inMap)
      return closed[y * m.width + x] and 7 or c
    end
  end
  local function sea(mid)
    local b = S.behavior(m.pair, mid)
    return b >= 0x10 and b <= 0x15
  end
  -- Past the edge of a map that ends in the sea, the sea goes on, whatever the map's border is
  local function plainMid(self, x, y)
    if x < 0 or y < 0 or x >= m.width or y >= m.height then
      local u, v = max(0, min(x, m.width - 1)), max(0, min(y, m.height - 1))
      local edge = inMap(self, u, v)
      if S.behavior and sea(edge) and not sea(inMap(self, x, y)) then return edge end
    end
    return inMap(self, x, y)
  end
  function l:realAt(x, y) return plainMid(self, x, y) end
  -- A house known by its place has a door with a number that's only its own
  local function placed(x, y)
    local here = plan.places[m]
    return here and x >= 0 and x < m.width and here[y * m.width + x]
  end
  function l:pairAt(x, y)
    if placed(x, y) then return plan.own end
    return (look(m.pair, plainMid(self, x, y)))
  end
  function l:midAt(x, y) return placed(x, y) or (select(2, look(m.pair, plainMid(self, x, y)))) end
  -- What stands on the ground says nothing about its height: the map leaves it at 0
  local plainElev = l.elevAt
  function l:elevAt(x, y, ...)
    local e = plainElev(self, x, y, ...)
    if e ~= 0 or not self:stands(x, y) then return e end
    for far = 1, 4 do
      for _, q in ipairs({{-far, 0}, {far, 0}, {0, far}, {0, -far}}) do
        local a, b = x + q[1], y + q[2]
        if a >= 0 and b >= 0 and a < m.width and b < m.height and not self:stands(a, b) then
          local other = plainElev(self, a, b, ...)
          if other ~= 0 then return other end
        end
      end
    end
    return e
  end
  -- Whether a tree or thing of this region's own stands on a cell
  function l:stands(x, y)
    local tileset, n = owner(m.pair, plainMid(self, x, y))
    return S.floors[tileset] and S.floors[tileset][n] or S.named(tileset .. ' ' .. n)
  end
  function l:floorAt(x, y)
    local mid = plainMid(self, x, y)
    local tileset, number = owner(m.pair, mid)
    local bank = S.floors[tileset]
    local under = bank and bank[number]
    -- A block used on two grounds goes by its neighbour on the left
    if type(under) == 'table' then
      under = x > 0 and select(2, owner(m.pair, plainMid(self, x - 1, y))) == under.beside and under[2] or under[1]
    end
    return under or mid
  end
  l.realPair = m.pair
  -- A room's own rules go by the FireRed pair it's most like
  if m.mapType == 8 or m.mapType == 9 then
    local tileset = m.pair:match('__(.+)$')
    l.pair = S.halls[tileset] ~= 'whole' and S.main[tileset] or 'house'
  end
  return l
end

-- Tile sheets. A FireRed pair's sheet has this region's pictures where the map has blocks for them, and FireRed's own elsewhere.
local function pixels(sheet, mid) return mid % sheet.cols * 16, floor(mid / sheet.cols) * 16 end
function S.sheet(name, plain)
  local wanted = plan and plan.sheets[name]
  if not wanted and name ~= (plan and plan.own) then return plain(name) end
  local base = plain((name == plan.own or S.trees[name]) and plan.base or name)
  -- As many rows as the highest number needs
  local rows = 64
  for number in pairs(wanted or {}) do rows = max(rows, floor(number / 32) + 1) end
  local under, over = love.image.newImageData(512, rows * 16), love.image.newImageData(512, rows * 16)
  under:paste(base.imageData, 0, 0, 0, 0, 512, 512)
  over:paste(base.overImageData, 0, 0, 0, 0, 512, 512)
  local ts = {pair = name, cols = 32, rows = rows, midCount = 32 * rows, slots = {}, quads = {}}
  for i = 0, ts.midCount - 1 do ts.slots[i] = i end
  for number, from in pairs(wanted or {}) do
    local source = plain(from.pair)
    local x, y = pixels(source, from.mid)
    local u, v = pixels(ts, number)
    under:paste(source.imageData, u, v, x, y, 16, 16)
    over:paste(source.overImageData, u, v, x, y, 16, 16)
  end
  ts.imageData, ts.overImageData = under, over
  ts.image, ts.overImage = love.graphics.newImage(under), love.graphics.newImage(over)
  ts.image:setFilter('nearest', 'nearest')
  ts.overImage:setFilter('nearest', 'nearest')
  return ts
end

-- A cell's behavior is its own, not that of the block it stands for
function S.behaviors(plain)
  return setmetatable({}, {__index = function(_, name)
    local wanted = plan and plan.sheets[name]
    if not wanted then return plain[name] end
    return setmetatable({}, {__index = function(_, mid)
      local from = wanted[mid]
      if from then return S.halls.dry[from.pair .. ' ' .. from.mid] and 0 or plain[from.pair][from.mid] end
      return plain[name] and plain[name][mid] or 0
    end})
  end})
end

-- Papermon's files with this region's houses in them. The text it changes has to be there, or the build stops.
function S.source(name, text)
  local function change(old, new)
    local from, to = text:find(old, 1, true)
    assert(from and not text:find(old, to, true), name .. ' has changed')
    text = text:sub(1, from - 1) .. new .. text:sub(to + 1)
  end
  if name == 'furniture.lua' then
    -- The same furniture as FireRed's, before the green wall of Johto's houses
    change('pattern("building","notice"', [[pattern("building","curtained_window","Curtained window",{{0xb8,0xd7},{0xc0,0xd9}},
        {owner="fixtures.lua",art={8,9,24,14},wallpaper={0xa8,0xb0}})
    pattern("building","notice"]])
    change('stack("tv","Television",0x35,{0x3d,0xba,0x11a})', 'stack("tv","Television",0x35,{0x3d,0xba,0x11a,0x28e})')
    change('fitted("oak_lab","clinic_pc","Wall PC terminal",', [[fitted("oak_lab","clinic_pc","Wall PC terminal",{{0x304},{pcScreen},{0x2ff}},{0xa8,0xb0,0xb1})
    fitted("oak_lab","clinic_pc","Wall PC terminal",{{0x304},{pcScreen},{0x2fe}},{0x108,0x110,0x111})
    fitted("oak_lab","clinic_pc","Wall PC terminal",]])
    change('desk","Computer desk",{{0x287,0x20},', [[desk","Computer desk",{{0x287,0xa8},{0x288,0x289},{0x297,0x291}},desk)
    pattern("player_house","desk","Computer desk",{{0x287,0x20},]])
    change('room("house","house_plant","Plant pot",{{0x2ef},{0x2f7}},1)', [[room("house","house_plant","Plant pot",{{0x2ef},{0x2f7}},1)
    room("house","house_plant","Plant pot",{{0x2e9},{0x2f0}},1)]])
    -- Elm's desks, with the window's wall or floor behind them
    change('study(lab,"lab_desk","Computer desk",{{0x6d,0x6e},{0x75,0x76},{0x285,0x286}})', [[study(lab,"lab_desk","Computer desk",{{0x6d,0x6e},{0x75,0x76},{0x285,0x286}})
    study(lab,"lab_desk","Computer desk",{{0x69,0x6e},{0x75,0x76},{0x285,0x286}})]])
    -- The Ruins of Alph's machines, against the plain wall. Johto's have another behavior.
    change('{owner="decor.lua",az=1,beh=0x9e,art=', '{owner="decor.lua",az=1,art=')
    change('panel(lab,0x06d,0x2a6,0x2b6,18)', [[panel(lab,0x06d,0x2a6,0x2b6,18)
    panel(lab,0x069,0x2a6,0x2b6,18)
    panel(lab,0x069,0x2a7,0x2b7,18)]])
    -- The pupils' desks: the same table on another floor
    change('pattern(classroom,"checked_stand"', [[for _,top in ipairs({0x291,0x2ae}) do
        pattern(classroom,"checked_table","Study table",{{top,top+1},{0x2aa,0x2ab}},
            {owner="study.lua",art={0,13,32,19,{{0,1,1,31},{13,15,1,31},{15,18,1,5},{15,18,27,31},{18,19,2,4},{18,19,28,30}}}})
    end
    pattern(classroom,"checked_stand"]])
  end
  if name == 'mansion.lua' then
    -- Olivine's lighthouse has the Pokemon Mansion's walls in purple
    change('0xa4624a,0x8b5239,0xde947b,0xffeebd', '0x4a4aa5,0x3a3a8c,0x847bde,0xffefbd')
    change('0xffb494', '0xada5ff')
    -- A wall along a dark shaft: only its crown shows. Where such a wall steps, its half post stands behind the lower panel.
    change('if id==0x2ef and (g:mid', [[if id>=0x3a8 and id<=0x3aa then
                    crown(P.at(m,g,x,z+2,x,z),0,16)
                    paint[k]=false
                elseif (id==0x29c or id==0x2eb or id==0x2ec) and require("shapes").dark(g,x,z+1) then
                    crown(P.at(m,g,x,z+2,x,z),0,16)
                    cover(x,z)
                elseif (id==0x335 or id==0x336) and caps[g:mid(x,z+1)] then
                    side(P.at(m,g,x,z+2),id==0x335 and 8 or 0,id==0x336 and 8 or 16)
                    paint[k]=false
                elseif id==0x2ef and (g:mid]])
  end
  if name == 'study.lua' then
    change('else\n            notebook(P.at(m,g,x,row,x,row,12.08/16))', 'elseif g:mid(x,z+1)==0x299 then\n            notebook(P.at(m,g,x,row,x,row,12.08/16))')
  end
  if name == 'catalogue.lua' then
    change('{0xea,0xc0,0xda,0xdb,0xdc,0xe2,0xe3,0xfa}', '{0xea,0xc0,0xda,0xdb,0xdc,0xe2,0xe3,0xfa},{0xea,0xb0,0xda,0xdb,0xdc,0xe2,0xe3,0xe4}')
    -- Johto's stairs are left by walking against their side, like a doormat
    change('if rule.beh and rule.beh~=c.beh then return end', 'if rule.beh and rule.beh~=c.beh and not (c.beh>=0x62 and c.beh<=0x65) then return end')
  end
  if name == 'buildings.lua' then
    change('local function footprint', 'require("shapes").houses(plan)\nlocal function footprint')
    -- Where flat roofs touch, their tops meet. A gap between them would show as a spike.
    change('p.roof(.5,W-.5,seam,depth', 'p.roof(0,W,seam,depth')
    change('p.roof(.5,W-.5,1,seam', 'p.roof(0,W,1,seam')
    -- Chimneys stand on the roof they are painted on
    change('else drawBlock(m,p,b) end', 'else drawBlock(m,p,b) end\n    if b.flue then require("shapes").models.flue(p,b) end')
    -- A roof's picture can start lower
    change('local start,body=8,16', 'local start,body=math.max(8,top),16')
    -- A house known by its place may have no door on the street
    change('if match and (grid:behavior(x,z)==0x69', 'if match and (match.placed or grid:behavior(x,z)==0x69')
    -- Pokémon Centers and Marts have Papermon's own model, with the roof in the colours of their own picture
    change('landmark=match.landmark,', 'landmark=match.landmark,shop=match.shop,flue=match.flue,grid=grid,')
    change('kind=b.type,', 'kind=b.type,paint=b.shop and require("shapes").paint(b),')
    change('local paint=red and 0xad272f or 0x315e9d', 'local paint=p.paint and p.paint[1] or red and 0xad272f or 0x315e9d')
    change('local shadow=red and 0x791f34 or 0x294e82', 'local shadow=p.paint and p.paint[2] or red and 0x791f34 or 0x294e82')
    change('local tile=red and 0xcf4f42 or 0x538ec8', 'local tile=p.paint and p.paint[3] or red and 0xcf4f42 or 0x538ec8')
  elseif name == 'outskirts.lua' then
    -- Rock that climbs too slowly to be seen (mends.lua) isn't a cliff past the edge of its map either
    change('        if top-bottom>eps then\n            mask=0', '        if top-bottom>.06 then\n            mask=0')
    change('        if mask==15 then\n', '        if mask==15 then\n            if top-bottom>eps then h={top,top,top,top} end\n')
  elseif name == 'terrain.lua' then
    -- Things rebuilt from their own picture
    change('if c.distant then return end\n    local id=c.mid', [[if c.distant then return end
    if not g.building[g.key(x,z)] and require("shapes").thing(m,g,x,z,function(m,g,x,z,under)
        local own={}
        for k,v in pairs(c) do own[k]=v end
        for k,v in pairs({mid=under.mid,pair=under.pair,beh=under.beh,coll=under.coll}) do c[k]=v end
        local wet=Water.tile(m,g,x,z,c,true)
        for k in pairs({mid=1,pair=1,beh=1,coll=1}) do c[k]=own[k] end
        return wet
    end,module) then return end
    local id=c.mid]])
    change('Walkways.foundation(m,g,b)', 'b.grid=g\n        Walkways.foundation(m,g,b)')
    -- A house stands on the ground that's round it
    change('local ts=g.sources[c.pair]\n            return Art.ground', 'if require("shapes").yard(m,g,x,z,building) then return end\n            local ts=g.sources[c.pair]\n            return Art.ground')
    change('if building.paving then', 'if building.paving and not building.grid then')
    change('return m:floor(x,z,1,1,0,u,v)\n        end\n        return grass(m,g,x,z,1)',
      'return m:floor(x,z,1,1,0,u,v)\n        end\n        if require("shapes").yard(m,g,x,z,building) then return end\n        return grass(m,g,x,z,1)')
    change('    m:stitch(g)\n', '    m:stitch(g)\n    if g.outdoor then require("shapes").tide(m,g,Water) end\n')
  elseif name == 'walls.lua' then
    -- The top of a wall seen from above isn't the wall at a room's back, even where a plant stands behind it
    change('and W.panel(g,x,z,last) then', 'and not require("shapes").coping(g,x,z) and W.panel(g,x,z,last) then')
  elseif name == 'partitions.lua' then
    -- Papermon knows a wall across a room by its bare panels. Johto's have ends, telephones and machines in them.
    change('if #shafts==0 then return end\n    for _,q in ipairs(shafts) do\n        local z=',
      'require("shapes").across(g,mark)\n    if #shafts==0 then return end\n    for _,q in ipairs(shafts) do\n        local z=')
  elseif name == 'motifs.lua' then
    -- A machine at a wall across a room stands in front of it, as at any other wall
    change('elseif not (back and not back.void and back.extent and back.extent.n>0) then',
      'elseif require("shapes").standing(g,x,z-1) or not (back and not back.void and back.extent and back.extent.n>0) then')
  elseif name == 'rubble.lua' then
    change('local broken=heap({', 'require("shapes").lumps=heap\nlocal broken=heap({')
    change('local cluster=clusters[c.cluster]', 'local cluster=require("shapes").heap(g,x,z,heap) or clusters[c.cluster]')
  elseif name == 'landforms.lua' then
    change('if c.bankEdges and Banks.draw(m,g,x,z,c) then return true end', 'if c.bankEdges and Banks.draw(m,g,x,z,c) then require("shapes").lump(m,g,x,z,c,module) return true end')
    change('    elseif id==0x9f or id==0xb7 or id==0xaf then', [[    elseif (id==0x9f or id==0xb7 or id==0xaf) and require("shapes").stone(m,g,x,z,c,module) then return true
    elseif id==0x9f or id==0xb7 or id==0xaf then]])
  elseif name == 'ladders.lua' then
    change('    local u,v=g:sampleOr(c.soil or g.geology.floor,x,z)', [[    local u,v=g:sampleOr(c.soil or g.geology.floor,x,z)
    local own=require("shapes").earth(g,x,z)
    if own then u,v=own.x,own.z end]])
  elseif name == 'cavern.lua' then
    -- A cave's door is a hole in the row of rock it lies in, as it is outdoors. FireRed's has a threshold in front of it.
    change('                elseif c.steps or c.apron then\n', '                elseif require("shapes").hole(c) then c.cliff,c.crag=true,true\n                elseif c.steps or c.apron then\n')
    -- Things in a cave stand on its floor and aren't part of its rock
    change('Steps.plan(g)\n    Plateau.plan(g,stairEdge,loose)', 'local restore=require("shapes").clear(g)\n    Steps.plan(g)\n    Plateau.plan(g,stairEdge,loose)')
    change('if c.outer then Banks.draw(m,g,x,z,c)', [[if not c.outer and require("shapes").thing(m,g,x,z,function(m,g,x,z,under)
                return Water.tile(m,g,x,z,under)
            end,module) then c.trim=true
            elseif c.outer then Banks.draw(m,g,x,z,c)]])
    -- Rocks and cliffs whose picture shows the sea stand in it
    change('if c.plate then Plateau.begin(m,g,c) end', [[require("shapes").wade(m,g,x,z,c,Water)
            if c.plate then Plateau.begin(m,g,c) end]])
    -- The top of a rock whose height is known is ground at that height. Drawn as a wall it would stand on itself.
    change('            elseif c.cliff then', [[            elseif c.plate and c.cliff and not (c.bankEdges or c.mouth or c.panel or c.outlet) then m:floor(x,z,1,1,0,x,z,light)
            elseif c.cliff then]])
    change('    Banks.smooth(m,g)\nend', '    m.floor=nil\n    Banks.smooth(m,g)\n    require("shapes").carve(m,g)\n    require("shapes").footing(g)\n    restore()\nend')
  elseif name == 'strata.lua' then
    -- A cave's door high in a cliff belongs to its own ledge
    change('13/16/g.bankHeight,15/16) end', '13/16/g.bankHeight,15/16,c.bankBase and c.bankBase-(c.plate or 0)) end')
  elseif name == 'interior.lua' then
    change('Partitions.voidEdge or Partitions.edge', 'Partitions.voidEdge or require("shapes").cap() or Partitions.edge')
    change('fill(x-1,z-1,3,3,1)', 'fill(x-1,z-1,3,3,require("shapes").boards(g))')
    -- The lighthouse's lamp room has a house's table and chairs
    change('local home=pair=="player_house" or pair=="house"\n\n', 'local home=pair=="player_house" or pair=="house" or pair=="building__rom_082d4f2c"\n\n')
    -- A hall with cut corners is drawn whole. The Reception Gate has such corners where its halls cross.
    change('if Venues.draw(m,g) or', 'if not require("shapes").crossing() and Venues.draw(m,g) or')
    -- The wall behind a model of ours is plain
    change('g.panel={}', 'g.panel=g.bare or {}')
    change('else room(m,g) end', 'else require("shapes").interior(m,g,room,F,P,module) end')
  elseif name == 'fixtures.lua' then
    -- The window in Johto's houses is painted half a block further left
    change('else curtainedWindow(p,height) end', [[else
            if mount.mid==0xb8 then p=P.at(p.m,g,p.x-.5,p.z,p.u-.5,p.v,p.height) end
            curtainedWindow(p,height)
        end]])
  elseif name == 'league.lua' then
    -- Karen's crystals are Lorelei's ice in grey, on Karen's own floor
    change('local floors={ice_column=0x2a8,', 'local floors={ice_column=require("shapes").halls.crystal[require("shapes").map()] or 0x2a8,')
    change('function draw.ice_column(p)\n', 'function draw.ice_column(p)\n    local grey=require("shapes").halls.crystal[require("shapes").map()]\n')
    change('p:shape(seam,0x318bd5,', 'p:shape(seam,grey and 0x52737b or 0x318bd5,')
    change('p:shape(ice,{body=0x62b4f6,edge=0x7bcdff,front=0xbde6ff},',
      'p:shape(ice,grey and {body=0x7b9ca4,edge=0xb4cdd5,front=0xcddee6} or {body=0x62b4f6,edge=0x7bcdff,front=0xbde6ff},')
    -- The Champion's fangs stand on plain stone in Johto
    change('p:case(.1,7.23,.25,15.9,11.23,15.75,1.8,0xac9441,0xf6ee94)', 'p:case(.1,7.23,.25,15.9,11.23,15.75,1.8,0x8b8b7b,0xdedee6)')
    change('p:case(.12,11.23,.28,15.88,12,15.72,1.82,0xd5c56a,0xf6ee94)', 'p:case(.12,11.23,.28,15.88,12,15.72,1.82,0xbdbdac,0xdedee6)')
    change('dark=0xc58383,lip=0xe6aca4', 'dark=0x94949c,lip=0xdedee6')
    change('function L.draw(m,g,obj)\n', 'L.art=draw\nfunction L.draw(m,g,obj)\n')
    -- Koga's room has plants instead of columns, and the same wall in front
    change('    if not carpet or west==east then return end\n', [[    local own=not first and require("shapes").halls.rail[require("shapes").map()]
    if own then first,last,west,east=unpack(own); carpet=plain[own[5] ] end
    if not carpet or west==east then return end
]])
  elseif name == 'rotunda.lua' then
    change('u,w=x+.76,2.12 end', 'u,w=x+.76,1.7 end')
    change('    for j=z+5,g.z1 do\n        for i=g.x0,g.x1 do\n            local id=g:mid(i,j)\n', [[    if g:mid(x+4,z+1)==0x3ea then for _,i in ipairs({x-2,x-1,right+1,right+2}) do clear(i,z+5) end end
    for j=z+5,g.z1 do
        for i=g.x0,g.x1 do
            local id=g:mid(i,j)
]])
    -- The Champion's stage is wider in Johto and reaches a row further to the front
    change('        if g:mid(i,z+1)==0x3f2 then\n', [[        if g:mid(i,z+1)==0x3ea then
            local p=P.at(m,g,0,0)
            p:light(104,43,60,33,.52,.264,.063)
            p:box(72,0,40.5,136,1.21,81,pewter)
            p:top(72.4,135.6,42,80.7,1.3,72.4,54,63.2,25.8,1.21)
            for j=0,3 do
                local y=1.28-j*.32
                p:box(74,0,80+4*j,134,y-.22,84+4*j,ink)
                p:box(74,y-.22,80+4*j,134,y+.03,84+4*j,gloss)
            end
            for _,dx in ipairs({72,133}) do p:box(dx,0,42,dx+3,2.07,96,pewter) end
        end
        if g:mid(i,z+1)==0x3f2 then
]])
  elseif name == 'shell.lua' then
    -- A room's walls in the colours of their own picture
    change('local t=trims[plan.style]', 'local t=require("shapes").trim(g) or trims[plan.style]')
    change('t.base,0xf8bd8b}', 't.base,t.skirt or 0xf8bd8b}')
  elseif name == 'streets.lua' then
    -- A sign stands on the ground round it
    change('return substrate(m,g,x,z,c)\nend\nreturn Street', 'return not support and require("shapes").ground(m,g,x,z) or substrate(m,g,x,z,c)\nend\nreturn Street')
  elseif name == 'banks.lua' then
    change('    if g.cave and c.void then return end\n', [[    if g.cave and c.void then return end
    if g.cave and require("shapes").hole(c) and g.geology then
        c.bankDoor=true
        return shapes[0x299],g.geology.wall
    end
]])
    change('    if c.warp then\n', '    if c.warp and not c.straight then\n')
    change('        if g.outdoor then hollows(g) end\n    end', '        if g.outdoor then require("shapes").unstone(g) hollows(g) end\n    end\n    require("shapes").level(g,cells)\n    if g.outdoor then require("shapes").raise(g,Water.wet) require("shapes").top(g,Water.wet) end')
    change('    -- Different supports can reach the same patch of unbroken rock.', '    if g.outdoor then require("shapes").even(g,cells) end\n    -- Different supports can reach the same patch of unbroken rock.')
    change('    if g.cave and g.climb then basins(g) end', '    if g.cave then require("shapes").lower(g,cells) end\n    require("shapes").level(g,cells)\n    if g.cave then require("shapes").holes(g,cells) require("shapes").top(g,Water.wet) end\n    if g.cave and g.climb then basins(g) end')
    -- Brown rock that goes on at a cliff's foot isn't sand
    change('and not c.walkToe and Art.margin(g,c)', 'and not c.walkToe and not require("shapes").rocky(g,x,z) and Art.margin(g,c)')
    -- A cave's door in rock that has no height of its own would be stretched by 1/0
    change('if c.bankDoor and g.cave then', 'if c.bankDoor and h<=0 then closeEdges(m,g,x,z,c,edges,first)\n    elseif c.bankDoor and g.cave and not require("shapes").hole(c) then')
    -- Where a cliff's back rises from the sea, the sea's cell draws it, in the colour of the rock next to it
    change('local u,v=g:sampleOr(c.wallRock or c.bankFace,x,z,c.pair)', 'local u,v=g:sampleOr(c.wallRock or c.bankFace,x,z,require("shapes").rock(g,x,z,c))')
    -- At a cliff's foot lies the ground beside it, which can be paving
    change('local gu,gv=Art.groundSample(g,x,z,turf,c.pair)', [[local gu,gv=Art.groundSample(g,x,z,turf,c.pair)
        local own=turf==1 and require("shapes").foot(g,x,z)
        if own then gu,gv=own.x,own.z end]])
    change('u,v=a-x,b-z\n        kind=mid==outer', [[local own=mid==outer and grass and require("shapes").foot(g,x,z)
        if own then a,b=own.x,own.z end
        u,v=a-x,b-z
        kind=mid==outer]])
    change('local a,b=g:sampleOr(0x71,x,z,c.pair)', 'local a,b=g:sampleOr(0x71,x,z,require("shapes").rock(g,x,z,c))')
  elseif name == 'steps.lua' then
    change('    local h=c.plate or 0\n', '    if c.flow then return c.flow(z) end\n    local h=c.plate or 0\n')
    -- Stairs that end halfway down their block, with grass below
    change('if stripe[at]<stripe[at+stride/2] then', 'local whole=n\n    n=require("shapes").treads(function(j) return Art.pixel(ts,t,pixels/2,j) end,at,n,stride)\n    if stripe[at]<stripe[at+stride/2] then')
    -- That grass is ground like the rest
    change('    if last<z+1 then section(', [[    if q.lawn then m:floor(x,last,1,z+1-last,run.low,x,last)
    elseif last<z+1 then section(]])
    change('dark=v*stride/2}', 'dark=v*stride/2,lawn=n<whole}')
  elseif name == 'water.lua' then
    -- A waterfall whose pool is raised but whose upper water isn't higher keeps its own height, and one below a bridge starts at the bridge
    change('elseif lip and lip.water and (lip.plate or 0)>0 then fall=lip.plate end',
      'elseif lip and (lip.water or g:at(x,top).outlet) and (lip.plate or 0)>low then fall,hump=lip.plate or 0,false\n    else fall,hump=low+fall,(lip and lip.plate or 0)<=low end')
    change('local low=pool and pool.plate or 0', 'local low,hump=pool and pool.plate or 0,true')
    -- Whoever surfs up it is as high as the water at their feet (steps.lua). Where the upper water is no higher, they only go over the hump.
    change('g:stand(x,z,y(z+.66))', [[if hump then
        if low>0 then g:at(x,z).flow=function() return low end end
        g:stand(x,z,y(z+.66)-low)
    else g:at(x,z).flow,g.high=y,true end]])
    -- The shore between a border of trees and one of sea has the ground that's under those trees. Papermon's block 8 can stand for a town's paving
    change('local i,j=g:sampleOr(id,x,z,c.pair)\n            i,j=i-x,j-z', 'local i,j=require("shapes").lawn(g,x,z,c.pair,id)\n            i,j=i-x,j-z')
    change('local i,j=g:sampleOr(8,x,z,c.pair)\n        m:floor(x,z,1,1,0,i,j)', 'local i,j=require("shapes").lawn(g,x,z,c.pair,8)\n        m:floor(x,z,1,1,0,i,j)')
    -- Johto's river edge stands for FireRed's pond edge, but has the sea's own blue in its picture
    change('if not t.inland then return end', 'if not t.inland or require("shapes").river(g,x,z) then return end')
  elseif name == 'fieldflora.lua' then
    -- A tree whose trunk something covers. Papermon looks for it in the tree's own tileset only, and Johto's houses, lanterns and stones have others.
    -- The block that covers it is looked up in the tree's tileset: right for the blocks both share, and no other in Johto is taken for a tree by it.
    change('and a.pair==c.pair and b.pair==c.pair\n        and not a.passage and not F.isPine(F.pineId(g,c.pair,a.mid))',
      'and not a.passage and not F.isPine(F.pineId(g,c.pair,a.mid))')
  elseif name == 'canopy.lua' then
    -- Trees with a shape of their own
    change('local pair,id=c.pair,c.mid\n    if c.seaCanopy', 'local pair,id=c.pair,c.mid\n    if Shapes.plant(g,x,z,{place=I.place,grown=grown,pine=evergreen,round=broad,branch=C.branch}) and Shapes.ground(m,g,x,z) then return true end\n    if c.seaCanopy')
    -- Trees have the colour of their own crown and stand on the ground that's there. Papermon's shader turns its leaves (kind 1) greener,
    -- so a crown of another colour is kind 44, which moves the same and keeps its colours (Breeze.cs).
    change('C.pine=pines[1]', [[C.pine=pines[1]
local Shapes=require("shapes")
Shapes.flora=module("fieldflora")
local tinted={}
for i,build in ipairs(pines) do
    tinted[i]=function(m)
        build(m)
        for _,v in ipairs(m.vertices) do if v[9]==1 then v[9]=44 end end
    end
end
local function leaves(g,x,z,pair,over)
    local crown=Shapes.leaves(g,x,z,pair,over)
    local own=Shapes.crown(g,x,z,pair,over)
    return own,Shapes.wood(g,x,z,own,{grown=grown,pine=evergreen,round=broad}) or crown and tinted or pines,crown
end]])
    change('place(g,x+1,z+.41,1.024,1,pair,pines,nil,roofEdge(g,x,z))',
      'local own,forest,crown=leaves(g,x,z,pair)\nplace(g,x+1,z+.41,1.024,1,own,forest,crown,roofEdge(g,x,z))')
    change('place(g,x+1,z+1+.41,1.024,1,c.pair,pines,nil,edge',
      'local own,forest,crown=leaves(g,x,z,c.pair,true)\nplace(g,x+1,z+1+.41,1.024,1,own,forest,crown,edge')
    change('if not bank then Art.ground(m,g,x,z,composite and 0x133 or nil,nil,pair) end',
      'if not bank and (composite or not require("shapes").ground(m,g,x,z)) then Art.ground(m,g,x,z,composite and 0x133 or nil,nil,pair) end')
    -- The big trees of a forest: the shade in their picture is cut off where Papermon has plain ground
    change('if Flora.grove(id) then\n            Art.ground(m,g,x,z)', 'if Flora.grove(id) then\n            if not require("shapes").ground(m,g,x,z) then Art.ground(m,g,x,z) end')
    change('else return false end\n    elseif Flora.safari(pair,id) then', 'elseif not (id>=0x2a6 and id<=0x2b2 and require("shapes").ground(m,g,x,z)) then return false end\n    elseif Flora.safari(pair,id) then')
    change('local u,v=g:swatch(id==0x286 and 3 or 0,3)\n            m:floor(x,z,1,1,0,u,v)',
      'if not require("shapes").ground(m,g,x,z) then\n                local u,v=g:swatch(id==0x286 and 3 or 0,3)\n                m:floor(x,z,1,1,0,u,v)\n            end')
  end
  return text
end
function S.houses(measure)
  local models = S.models
  for _, p in ipairs(S.plans) do
    local door, over, beside
    if p.map then
      local raw = H.raw()[p.map]
      local function at(x, y)
        local mid = raw.blocks[y * raw.width + x + 1] % 1024
        return plan.places[raw][y * raw.width + x] or plan.pairs[raw.pair] and plan.pairs[raw.pair].mid[mid]
      end
      -- A game can leave out the town it stands in
      if raw then door, over, beside = at(p.x, p.y), at(p.x, p.y - 1), p.x > 0 and at(p.x - 1, p.y) or nil end
    else door, over, beside = plan.named(p.door), plan.named(p.over), p.beside and plan.named(p.beside) end
    if door and over then
      local spec = measure(door, over, beside, p.left, p.wide, p.deep, p.split or 34, p.top or 1, p.tail)
      spec.placed = p.map ~= nil or p.free
      -- The numbers are Papermon's for these two kinds of building
      if p.shop then spec.shop, spec[4], spec[5] = p.shop, p.shop == 'centre' and 3 or 2, p.shop == 'centre' and 2 or 1 end
      -- Papermon's own roofs
      for _, roof in ipairs({'slopedEnds', 'levelRoof', 'chimney', 'shoulder', 'landmark', 'flue'}) do spec[roof] = p[roof] end
      if p.model then
        local make = assert(models[p.model], 'no model ' .. p.model)
        spec.structure = function(q, b)
          b.pixel, b.picture = S.pixel(b), S.copied(b)
          return make(q, b, p)
        end
      end
    end
  end
end

-- Where the copy of a whole house's picture lies, in pixels from the corner of `b`
function S.copied(b)
  return function(name)
    local g = b.grid
    g.sources[plan.own] = g.sources[plan.own] or S.tiles.get(plan.own)
    local u, v = g:motif(plan.own, plan.pictures[name])
    assert(u, 'no room for the picture of ' .. name)
    return (u - b.x) * 16, (v - b.z) * 16
  end
end

-- The picture the map has where a house stands, pixel by pixel from its north-west corner
function S.pixel(b)
  local l = H.maps()[H.Map.current].midLayout
  return function(u, v)
    local x, z = b.x + floor(u / 16), b.z + floor(v / 16)
    local ts = S.plain(l.realPair)
    local i, j = pixels(ts, l:realAt(x, z))
    i, j = i + u % 16, j + v % 16
    local r, g, bl, a = ts.overImageData:getPixel(i, j)
    if a < .5 then r, g, bl = ts.imageData:getPixel(i, j) end
    local function n(c) return floor(c * 255 + .5) end
    return n(r) * 65536 + n(g) * 256 + n(bl)
  end
end

-- The colours of a Pokémon Center's or Mart's roof: its front edge, the shadow under that, and its sides. Papermon's own red and blue stay.
function S.paint(b)
  local pixel = S.pixel(b)
  local paint = b.shop == 'centre' and pixel(18, 50) or pixel(4, 40)
  if b.shop ~= 'centre' or paint == 0xad2129 then return end
  local r, g, bl = floor(paint / 65536), floor(paint / 256) % 256, paint % 256
  return {paint, floor(r * .7) * 65536 + floor(g * .75) * 256 + floor(bl * .8), pixel(4, 26)}
end

-- Starts a map: Papermon keeps shapes by tileset and number, and those mean other pictures on the next map
function S.enter(id)
  plan = {pairs = {}, sheets = {}, places = {}, unknown = {}, order = {}, leaves = {}, count = 0, own = 'general__region'}
  local maps = H.maps()
  if maps[id].mapType == 8 or maps[id].mapType == 9 then plan.own = 'building__region' end
  plan.base = S.main[maps[id].pair:match('__(.+)$')] or plan.own == 'general__region' and 'pallet_outdoor' or 'house'
  -- A tileset's block by name: the map's pair that has it and its number there
  function plan.find(block)
    local tileset, number = block:match('^(%S+) (%x+)$')
    number = tonumber(number, 16)
    for _, pair in ipairs(plan.order) do
      local first, second = pair:match('^(.-)__(.+)$')
      if tileset == first and number < PRIMARY then return pair, number end
      if tileset == second then return pair, number + PRIMARY end
    end
  end
  function plan.named(block)
    local pair, mid = plan.find(block)
    return pair and plan.pairs[pair].mid[mid]
  end
  -- Every block of the map and of those round it, so that the sheets are whole before the first is asked for
  local near = {}
  local function all(map)
    local raw = H.raw()[map]
    near[map] = true
    for _, v in ipairs(raw.blocks) do look(raw.pair, v % 1024) end
    for _, v in ipairs(raw.border) do look(raw.pair, v) end
    -- And of the map as the game changes it while it's played
    for _, version in ipairs(raw.versions or {}) do
      for i, v in ipairs(raw.blocks) do look(version.pair or raw.pair, (version.blocks[i] or v) % 1024) end
      for _, v in ipairs(raw.border) do look(version.pair or raw.pair, v) end
    end
  end
  plan.sheets[plan.own] = {}
  for _, p in ipairs(S.plans) do
    local raw = p.map and H.raw()[p.map]
    if raw then
      local cell, number = p.y * raw.width + p.x, OWN + plan.count
      plan.count = plan.count + 1
      plan.places[raw] = plan.places[raw] or {}
      plan.places[raw][cell] = number
      plan.sheets[plan.own][number] = {pair = raw.pair, mid = raw.blocks[cell + 1] % 1024, count = 0}
    end
  end
  plan.first = true
  all(id)
  plan.first = false
  -- Papermon paints a room's walls with blocks the map may not have. Those of this room's own tileset go before FireRed's.
  if plan.own == 'building__region' then
    local pair = H.raw()[id].pair
    local tileset = pair:match('__(.+)$')
    for n, e in pairs(S.blocks[tileset] or {}) do if e == PRIMARY + n then look(pair, e) end end
  end
  for _, e in ipairs(H.Map.computeWorld(maps, id, 4)) do all(e.id) end
  -- The pictures of whole houses, for maps from where one can be seen
  plan.pictures = {}
  for _, p in ipairs(S.models.pictures or {}) do
    if near[p.map] then
      local raw, rows = H.raw()[p.map], {}
      for j, row in ipairs(p.rows) do
        rows[j] = {}
        for i in ipairs(row) do
          rows[j][i] = OWN + plan.count
          plan.count = plan.count + 1
          plan.sheets[plan.own][rows[j][i]] = {pair = raw.pair, mid = p.rows[j][i], count = 0}
        end
      end
      plan.pictures[p.name] = rows
    end
  end
  -- The blocks a tree's leaves are painted on have a number of their own each
  plan.crowns = {}
  for _, tree in ipairs(S.crowns) do
    local tileset = tree.at:match('^%S+')
    if plan.find(tree.at) then
      plan.crowns[tree.at] = tree
      local rows = {}
      for j, row in ipairs(tree.rows or {}) do
        rows[j] = {}
        for i, n in ipairs(row) do
          local pair, mid = plan.find(type(n) == 'string' and n or ('%s %X'):format(tileset, n))
          rows[j][i] = OWN + plan.count
          plan.count = plan.count + 1
          plan.sheets[plan.own][rows[j][i]] = {pair = pair, mid = mid, count = 0}
        end
      end
      plan.leaves[tree] = rows
    end
  end
  S.finish(id)
end

-- Papermon's outdoor ground: the numbers it lays under trees, tall grass and signs
local GRASS = {1, 8, 9, 16, 17}
local CROWN = {{14, 15}, {30, 31}, {38, 39}}
-- The map being built
function S.map() return plan and plan.id or '' end
function S.crossing() return plan and S.halls.crossing[plan.id] end
function S.finish(id)
  plan.settled, plan.id = true, id
  local raw = H.raw()[id]
  -- The ground this map has most of. Where a map has no grass, it lies wherever Papermon would put grass.
  local uses, best = {}, nil
  for _, v in ipairs(raw.blocks) do
    local mid, wall = v % 1024, floor(v / 1024) % 4
    if wall == 0 then
      uses[mid] = (uses[mid] or 0) + 1
      if not best or uses[mid] > uses[best] then best = mid end
    end
  end
  local base = plan.sheets[plan.base] or {}
  plan.sheets[plan.base] = base
  -- Its own grass, if it has any, goes for every one of those numbers
  local own
  for mid in pairs(uses) do
    local pair, number = look(raw.pair, mid)
    for _, n in ipairs(GRASS) do
      if pair == plan.base and number == n and (not own or uses[mid] > uses[own] or uses[mid] == uses[own] and mid < own) then own = mid end
    end
  end
  own = own or best
  if own and plan.own == 'general__region' then
    for _, n in ipairs(GRASS) do
      local shown = base[n]
      if not shown or not uses[shown.mid] or shown.pair ~= raw.pair then base[n] = {pair = raw.pair, mid = own, count = 0} end
    end
  end
  -- Papermon paints some shapes with a block of its own choice, such as a ledge's rock. Where the map doesn't have that block, its tileset can
  -- have this region's picture of it, and that goes before a neighbour's or FireRed's.
  local first, second = raw.pair:match('^(.-)__(.+)$')
  for n, e in pairs(S.blocks[first] or {}) do
    -- A map whose ground is of its second tileset, such as snow, keeps that
    local laid = own and own >= PRIMARY and base[n] and base[n].mid == own and base[n].pair == raw.pair
    if e == n and not laid then
      local shown = (S.halls.shown[second] or {})[n] or n
      local home, number = stands(raw.pair, n)
      local sheet = home and plan.sheets[home]
      -- The map's own blocks count a million each
      if sheet and (not sheet[number] or sheet[number].count < 1e6) then sheet[number] = {pair = raw.pair, mid = shown, count = 0} end
    end
  end
  -- The clean floor Papermon lays under furniture, where this tileset has none
  for n, mid in pairs(S.halls.under[S.map()] or {}) do base[n] = base[n] or {pair = raw.pair, mid = mid, count = 0} end
  -- Trees of another colour
  for name, blocks in pairs(S.trees) do
    local sheet = plan.sheets[name]
    if sheet then
      for number, choices in pairs(blocks) do
        for _, block in ipairs(choices) do
          local pair, mid = plan.find(block)
          if pair then sheet[number] = {pair = pair, mid = mid, count = 0} break end
        end
      end
    end
  end
end

-- The pair whose picture a tree's leaves have: that of its crown, which is the block over its root
function S.crown(g, x, z, pair, over)
  local c = over and g:at(x, z) or g:at(x, z - 1)
  -- A green crown can stand over a root block that shows the top of the next tree, in another colour
  local green = c and S.trees[pair] and (c.mid >= 28 and c.mid <= 31)
  return c and (S.trees[c.pair] or green) and c.pair or pair
end
-- A few leaves or petals that fall from a tree when the breeze reaches it (Petals.cs): kind 47 for a petal, 48 for an autumn leaf.
-- Each is one small face with its colour from the leaf it comes off. All four corners lie on that leaf, and the shader opens it:
-- which corner each one is stands where its normal would.
function S.petals(m, kind)
  local from = {}
  local top, front = 0, 0
  for _, v in ipairs(m.vertices) do if v[9] == 44 then top, front = max(top, v[2]), max(front, v[3]) end end
  for _, v in ipairs(m.vertices) do if v[9] == 44 and v[2] > top * .4 and v[3] > front * .35 then from[#from + 1] = v end end
  local n = math.min(10, #from)
  for i = 1, n do
    local v = from[floor((i - .5) / n * #from) + 1]
    local first = #m.vertices
    m:quad({0, 0, 0}, {1, 0, 0}, {1, 1, 0}, {0, 1, 0}, 0, 0, 0, 0, 1.3, nil, kind)
    for k, q in ipairs({{-1, 1}, {1, 1}, {1, -1}, {-1, -1}}) do
      local w = m.vertices[first + k]
      w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8] = v[1], v[2], v[3], v[4], v[5], q[1], q[2], 0
      w[13], w[14], w[15], w[16] = v[13], v[14], v[15], v[16]
    end
  end
end
-- The trees of a wood whose crowns lie otherwise in their picture than FireRed's (leaves.lua)
local woods = {}
function S.wood(g, x, z, crown, tools)
  local l = S.where(g, x, z)
  local name = S.trees[crown] and crown or l and l.realPair and l.realPair:match('^(.-)__')
  local fit = S.fits[name]
  if not fit then return end
  if woods[name] then return woods[name] end
  local out = {}
  for i, phase in ipairs(fit.shape == 'round' and {.1, 1.86, 3.81} or {.1, 2.8, 4.32}) do
    local build = tools.grown(tools[fit.shape], phase)
    local mid, half, first, last = 16, 14, 6, 35.5
    if fit.shape == 'round' then mid, half, first, last = 24, 20.8, .6, 30.8 end
    out[i] = function(m)
      build(m)
      for _, v in ipairs(m.vertices) do
        v[2] = v[2] * (fit.high or 1)
        if v[9] == 1 then
          local row = fit.first + (v[5] * 16 - first) / (last - first) * (fit.last - fit.first)
          local reach = fit.half * (fit.rise and min(1, math.sqrt((row - fit.first + .4) / fit.rise)) or 1)
          v[4], v[5] = (16 + max(-reach, min(reach, (v[4] * 16 - mid) / half * fit.half))) / 16, row / 16
          v[13], v[14], v[15], v[16] = 0, 0, 2, 3
          if S.trees[name] then v[9] = 44 end
        end
      end
      local falls = name == 'general__pink' and 47 or (name == 'general__orange' or name == 'general__yellow') and 48
      if falls then S.petals(m, falls) end
    end
  end
  woods[name] = out
  return out
end
function S.leaves(g, x, z, pair, over)
  return S.trees[S.crown(g, x, z, pair, over)] and CROWN or nil
end
-- Trees from crowns.lua, by the block that's really on the map
local grown = {}
local shaped = setmetatable({}, {__call = function(_, t, tools)
  if grown[t] then return grown[t] end
  local make
  if t.shape == 'sign' then
    -- A board with a round top on two feet. Its front is the picture, column by column, from the row each column begins at.
    function make(m)
      local tall, low, thick, up = t.tall or {6, 4, 3, 2, 2, 1, 1, 1, 1, 1, 2, 2, 3, 4, 6}, t.low or 19, .2, 1.22 / 16
      local ink, pale, base = 0x424a6b, 0xdee6f7, 3 * 1.22 / 16
      for i, row in ipairs(tall) do if row < low then
        local shift = t.tall and 9 or 8.5
        local x0, x1, y = (i - shift) / 16, (i + 1 - shift) / 16, base + (low - row) * up
        local at = #m.vertices
        m:quad({x0, y, 0}, {x1, y, 0}, {x1, base, 0}, {x0, base, 0}, 0, 0, 0, 0, 1, nil, 0)
        for n = at + 1, #m.vertices do
          local v = m.vertices[n]
          v[4], v[5] = v[1] + .5, (low - (v[2] - base) / up) / 16
          v[13], v[14], v[15], v[16] = 0, 0, 1, 2
        end
        m:solid({x1, y, -thick}, {x0, y, -thick}, {x0, base, -thick}, {x1, base, -thick}, ink)
        m:solid({x0, y, -thick}, {x1, y, -thick}, {x1, y, 0}, {x0, y, 0}, pale)
        local left, right = tall[i - 1] or low, tall[i + 1] or low
        if left > row then
          local under = base + (low - left) * up
          m:solid({x0, y, -thick}, {x0, y, 0}, {x0, under, 0}, {x0, under, -thick}, ink)
        end
        if right > row then
          local under = base + (low - right) * up
          m:solid({x1, y, 0}, {x1, y, -thick}, {x1, under, -thick}, {x1, under, 0}, ink)
        end
      end end
      for _, x in ipairs(t.feet or {-5.5, 3.5}) do m:box({x / 16, 0, -thick - .12}, {(x + (t.tall and 5 or 3)) / 16, base, .12}, 0x8494ad) end
    end
  elseif t.shape == 'ridge' then
    -- Half a round tile, a block long, with its picture bent over it
    function make(m)
      local n = 8
      local function pt(i, z)
        local a = i / n * math.pi
        return {-.47 * math.cos(a), .36 * math.sin(a), z}
      end
      for i = 0, n - 1 do
        local at = #m.vertices
        m:quad(pt(i, -.5), pt(i + 1, -.5), pt(i + 1, .5), pt(i, .5), 0, 0, 0, 0, 1, nil, 0)
        for k = at + 1, #m.vertices do
          local v = m.vertices[k]
          v[4], v[5] = v[1] + .5, max(.01, min(.99, v[3] + .5))
          v[13], v[14], v[15], v[16] = 0, 0, 1, 1
        end
        m:triangle({0, 0, .5}, pt(i, .5), pt(i + 1, .5), 0x6b5a42)
      end
    end
  elseif t.shape == 'bonsai' then
    -- A bent trunk with three flat crowns
    function make(m)
      local bark, dark = 0x9c6b42, 0x5a3a21
      tools.branch(m, 0, 0, 0, -.04, .42, 0, .15, .1, 7, bark)
      tools.branch(m, -.04, .36, 0, -.36, .56, .04, .08, .05, 6, dark)
      tools.branch(m, -.04, .42, 0, .3, .8, -.04, .09, .05, 6, bark)
      tools.branch(m, .2, .7, -.04, .06, 1.22, -.08, .06, .04, 6, dark)
      for _, q in ipairs({{-.42, .56, .06, .5, .2}, {.42, .84, -.02, .45, .2}, {.02, 1.3, -.1, .5, .2}}) do
        local n = 10
        local function pt(ring, i)
          local a, up = i / n * 2 * math.pi + ring * .3, ({-.55, .1, .75, 1})[ring]
          local r = ({.55, 1, .62, 0})[ring] * q[4]
          return {q[1] + r * math.cos(a), q[2] + up * q[5], q[3] + r * math.sin(a) * .85}
        end
        for i = 0, n - 1 do
          for ring, colour in ipairs({0x4a5221, 0x738431, 0x9cbd63}) do
            local a, b, c, d = pt(ring, i), pt(ring, i + 1), pt(ring + 1, i + 1), pt(ring + 1, i)
            m:triangle(a, b, d, colour)
            if ring < 3 then m:triangle(b, c, d, colour) end
          end
        end
      end
    end
  elseif t.shape == 'bare' then
    function make(m)
      local bark, dark = 0x8c6b42, 0x5a4229
      for i = 0, 5 do
        local a = i * 1.047 + .3
        tools.branch(m, .52 * math.sin(a), 0, .4 * math.cos(a), .12 * math.sin(a), .34, .12 * math.cos(a), .06, .12, 5, dark)
      end
      tools.branch(m, 0, 0, 0, .02, .95, 0, .27, .2, 8, bark)
      tools.branch(m, .02, .95, 0, .1, 1.75, -.02, .2, .13, 8, bark)
      tools.branch(m, .1, 1.75, -.02, .06, 2.15, 0, .13, .08, 7, bark)
      tools.branch(m, 0, .9, 0, -.42, 1.4, .06, .13, .1, 6, bark)
      tools.branch(m, -.42, 1.4, .06, -.46, 1.85, .06, .1, .05, 6, bark)
      tools.branch(m, .08, 1.35, 0, .48, 1.7, .04, .1, .07, 6, bark)
      tools.branch(m, .48, 1.7, .04, .56, 2, .04, .07, .03, 5, bark)
    end
  else
    local build = tools.grown(tools[t.shape], .1)
    local left, top, wide, high = t.leaves[1], t.leaves[2], t.leaves[3], t.leaves[4]
    -- Where Papermon's own leaves lie in its picture of such a tree: the middle, half the width, the first and last row
    local mid, half, first, last = 16, 14, 6, 35.5
    if t.shape == 'round' then mid, half, first, last = 24, 20.8, .6, 30.8 end
    function make(m)
      build(m)
      for _, v in ipairs(m.vertices) do
        if v[9] == 1 then
          local down = (v[5] * 16 - first) / (last - first)
          -- A pointed crown is narrow at its top
          local reach = wide / 2 * (t.point and max(.12, min(1, down / t.point)) or 1)
          v[4] = (left + wide / 2 + max(-reach, min(reach, (v[4] * 16 - mid) / half * wide / 2))) / 16
          v[5] = (top + down * high) / 16
          v[13], v[14], v[15], v[16] = 0, 0, #t.rows[1], #t.rows
          if not t.green then v[9] = 44 end
        end
      end
      if t.falls then S.petals(m, t.falls) end
    end
  end
  grown[t] = make
  return make
end})
function S.rock(g, x, z, c)
  for _, q in ipairs({{0, 1}, {-1, 0}, {1, 0}, {0, -1}}) do
    local n = g:at(x + q[1], z + q[2])
    if n and n.pair == 'general__grey' then return n.pair end
  end
  return c.pair
end
function S.cap() return S.halls.caps[S.map()] end
function S.trim(g) return S.halls.trims[g.def.midLayout.realPair:match('__(.+)$')] end
-- A round body with its picture projected on it from the front, so that it moves when the game animates its tiles. `rings` go up: radius,
-- height, and the row of the picture there. `cx` and `cz` are its middle, `u` the picture's middle column.
function S.pictured(p, cx, cz, u, rings)
  local n = 14
  local function at(r, i)
    local a = i / n * 2 * math.pi
    return p:pt(cx + r[1] * math.sin(a), r[2], cz + r[1] * math.cos(a)), p.u + (u + r[1] * .96 * math.sin(a)) / 16, p.v + (r[3] + .5) / 16
  end
  for k = 1, #rings - 1 do
    for i = 0, n - 1 do
      local a, au, av = at(rings[k + 1], i)
      local b, bu, bv = at(rings[k + 1], i + 1)
      local c, cu, cv = at(rings[k], i + 1)
      local d, du, dv = at(rings[k], i)
      p.m:tri(a, b, c, au, av, bu, bv, cu, cv, 1.06, nil, 0)
      p.m:tri(a, c, d, au, av, cu, cv, du, dv, 1.06, nil, 0)
    end
  end
end
-- How many of a stair's treads are painted before the grass begins
function S.treads(pixel, at, n, stride)
  for k = 0, n - 1 do
    local c = pixel(at + k * stride)
    local r, green, b = floor(c / 65536), floor(c / 256) % 256, c % 256
    -- Grass above the stairs doesn't end them
    if green > r + 20 and green > b + 10 then return k > 0 and k or n end
  end
  return n
end
-- Whether a block's own picture has the open sea's blue in it
function S.river(g, x, z)
  local T = S.maker
  local pair, mid = T.block(g, x, z)
  if not pair then return false end
  local sea, own = T.picture(pair, 299)[17], T.picture(pair, mid)
  for i = 0, 255 do if own[i] == sea then return true end end
  return false
end
-- A thing's row in the table, or the one that holds on this map alone
function S.named(name)
  local own = plan and S.halls.folded[plan.id]
  return S.things[name] or own and own[name]
end
function S.standing(g, x, z)
  local tops = S.halls.cross[g.def.midLayout.realPair:match('__(.+)$')]
  local pair, mid = S.maker.block(g, x, z)
  return tops and pair and tops[mid]
end
function S.across(g, mark)
  local tops = S.halls.cross[g.def.midLayout.realPair:match('__(.+)$')]
  for z = g.z0 + 1, tops and g.z1 - 1 or g.z0 do for x = g.x0, g.x1 do
    local pair, mid = S.maker.block(g, x, z)
    local behind = pair and tops[mid] and g:at(x, z - 1)
    if behind and not behind.void and behind.extent and behind.extent.n == 256 then
      if not mark(x, z) then g:at(x, z).crossWall = true end
      -- What's painted on the wall is a thing of its own in front of it
      if type(tops[mid]) == 'table' then
        for n, block in ipairs(tops[mid]) do g.panel[g.key(x, z + n - 1)] = S.number(g, block) end
      end
    end
  end end
end
function S.interior(m, g, room, F, P, module)
  S.maker = S.maker or require('things')(S, H, owner)
  S.rooms = S.rooms or require('rooms')(S, H, S.maker)
  S.parts = P
  if S.pieces == nil then local f = read('pieces') S.pieces = type(f) == 'function' and f(module) or false end
  if not S.fixtures then
    local tools
    S.fixtures, tools = read('fixtures')(F, module)
    S.scenes = {}
    for tileset, name in pairs(S.halls.scenes or {}) do S.scenes[tileset] = read(name)(F, P, module, S.maker, tools) end
  end
  -- A place modelled whole
  local scene = S.scenes[g.def.midLayout.realPair:match('__(.+)$')]
  if scene and not S.shifted[S.map()] then return scene(m, g) end
  return S.rooms.draw(m, g, room)
end
-- The floor of a house: the light boards that go with the green wall, or FireRed's
function S.boards(g)
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do if g:mid(x, z) == 0xa9 then return 0xa9 end end end
  return 1
end
-- Whether a cell's picture is all black
function S.dark(g, x, z)
  local c = g:at(x, z)
  if not c or c.void then return true end
  local pair, mid = S.maker.block(g, x, z)
  local p = pair and S.maker.picture(pair, mid)
  if S.halls.pit[select(3, S.maker.block(g, x, z))] then return true end
  for i = 0, p and 255 or -1 do if p[i] ~= 0 then return false end end
  return true
end
-- Whether nobody has said what the block of a cell is
function S.unnamed(g, x, z)
  local pair, mid = S.maker.block(g, x, z)
  return pair and not stands(pair, mid)
end
function S.coping(g, x, z)
  local _, _, name = S.maker.block(g, x, z)
  return name and S.halls.coping[name]
end
function S.rocky(g, x, z)
  local _, _, name = S.maker.block(g, x, z)
  return name and S.halls.rocky[name]
end
-- The number Papermon knows a block of this map's own tileset by
function S.number(g, n)
  return select(2, look(g.def.midLayout.realPair, PRIMARY + n))
end
-- Whether a block in a cave shows the water of the open sea round it
local function awash(g, x, z)
  g.awash = g.awash or {}
  local pair, mid, name = S.maker.block(g, x, z)
  if not pair then return end
  local e = g.awash[mid]
  if e == nil then
    e = false
    local a, b = S.maker.picture(pair, mid), S.maker.picture(pair, 299)
    local n = 0
    for i = 0, 255 do if a[i] == b[i] then n = n + 1 end end
    e = n > 16 and n < 250 and name:match('^%S+')
    g.awash[mid] = e
  end
  return e
end
-- Whether a block is nothing but the open sea
function S.sea(pair, mid)
  local a, b = S.maker.picture(pair, mid), S.maker.picture(pair, 299)
  for i = 0, 255 do if a[i] ~= b[i] then return false end end
  return true
end
local heaps = {}
function S.heap(g, x, z, make)
  local _, _, name = S.maker.block(g, x, z)
  local rows = name and S.rocks[name]
  if not rows then return end
  heaps[rows] = heaps[rows] or make(rows)
  return heaps[rows]
end
-- The nearest ground of the cave that a cell's own picture shows: rock, sand or earth
local colours, shared
function S.earth(g, x, z)
  local pair, mid = S.maker.block(g, x, z)
  if not pair then return end
  local has = colours(g, pair .. ' ' .. mid, x, z)
  for far = 1, 4 do
    local most, found = 0, nil
    for j = z - far, z + far do for i = x - far, x + far do
      local c = max(abs(i - x), abs(j - z)) == far and i >= g.x0 and i <= g.x1 and j >= g.z0 and j <= g.z1 and g:at(i, j)
      if c and not c.void and not c.steps and not c.ladder and (c.coll == 0 or c.coll == 0x2b) then
        local p, n = S.maker.block(g, i, j)
        if p and not awash(g, i, j) then
          local own = colours(g, p .. ' ' .. n, i, j)
          local score = shared(own, has) >= 190 and shared(has, own) or 0
          -- Straight beside it counts for more than across a corner
          if score >= 8 and (i == x or j == z) then score = score + 40 end
          if score > max(most, 7) then most, found = score, {x = i, z = j} end
        end
      end
    end end
    if found then return found end
  end
end
-- The same outdoors, where the map's own tileset paves the ground
function S.foot(g, x, z)
  local at = g.outdoor and S.earth(g, x, z)
  if not at then return end
  local _, mid, name = S.maker.block(g, at.x, at.z)
  return mid and mid >= PRIMARY and not name:find('^johto%l+ ') and at or nil
end
-- Stones and ladders lie on the ground their own picture shows, as high as the path beside them
function S.bed(m, g, x, z, c)
  if not c.plate then
    for _, q in ipairs({{0, 1}, {-1, 0}, {1, 0}, {0, -1}}) do
      local n = g:at(x + q[1], z + q[2])
      -- A path of bare rock has its height as the rock's
      if n and (n.coll == 0 or n.coll == 0x2b) and n.cliff and n.bankBase then c.plate = n.bankBase + (n.bankRise or n.lowBank or g.bankHeight or 0) break end
    end
    -- One in the middle of others lies as high as they do
    local seen, todo = {[c] = true}, {{x, z}}
    while c.stone and not c.plate and todo[1] do
      local at = table.remove(todo, 1)
      for _, q in ipairs({{0, 1}, {-1, 0}, {1, 0}, {0, -1}}) do
        local i, j = at[1] + q[1], at[2] + q[2]
        local n = g:at(i, j)
        if n and n.stone and not seen[n] then
          seen[n], todo[#todo + 1] = true, {i, j}
          c.plate = c.plate or n.plate
        end
      end
    end
  end
  local at = not awash(g, x, z) and S.earth(g, x, z)
  if not at then return end
  local plain = m.floor
  function m.floor(self, X, Z, w, d, y, u, v, ...)
    return plain(self, X, Z, w, d, y, u and u - floor(u) + at.x, v and v - floor(v) + at.z, ...)
  end
end
S.awash = awash
local function rock(g, c)
  if c.cliff and c.bankBase then return c.bankBase + (c.bankRise or c.lowBank or g.bankHeight or 0) end
end
-- A big rock on top of a cliff (rocks.lua)
function S.tor(m, g, x, z, top, high, module)
  g.tors = g.tors or {}
  if g.tors[top] == nil then
    g.tors[top] = false
    local function is(i, j, number)
      return i <= g.x1 and j <= g.z1 and select(3, S.maker.block(g, i, j)) == top.of .. ' ' .. number
    end
    for _, w in ipairs(top.wears) do
      for j = g.z0, g.z1 do for i = g.x0, g.x1 do
        if not g.tors[top] and is(i, j, w[1]) and is(i + 1, j, w[2]) and is(i, j + 1, w[3]) and is(i + 1, j + 1, w[4]) then g.tors[top] = {i, j} end
      end end
    end
  end
  local at = assert(g.tors[top], 'no picture for a rock on a cliff')
  S.pieces[top.model](module('parts').at(m, g, x, z, at[1], at[2], high), {x0 = x, z0 = z, cells = {{x, z}}}, function() return top.of .. ' ' .. top.wears[1][1] end)
end
-- What stands on a cliff: a rock, or the wooden sign beside the Burned Tower
local lump
function S.lump(m, g, x, z, c, module)
  if c.outer or c.void then return end
  local l, a, b = S.where(g, x, z)
  local top = l and l.topAt and l:topAt(a, b)
  if top then
    -- The plain rock in the middle of a cliff isn't marked as one
    return S.tor(m, g, x, z, top, c.bankBase and c.bankBase + (c.bankRise or c.lowBank or g.bankHeight or 0) or c.plate or 0, module)
  end
  local _, _, name = S.maker.block(g, x, z)
  local sign = name == 'ecruteakcity 302'
  local high = name and (sign or name:find(' 167$')) and rock(g, c)
  if name and S.rocks[name] then return S.stone(m, g, x, z, c, module, rock(g, c)) end
  if not high then return end
  if sign then
    local mid = c.mid
    c.mid = 3
    module('streets').sign(m, g, x, z, c, high)
    c.mid = mid
    return
  end
  module('rubble')
  lump = lump or S.lumps({{8.4, 8, 14, 17, 8.2, 8, 12, 13}, {4.6, 11.4, 8, 8, 4.6, 12, 6, 5}})
  module('instances').place(g, lump, x, high, z, 1, 1, 1, x, z, 1.04)
end
-- A stone outdoors that wears its own block's picture (rocks.lua)
local loose = {}
function S.stone(m, g, x, z, c, module, high)
  local _, _, name = S.maker.block(g, x, z)
  local rows = name and S.rocks[name]
  if not rows or c.outer or c.void or not high and not S.ground(m, g, x, z, true) then return end
  module('rubble')
  -- On a ledge the cell's own picture has made way for the ledge, so it wears that of another stone
  local u, v = x, z
  if high then
    g.stones = g.stones or {}
    if g.stones[rows] == nil then
      g.stones[rows] = false
      for j = g.z0, g.z1 do for i = g.x0, g.x1 do
        local _, _, other = S.maker.block(g, i, j)
        if other and other ~= name and S.rocks[other] == rows then g.stones[rows] = g.stones[rows] or {i, j} end
      end end
    end
    if g.stones[rows] then u, v = g.stones[rows][1], g.stones[rows][2] end
  end
  loose[rows] = loose[rows] or S.lumps(rows)
  module('instances').place(g, loose[rows], x, high or 0, z, 1, 1, 1, u, v, 1.04)
  return true
end
-- The sea's own colours: strong blue
local function blue(k) return k % 256 > 200 and floor(k / 65536) < 130 and floor(k / 256) % 256 < 150 end
-- Whether a block outdoors is rock with some open sea beside it. A river's bank has a darker blue at its edge.
local function lapped(g, x, z)
  g.lapped = g.lapped or {}
  local pair, mid = S.maker.block(g, x, z)
  if not pair then return end
  -- A neighbouring map's tilesets can have another block of the same number
  local key = pair .. ' ' .. mid
  local e = g.lapped[key]
  if e == nil then
    local a, b, shades, count = S.maker.picture(pair, mid), S.maker.picture(pair, 299), {}, 0
    for i = 0, 255 do shades[b[i]] = true end
    e = true
    for i = 0, 255 do if blue(a[i]) then
      count = count + 1
      if not shades[a[i]] then e = false end
    end end
    e = e and count > 3 and count < 250
    g.lapped[key] = e
  end
  return e
end
-- A cell of the open sea, whose picture goes under rock that stands in it
local function open(g, Water)
  local from = g.sea
  if from == nil then
    from = false
    local l = g.def.midLayout
    -- Past the map's edge there may be nothing drawn
    for j = 0, l.height - 1 do for i = 0, l.width - 1 do
      if not from and i >= g.x0 and i <= g.x1 and j >= g.z0 and j <= g.z1 then
        local pair, mid, name = S.maker.block(g, i, j)
        if pair and (mid == 299 or name:find(' 170$')) and Water.wet(g:at(i, j).beh) and S.sea(pair, mid) then from = {i, j} end
      end
    end end
    g.sea = from
  end
  return from
end
function S.wade(m, g, x, z, c, Water)
  m.floor = nil
  local rule = S.maker.rule(g, x, z)
  local at = rule and rule.boulder
  if at then
    -- As high as the ground in front of it, or else beside or behind it
    if not rule.level then
      rule.level = 0
      for _, q in ipairs({{0, 2}, {1, 2}, {-1, 1}, {2, 1}, {-1, 0}, {2, 0}, {0, -1}, {1, -1}}) do
        local n = g:at(at[1] + q[1], at[2] + q[2])
        if n and (n.coll == 0 or n.coll == 0x2b) then rule.level = n.plate or rock(g, n) or 0 break end
      end
    end
    c.plate = c.plate or rock(g, c) or rule.level > 0 and rule.level or nil
  end
  if (c.stone or c.ladder) and not c.outer then S.bed(m, g, x, z, c) end
  if c.outer or c.void or c.coll == 0 or Water.wet(c.beh) or S.maker.rule(g, x, z) or not awash(g, x, z) then return end
  local from = open(g, Water)
  if not from then return end
  local plain = m.floor
  function m.floor(self, X, Z, w, d, y, u, v, ...)
    return plain(self, X, Z, w, d, y, u and u - floor(u) + from[1], v and v - floor(v) + from[2], ...)
  end
  local first = #m.vertices + 1
  Water.tile(m, g, x, z, g:at(from[1], from[2]))
  -- Beside a river that lies higher than the ground it's as high as that
  local high
  for _, q in ipairs({{0, -1}, {-1, 0}, {1, 0}, {0, 1}}) do
    local o = g:at(x + q[1], z + q[2])
    if o and Water.wet(o.beh) and o.beh ~= 0x13 and (o.plate or 0) > 0 and (c.bankBase or 0) >= o.plate then high = high or o.plate end
  end
  if high then for i = first, #m.vertices do m.vertices[i][2] = m.vertices[i][2] + high end end
  function m.floor(self, X, Z, w, d, y, ...)
    if math.abs(y or 0) > .05 then return plain(self, X, Z, w, d, y, ...) end
  end
end
-- Whether a cell is a door in a cave's wall
function S.hole(c) return c.beh == 0x60 and c.mid == 660 end
-- It lies in the same course as the rock beside it
function S.holes(g, cells)
  for _, q in ipairs(cells) do
    local c, x, z = unpack(q)
    if S.hole(c) then
      local a, b = g:at(x - 1, z), g:at(x + 1, z)
      local n = a and a.bankBase and a or b and b.bankBase and b
      -- Between two heights it's the one of the floor in front of it
      local path = g:at(x, z + 1)
      local foot = path and (path.bankBase and path.bankBase + (path.bankRise or path.lowBank or g.bankHeight) or path.plate or 0)
      if b and b.bankBase and foot and abs(b.bankBase - foot) < abs(n.bankBase - foot) then n = b end
      if n then c.bankBase, c.bankRise = n.bankBase, n.bankRise end
    end
  end
end
-- Outdoors the sea goes on under a cliff's outer blocks, and the water in their picture is cut out of them as in a cave
function S.tide(m, g, Water)
  local from = open(g, Water)
  if not from then return end
  local any
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = g:at(x, z)
    if c and not c.void and not c.outer and not c.water and not c.reef and c.coll ~= 0 and not Water.wet(c.beh) and not S.maker.rule(g, x, z) and lapped(g, x, z) then
      local level
      for j = -1, 1 do for i = -1, 1 do
        local o = g:at(x + i, z + j)
        if o and o.water and Water.wet(o.beh) then level = level or o.plate or 0 end
      end end
      if level and (c.bankBase or 0) <= level + .01 then
        -- A little lower, as the flat part of the rock's picture lies at the same height
        m:floor(x, z, 1, 1, level - .004, from[1], from[2], 1, 2)
        c.tide, any = true, true
      end
    end
  end end
  if any then S.carve(m, g) end
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = g:at(x, z)
    if c and c.tide then c.water = true end
  end end
end

-- Whoever stands on rock stands on its own top. Papermon puts them a single step above the lowest ground, wherever the rock itself lies.
-- Doors and ledges keep their own height.
function S.footing(g)
  local s = g.survey or g
  for z = s.z0, s.z1 do
    for x = s.x0, s.x1 do
      local c = g:at(x, z)
      if c and c.bankEdges and (c.bankBase or 0) ~= 0 and not (c.plate or c.steps or c.apron or c.deck or c.approach or c.bankDoor)
        and (c.support or g.bankHeight) == g.bankHeight then
        c.plate, c.support = c.bankBase + (c.bankRise or c.lowBank or g.bankHeight), nil
      end
    end
  end
end

-- Cuts the water in the picture of a rock's rounded corner out of the rock, pixel by pixel. The sea lies under it.
function S.carve(m, g)
  if not g.sea then return end
  local list, count = m.indices, #m.indices
  local kept = {}
  -- The part of a polygon on one side of a line: `k` is the coordinate, 4 or 5
  local function cut(poly, k, at, over)
    local out, n = {}, #poly
    for i = 1, n do
      local a, b = poly[i], poly[i % n + 1]
      local p, q = a[k] - at, b[k] - at
      if not over then p, q = -p, -q end
      if p >= 0 then out[#out + 1] = a end
      if p > 0 and q < 0 or p < 0 and q > 0 then
        local f, c = p / (p - q), {}
        for i = 1, 16 do c[i] = a[i] + (b[i] - a[i]) * f end
        out[#out + 1] = c
      end
    end
    return out
  end
  local function add(poly)
    local first = #m.vertices
    if #poly < 3 then return end
    for _, v in ipairs(poly) do m.vertices[#m.vertices + 1] = {unpack(v)} end
    for i = 2, #poly - 1 do for _, k in ipairs({1, i, i + 1}) do kept[#kept + 1] = first + k end end
  end
  for i = 1, count, 3 do
    local a, b, c = m.vertices[list[i]], m.vertices[list[i + 1]], m.vertices[list[i + 2]]
    local whole = true
    if a[9] == 21 or a[9] >= 0 and a[9] ~= 2 and (g.outdoor or max(a[2], b[2], c[2]) > .001) then
      local U, V = m.su / 16, m.sv / 16
      local x = floor((a[4] + b[4] + c[4]) / 3 / m.su + m.ox)
      local z = floor((a[5] + b[5] + c[5]) / 3 / m.sv + m.oz)
      local cell = x >= g.x0 and x <= g.x1 and z >= g.z0 and z <= g.z1 and g:at(x, z)
      if cell and not cell.void and cell.coll ~= 0 and (cell.tide or not g.outdoor and awash(g, x, z)) then
        local pair, mid = S.maker.block(g, x, z)
        local own, sea = S.maker.picture(pair, mid), S.maker.picture(pair, 299)
        local u0, v0 = (x - m.ox) * m.su, (z - m.oz) * m.sv
        local function wet(p, q)
          local k = own[max(0, min(15, q)) * 16 + max(0, min(15, p))]
          return blue(k)
        end
        local l, r = min(a[4], b[4], c[4]), max(a[4], b[4], c[4])
        local t, d = min(a[5], b[5], c[5]), max(a[5], b[5], c[5])
        local p0, p1 = floor((l - u0) / U + .001), math.ceil((r - u0) / U - .001) - 1
        local q0, q1 = floor((t - v0) / V + .001), math.ceil((d - v0) / V - .001) - 1
        if p1 < p0 then p1 = p0 end
        if q1 < q0 then q1 = q0 end
        for q = q0, q1 do for p = p0, p1 do if wet(p, q) then whole = false end end end
        if not whole then
          for q = q0, q1 do
            local row = {a, b, c}
            if q > q0 then row = cut(row, 5, v0 + q * V, true) end
            if q < q1 then row = cut(row, 5, v0 + (q + 1) * V, false) end
            local p = p0
            while p <= p1 and #row > 2 do
              local e, w = p, wet(p, q)
              while e < p1 and wet(e + 1, q) == w do e = e + 1 end
              if not w then
                local run = row
                if p > p0 then run = cut(run, 4, u0 + p * U, true) end
                if e < p1 then run = cut(run, 4, u0 + (e + 1) * U, false) end
                add(run)
              end
              p = e + 1
            end
          end
        end
      end
    end
    if whole then for k = 0, 2 do kept[#kept + 1] = list[i + k] end end
  end
  for i = 1, max(#kept, count) do list[i] = kept[i] end
end
-- A stone that no stairs lead to is ground like any other
function S.unstone(g)
  S.maker = S.maker or require('things')(S, H, owner)
  local s = g.survey or g
  for z = s.z0, s.z1 do for x = s.x0, s.x1 do
    local c = g:at(x, z)
    if c and c.climb and not c.plate and not c.void and c.coll ~= 0 then
      local _, _, name = S.maker.block(g, x, z)
      if name and S.rocks[name] then c.climb = nil end
    end
  end end
end
-- Trees and other things that stand on a terrace lie as high as the ground they touch, if that has one height only
function S.raise(g, wet)
  local s, seen = g.survey or g, {}
  local function low(c, x, z)
    return c and not (c.bankEdges or c.climb or c.plate or c.void or c.steps or c.deck or c.water or c.weld or c.cliff or c.coll == 0 or c.coll == 0x2b)
      and not (g.building and g.building[g.key(x, z)]) and not wet(c.beh)
  end
  for z = s.z0, s.z1 do for x = s.x0, s.x1 do
    local first = g:at(x, z)
    if not seen[first] and low(first, x, z) then
      local queue, k, level, mixed = {{first, x, z}}, 1, nil, false
      seen[first] = true
      while k <= #queue do
        for _, q in ipairs({{0, 1}, {-1, 0}, {1, 0}, {0, -1}}) do
          local i, j = queue[k][2] + q[1], queue[k][3] + q[2]
          local n = i >= s.x0 and i <= s.x1 and j >= s.z0 and j <= s.z1 and g:at(i, j)
          if n and low(n, i, j) then
            if not seen[n] then
              seen[n] = true
              queue[#queue + 1] = {n, i, j}
            end
          elseif n and not n.void and not n.bankEdges and (n.plate or not n.climb) and not n.steps then
            local h = n.plate or 0
            mixed = mixed or level and level ~= h
            level = level or h
          end
        end
        k = k + 1
      end
      if level and level > 0 and not mixed then for _, q in ipairs(queue) do q[1].plate = level end end
    end
  end end
end
-- The height of the highest of these triangles over a place
local function over(vertices, indices, x, z)
  local high
  for i = 1, #indices, 3 do
    local a, b, c = vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]]
    local d = (b[3] - c[3]) * (a[1] - c[1]) + (c[1] - b[1]) * (a[3] - c[3])
    if abs(d) > 1e-6 then
      local s, t = ((b[3] - c[3]) * (x - c[1]) + (c[1] - b[1]) * (z - c[3])) / d, ((c[3] - a[3]) * (x - c[1]) + (a[1] - c[1]) * (z - c[3])) / d
      if s >= 0 and t >= 0 and s + t <= 1 then high = max(high or 0, s * a[2] + t * b[2] + (1 - s - t) * c[2]) end
    end
  end
  return high
end
-- The renderer draws a character's feet this far into its cell
local feet = .78
-- The trees' shapes that `crown` has built, by the function that builds them
local grown = {}
-- How high something has to stand to be seen over the trees at its feet and in front of it. The camera looks down at an angle: what is one
-- cell further south hides as much as what is 1.14 higher. A little less than that puts its feet among the leaves.
local function crown(g, Mesh, x, z)
  local high
  for _, build in ipairs(g.instanceOrder or {}) do
    local shape
    for _, r in ipairs(g.instances[build]) do
      if abs(r[1] - x) < 1.2 and r[3] > z - 1.2 and r[3] < z + 2.6 then
        if not shape then
          shape = grown[build]
          if not shape then
            shape = Mesh.new({getDimensions = function() return 16, 16 end})
            shape.solids = {}
            build(shape)
            shape:join()
            grown[build] = shape
          end
        end
        for south = 0, 1.8, .15 do
          local top = over(shape.vertices, shape.indices, (x - r[1]) / r[5], (z + south - r[3]) / r[7])
          if top and top * r[6] > 1 then high = max(high or 0, r[2] + top * r[6] - 1.14 * south - .2) end
        end
      end
    end
  end
  return high
end
-- Pokemon that the map puts on a roof or a treetop stand on it. mends.lua names the roofs, and treetops.lua the trees.
function S.perches(m, g, Mesh)
  local function perch(x, z, high)
    g.propHeights = g.propHeights or {}
    g.propHeights[g.key(x, z)] = high
    -- A character only gets such a height on a blocked cell, and the map leaves most of these open
    g:at(x, z).coll = 7
  end
  for _, q in ipairs(S.mends[S.map()] or {}) do
    if q.perch then
      for z = q[2], q[4] do for x = q[1], q[3] do
        local high = tonumber(q.perch) or over(m.vertices, m.indices, x + .5, z + feet)
        if high then perch(x, z, high) end
      end end
    end
  end
  for _, q in ipairs(S.treetops[S.map()] or {}) do
    -- One height for the whole place, its highest. A character goes from one cell's height to the next all at once.
    local cells, high = {}, nil
    for z = q[2], q[4] or q[2] do for x = q[1], q[3] or q[1] do
      if not q[3] or g.def.midLayout.raised(x, z) then
        cells[#cells + 1] = {x, z}
        -- One that walks also passes over the tips between the middles of its cells
        local reach = q[3] and .5 or 0
        for south = -reach, reach, .25 do for east = -reach, reach, .25 do
          local top = crown(g, Mesh, x + .5 + east, z + feet + south)
          if top then high = max(high or top, top) end
        end end
      end
    end end
    if high then for _, c in ipairs(cells) do perch(c[1], c[2], high) end end
  end
end
-- Rock whose height mends.lua gives, before the plan works out the rest. Floor among it lies on the ground.
function S.level(g, cells)
  for _, q in ipairs(S.mends[S.map()] or {}) do
    if q.ground then
      for z = q[2], q[4] do for x = q[1], q[3] do
        local c = g:at(x, z)
        if c and not c.void and not c.bankEdges and c.mid ~= 137 and c.beh ~= 0x13 then c.plate = q.ground end
      end end
    end
    if q.fall then
      for z = q[2], q[4] do for x = q[1], q[3] do
        local c = g:at(x, z)
        if c then c.beh, c.outlet = 0x13, true end
      end end
    end
    if q.lift then
      for z = q[2], q[4] do for x = q[1], q[3] do
        local c = g:at(x, z)
        if c and c.beh ~= 0x13 and not c.lifted then
          c.lifted = true
          if not c.bankEdges then c.plate = (c.plate or 0) + q.lift
          elseif (c.bankBase or 0) < q.lift then c.bankBase = (c.bankBase or 0) + q.lift end
        end
      end end
    end
    if q.up then
      for _, k in ipairs(cells) do
        local c, x, z = unpack(k)
        if x >= q[1] and z >= q[2] and x <= q[3] and z <= q[4] and not c.void and c.bankBase and not c['up' .. _G.tostring(q)] then
          c['up' .. _G.tostring(q)] = true
          c.bankBase = c.bankBase + q.up
        end
      end
    end
    if q.courses then
      S.maker = S.maker or require('things')(S, H, owner)
      S.courses = S.courses or read('courses')
      S.courses(g, q.courses, S.maker.block)
    end
    if q.stairs then
      local low, high = unpack(q.stairs)
      local rise = (high - low) / (q[4] - q[2] + 1)
      for z = q[2], q[4] do for x = q[1], q[3] do
        local s = g:at(x, z).steps
        if s then
          s.low = low + (q[4] - z) * rise
          s.high, s.rise = s.low + rise, rise / s.profile.count
        end
        -- Ground above that lies as high as the flight's top is its landing as it is
        local above = z == q[2] and g:at(x, z - 1)
        if above and above.apron and abs((above.plate or 0) - (g:at(x, z).plate or 0) - high) < .01 then above.apron = 0 end
      end end
    end
    if q.straight then
      for _, k in ipairs(cells) do
        if k[2] >= q[1] and k[3] >= q[2] and k[2] <= q[3] and k[3] <= q[4] then k[1].straight = true end
      end
    end
    if q.level then
      for i = #cells, 1, -1 do
        local c, x, z = unpack(cells[i])
        if x >= q[1] and z >= q[2] and x <= q[3] and z <= q[4] and not c.void then
          c.bankRise = q.rise
          -- Rock without height is floor, and nobody stands a step above it
          if q.rise == 0 then c.support = nil end
          if q.wet then c.plate = q.level end
          local name = (q.floor or q.foot) and select(3, S.maker.block(g, x, z))
          if q.floor and (name == 'whirlislands 17' or name == 'whirlislands 1') then
            c.bankBase, c.bankEdges, c.plate = nil, nil, nil
            table.remove(cells, i)
          else c.bankBase = q.foot and q.foot[name] and 0 or q.level end
        end
      end
    end
  end
end
-- The sides of a rock climb one course a cell. Where the ground behind them is no higher than the ground in front, the plan has to come down
-- again somewhere, and it does so in an upright drop between two cells. Here the row climbs one course a cell from both of its ends instead.
-- `apart` in mends.lua leaves rock alone that is many low ledges side by side.
function S.even(g, cells)
  for _, q in ipairs(S.mends[S.map()] or {}) do if q.apart then return end end
  local side = {}
  for _, q in ipairs(cells) do
    local c = q[1]
    local e = c.bankEdges
    if e and c.bankBase and not c.void and not c.steps and not c.deck then
      if e[1] == 'west' and e[3] == 'west' and e[2] == 1 and e[4] == 0 then side[c] = 1
      elseif e[1] == 'east' and e[3] == 'east' and e[2] == 0 and e[4] == 1 then side[c] = -1 end
    end
  end
  local function rise(c) return c.bankRise or c.lowBank or g.bankHeight end
  -- How high a cell is at its eastern (2) or western (4) edge
  local function edge(c, k)
    if not c or c.void or c.deck or c.steps then return end
    local e = c.bankEdges
    if not e or not c.bankBase then return c.plate or 0 end
    return type(e[k]) == 'number' and c.bankBase + e[k] * rise(c) or nil
  end
  local done, plan = {}, {}
  for _, q in ipairs(cells) do
    local c, x, z = unpack(q)
    if side[c] and not done[c] then
      local a, b = x, x
      while side[g:at(a - 1, z)] == side[c] do a = a - 1 end
      while side[g:at(b + 1, z)] == side[c] do b = b + 1 end
      local before, after = g:at(a - 1, z), g:at(b + 1, z)
      local from, to, drop = edge(before, 2), edge(after, 4), false
      -- Only between rock and rock: a ledge ends in an upright edge beside the ground
      local last = before and before.bankEdges and from
      for i = a, b do
        local n = g:at(i, z)
        done[n] = true
        drop = drop or last and math.abs(edge(n, 4) - last) > .2
        last = edge(n, 2)
      end
      drop = drop or to and after.bankEdges and math.abs(to - last) > .2
      -- Only up to open ground. Where rock goes on behind them, it would tear open against the rows beside it.
      -- The top of a rock (0x71) has no edges where one can walk on it, but it's rock all the same.
      local behind = side[c] == 1 and after or before
      if drop and from and to and not behind.bankEdges and behind.mid ~= 0x71 then
        plan[#plan + 1] = {a, b, z, from, to}
      end
    end
  end
  for _, p in ipairs(plan) do
    local a, b, z, from, to = unpack(p)
    local n, h = b - a + 1, g.bankHeight
    local last = from
    for i = a, b do
      local c, k = g:at(i, z), i - a + 1
      local up = side[c] == 1
      -- Up from the foot, and down again to the other side over the last cells
      local next = min(from + h * k, to + h * (n - k))
      if k == n then next = to end
      -- Rock without any slope at all would be drawn as ground
      if math.abs(next - last) < .02 then next = last + (up and .02 or -.02) end
      c.bankBase, c.bankRise, c.raisedToes = up and last or next, up and next - last or last - next, nil
      last = next
    end
  end
end
-- Rock south of a path is seen from above. Where the plan makes it as high as the wall at the back, it would hide the path, so
-- its whole row lies one course above the path instead.
function S.lower(g, cells)
  local want, rows = {}, {}
  for _, q in ipairs(cells) do
    local c, x, z = unpack(q)
    if c.bankEdges and not c.void then
      rows[z] = rows[z] or {}
      rows[z][x] = c
      for far = 0, 12 do
        local n = g:at(x, z - far)
        if not n or n.void then break end
        if not n.bankEdges then
          if far > 0 and (n.coll == 0 or n.coll == 0x2b) then want[c] = n.plate or 0 end
          break
        end
        -- The last row of a path can have the rock's edge in its picture
        if far > 0 and n.coll == 0 and n.bankBase then
          want[c] = n.bankBase
          break
        end
        if n.bankEdges[3] ~= 1 or far > 0 and n.bankEdges[1] ~= 1 and n.bankEdges[1] ~= 'back' then break end
      end
    end
  end
  for _, row in pairs(rows) do
    for x, c in pairs(row) do
      if not (row[x - 1] and row[x - 1].bankEdges[2] == 1 and c.bankEdges[4] == 1) then
        local least, last = want[c], x
        while row[last + 1] and row[last].bankEdges[2] == 1 and row[last + 1].bankEdges[4] == 1 do
          last = last + 1
          local w = want[row[last]]
          if w and (not least or w < least) then least = w end
        end
        for i = x, least and last or x - 1 do
          local n = row[i]
          if n.bankBase and n.bankBase > least + .5 then n.bankBase, n.bankRise = least, nil end
        end
        -- The corners that close the row come down with it
        for _, i in ipairs(least and {x - 1, last + 1} or {}) do
          local n = row[i]
          if n and n.bankBase and n.bankBase + (n.bankRise or 0) > least + .5 then n.bankBase, n.bankRise = min(n.bankBase, least), nil end
        end
      end
    end
  end
end
-- Ground on top of a rock that no stairs lead to lies as high as the rock. All the rock's edges round it face outward; round a room's floor they face in.
function S.top(g, wet)
  local function named(x, z)
    for _, q in ipairs(S.mends[S.map()] or {}) do if q.ground and x >= q[1] and z >= q[2] and x <= q[3] and z <= q[4] then return true end end
  end
  local s, seen = g.survey or g, {}
  local sides = {{0, -1, 1}, {1, 0, 2}, {0, 1, 3}, {-1, 0, 4}}
  for z = s.z0, s.z1 do for x = s.x0, s.x1 do
    local first = g:at(x, z)
    if first and not seen[first] and not first.bankEdges and not first.void then
      local queue, k, open, crests = {{first, x, z}}, 1, false, {}
      seen[first] = true
      while k <= #queue do
        local c, i, j = unpack(queue[k])
        if c.steps or c.ladder or c.climb or c.deck or c.water or c.void or wet(c.beh) or named(i, j) then open = true end
        for _, q in ipairs(sides) do
          local n = g:at(i + q[1], j + q[2])
          if not n then open = true
          elseif n.bankEdges and not n.void then
            local out, into = n.bankEdges[q[3]], n.bankEdges[(q[3] + 1) % 4 + 1]
            if into ~= 0 and out == 0 then open = true end
            local high = out ~= 0 and n.bankBase and n.bankBase + (n.bankRise or n.lowBank or g.bankHeight or 0)
            if high then crests[high] = (crests[high] or 0) + 1 end
          elseif not seen[n] then
            seen[n] = true
            queue[#queue + 1] = {n, i + q[1], j + q[2]}
          end
        end
        k = k + 1
      end
      local crest
      for high, n in pairs(crests) do if not crest or n > crests[crest] or n == crests[crest] and high > crest then crest = high end end
      if crest and not open then for _, q in ipairs(queue) do q[1].plate = crest end end
    end
  end end
end
-- Takes the things out of a cave's rock while Papermon works out its walls
function S.clear(g)
  S.maker = S.maker or require('things')(S, H, owner)
  local kept, s = {}, g.survey or g
  for z = s.z0, s.z1 do for x = s.x0, s.x1 do
    local c = g:at(x, z)
    local rule = c and not c.void and S.maker.rule(g, x, z)
    if rule and rule.boulder then
      -- Under a boulder the ground goes on as it is in front of it, or else beside or behind it
      if rule.path == nil then
        rule.path = false
        for _, q in ipairs({{0, 2}, {1, 2}, {-1, 1}, {2, 1}, {-1, 0}, {2, 0}, {0, -1}, {1, -1}}) do
          local n = g:at(rule.boulder[1] + q[1], rule.boulder[2] + q[2])
          if n and not n.void and (n.coll == 0 or n.coll == 0x2b) and not n.steps and not n.ladder then rule.path = {n.mid, n.coll, n.beh, n.elev, n.extent} rule.beside = {c = n, x = rule.boulder[1] + q[1], z = rule.boulder[2] + q[2]} break end
        end
      end
      if rule.path then
        kept[#kept + 1] = {c, c.coll, c.beh, c.mid, c.elev, c.extent}
        c.mid, c.coll, c.beh, c.elev, c.extent = unpack(rule.path)
      end
    elseif rule then
      kept[#kept + 1] = {c, c.coll, c.beh}
      c.coll, c.beh = 0, 0
    end
  end end
  return function() for _, k in ipairs(kept) do
      k[1].coll, k[1].beh = k[2], k[3]
      if k[4] then k[1].mid, k[1].elev, k[1].extent = k[4], k[5], k[6] end
    end end
end
function S.thing(m, g, x, z, water, module)
  if S.pieces == nil then local f = read('pieces') S.pieces = type(f) == 'function' and f(module) or false end
  S.maker = S.maker or require('things')(S, H, owner)
  return S.maker.draw(m, g, x, z, water, module)
end
function S.plant(g, x, z, tools)
  local l, u, v = S.where(g, x, z)
  if not l or not l.realAt then return end
  local tileset, n = owner(l.realPair, l:realAt(u, v))
  local t = plan.crowns[('%s %X'):format(tileset, n)]
  if not t then return end
  if t.shape == 'logs' then
    shaped.log = shaped.log or function(m)
      tools.branch(m, 0, 0, 0, 0, .62, 0, .2, .19, 9, 0x8c6339)
      -- The sawn end, pale with a dark middle
      local top, rim = .625, {}
      for i = 0, 8 do local a = i * math.pi * 2 / 9 rim[i] = {.19 * math.sin(a), top, .19 * math.cos(a)} end
      for i = 0, 8 do m:triangle({0, top + .02, 0}, rim[i], rim[(i + 1) % 9], 0xdeb573) end
    end
    for _, spot in ipairs(t.spots) do
      local px, pz = x + spot[1] / 16, z + spot[2] / 16
      g:contact(px, pz, .5, .46, .6)
      tools.place(g, shaped.log, px, 0, pz, 1, 1, 1, g.x0, g.z0, 1)
    end
    return
  end
  local a, b = g.x0, g.z0
  if t.rows then
    g.sources[plan.own] = g.sources[plan.own] or S.tiles.get(plan.own)
    a, b = g:motif(plan.own, plan.leaves[t])
    assert(a, 'no room for the leaves of ' .. t.at)
  end
  if t.shape ~= 'ridge' then g:contact(x + t.x, z + t.z, 1.41 * t.size, 1.34 * t.size, .84) end
  tools.place(g, shaped(t, tools), x + t.x, -(t.sink or 0), z + t.z, t.size, t.high, t.size, a, b, 1)
  return t.turf
end
-- The ground a tree stands on is the one most common round it
function S.ground(m, g, x, z, near)
  local turf = not near and S.turf(g, x, z)
  if turf then
    m:floor(x, z, 1, 1, 0, turf.x, turf.z)
    return true
  end
  local uses, best = {}, nil
  for j = -2, 2 do for i = -2, 2 do
    local key = S.open(g, x + i, z + j)
    if key then
      local e = uses[key] or {n = 0, x = x + i, z = z + j}
      uses[key], e.n = e, e.n + (abs(i) + abs(j) == 1 and 3 or 1)
      if not best or e.n > best.n then best = e end
    end
  end end
  -- Deep in a wood there's none near, so the ground is the one most of the map has
  best = best or S.fills(g).most
  if not best then return false end
  m:floor(x, z, 1, 1, 0, best.x, best.z)
  return true
end
-- The map's ground whose colours a cell's own picture shows, such as the grass between the branches of a tree
local shown = {}
function colours(g, key, x, z)
  local own = shown[key]
  if own then return own end
  own = {}
  local pair, mid = S.maker.block(g, x, z)
  local q = S.maker.picture(pair, mid)
  for i = 0, 255 do own[q[i]] = (own[q[i]] or 0) + 1 end
  shown[key] = own
  return own
end
-- How many of a picture's pixels have a colour that's in the other one
function shared(a, b)
  local n = 0
  for colour, count in pairs(a) do if b[colour] then n = n + count end end
  return n
end
function S.turf(g, x, z)
  local pair, mid, name = S.maker.block(g, x, z)
  if not pair then return end
  local fills = S.fills(g)
  g.turfs = g.turfs or {}
  local found = g.turfs[name]
  if found == nil then
    local best, has = 0, colours(g, pair .. ' ' .. mid, x, z)
    for _, key in ipairs(fills) do
      local at = fills[key]
      local own = colours(g, key, at.x, at.z)
      local there, seen = shared(own, has), shared(has, own)
      -- Most of the ground's colours are there, and enough of them to be more than a few leaves alike. The commoner ground wins, since a rare
      -- one can have a branch hanging over it.
      local score = there >= 210 and seen >= 12 and min(seen, 64) * at.n or 0
      if score > best then best, found = score, at end
    end
    g.turfs[name] = found or false
  end
  return found or nil
end
function S.lawn(g, x, z, pair, id)
  local best, most = id == 8 and S.turf(g, x, z), S.fills(g).most
  if id == 8 and not best and most and most.soil > 1 then best = most end
  if best then return best.x, best.z end
  return g:sampleOr(id, x, z, pair)
end
-- The grounds of a map that can cover a surface: each lies somewhere with its own kind, or one of the same colours, on all four sides. The
-- edge of a path doesn't.
function S.fills(g)
  local fills = g.fills
  if fills then return fills end
  fills = {}
  g.fills = fills
  local function soil(key) return tonumber(key:match('%d+$')) < PRIMARY end
  local function covers(key, i, j, spare)
    local lacks = 0
    for _, q in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
      local x, z = i + q[1], j + q[2]
      local other = S.open(g, x, z)
      if not other then lacks = lacks + 1
      elseif other ~= key then
        local a, b = colours(g, key, i, j), colours(g, other, x, z)
        if shared(a, b) < 240 or shared(b, a) < 240 then lacks = lacks + 1 end
      end
      if lacks > spare then return false end
    end
    return true
  end
  local shares = false
  -- Where no grass or earth lies amid its own kind, three sides of it are enough
  for spare = 0, 1 do if not shares then for j = g.z0, g.z1 do for i = g.x0, g.x1 do
    local key = S.open(g, i, j)
    if key and (spare == 0 or soil(key)) and (fills[key] or covers(key, i, j, spare)) then
      shares = shares or spare == 0 and soil(key) and S.where(g, i, j) == g.def.midLayout
      if not fills[key] then
        fills[key] = {x = i, z = j, n = 0, own = S.where(g, i, j) == g.def.midLayout,
          -- Grass and earth, which all of the outdoors shares, before a town's own paving
          soil = soil(key) and 1000 or 1}
        fills[#fills + 1] = key
      end
      local e = fills[key]
      -- The map's own ground comes before a neighbour's
      e.n = e.n + (e.own and 100 or 1) * e.soil
      if not fills.most or e.n > fills.most.n then fills.most = e end
    end
  end end end end
  return fills
end
-- Sand: a beach's, and where it keeps one's footprints
local dry = {[0x21] = true, [0x17] = true, [0x25] = true}
-- The block of a cell one can walk on, by name, or nothing. Its picture lies at its own place on the map's sheet.
function S.open(g, x, z)
  if x < g.x0 or x > g.x1 or z < g.z0 or z > g.z1 then return end
  local c = g:at(x, z)
  -- 0x2b with behavior 8 is ground where wild Pokemon appear, such as a forest's floor
  if not c or c.void or not (c.coll == 0 and (c.beh == 0 or dry[c.beh]) or c.coll == 0x2b and c.beh == 8) or g.building[g.key(x, z)] then return end
  -- A hidden path can lead through trees
  if c.coll == 0 and S.flora and (S.flora.isPine(c.mid) or S.flora.inForest(c.pair, c.mid)) then return end
  local l, u, v = S.where(g, x, z)
  return l and l.realAt and not l:stands(u, v) and l.realPair .. ' ' .. l:realAt(u, v) or nil
end

-- The ground a house stands on: of those that can cover a surface, the one most common along its walls
function S.yard(m, g, x, z, b)
  for _, q in ipairs(S.mends[S.map()] or {}) do
    if q.like and x >= q[1] and z >= q[2] and x <= q[3] and z <= q[4] then
      m:floor(x, z, 1, 1, 0, q.like[1], q.like[2])
      return true
    end
  end
  if b.yard == nil then
    local uses, best = {}, nil
    local fills = S.fills(g)
    -- Among packed houses the nearest open ground is further off
    for _, far in ipairs({2, 5}) do
      for j = b.z - far, b.z + b.d - 1 + far do for i = b.x - far, b.x + b.w - 1 + far do
        local key = S.open(g, i, j)
        if key and fills[key] then
          local e = uses[key] or {n = 0, x = i, z = j}
          uses[key], e.n = e, e.n + 1
          if not best or e.n > best.n then best = e end
        end
      end end
      if best then break end
    end
    b.yard = best or false
  end
  -- The picture of the house's own edge shows what's under it, if that ground also lies somewhere along its walls. What one cell of a row
  -- shows goes for the whole row.
  local at = b.yard
  if x <= b.x or x >= b.x + b.w - 1 or z <= b.z or z >= b.z + b.d - 1 then
    if not b.rim then
      b.rim, b.rows = {}, {}
      for j = b.z - 1, b.z + b.d do for i = b.x - 1, b.x + b.w do
        local key = S.open(g, i, j)
        if key and not b.rim[key] then b.rim[key] = {i, j} end
      end end
    end
    -- Grass comes in several blocks that look alike, and beside a house there may only be the edge of a path through it. So any block that
    -- shows the ground's colours will do.
    local function beside(turf)
      local key = S.open(g, turf.x, turf.z)
      if b.rim[key] then return true end
      local own = colours(g, key, turf.x, turf.z)
      for other, at in pairs(b.rim) do
        local a = colours(g, other, at[1], at[2])
        if shared(own, a) >= 210 and shared(a, own) >= 24 then return true end
      end
    end
    local function under(i)
      local turf = S.turf(g, i, z)
      return turf and beside(turf) and turf
    end
    -- Where the cells' own pictures agree on a ground, that's what lies under the rest of the house too
    if b.shown == nil then
      local uses, best = {}, nil
      for j = b.z, b.z + b.d - 1 do for i = b.x, b.x + b.w - 1 do
        local turf = (j == b.z or j == b.z + b.d - 1 or i == b.x or i == b.x + b.w - 1) and S.turf(g, i, j)
        if turf and beside(turf) then
          uses[turf] = (uses[turf] or 0) + 1
          if not best or uses[turf] > uses[best] then best = turf end
        end
      end end
      b.shown = best or false
    end
    if b.rows[z] == nil and z >= b.z + b.d - 1 then
      local uses, best = {}, nil
      for i = b.x, b.x + b.w - 1 do
        local turf = under(i)
        if turf then
          uses[turf] = (uses[turf] or 0) + 1
          if not best or uses[turf] > uses[best] then best = turf end
        end
      end
      b.rows[z] = best or false
    end
    at = under(x) or b.rows[z] or b.shown or at
  end
  if not at then return false end
  m:floor(x, z, 1, 1, 0, at.x, at.z)
  return true
end

-- The picture of a block Papermon chose itself, such as the grass under a tree: this region's if the map has that block, or FireRed's.
-- A block nobody knows has no ground of its own, so it borrows that of the pair the map is most like.
function S.picture(name, slot, x, y)
  local from = plan.sheets[name] and plan.sheets[name][slot]
  if not from and (name == plan.own or S.trees[name]) then
    name = plan.base
    from = plan.sheets[name] and plan.sheets[name][slot]
  end
  if from then return from.pair, from.mid, x, y end
  -- Rock asks for the ground at its foot by the name of the map's own tilesets
  local shown = S.halls.shown[name:match('__(.+)$')]
  return name, shown and shown[slot] or slot, x, y
end

-- The sheet of a built map shows the map's own block in every cell, whatever its shape came from
function S.placements(g, meta, cells)
  local out, order, by, at = {}, {}, {}, 0
  local function put(pair, mid, x, y)
    if not by[pair] then by[pair] = {} order[#order + 1] = pair end
    local list = by[pair]
    list[#list + 1], list[#list + 2], list[#list + 3] = mid, x, y
  end
  for _, p in ipairs(meta.pairs) do
    for i = at + 1, at + p.count do
      local slot, px, py = cells[i * 3 - 2], cells[i * 3 - 1], cells[i * 3]
      local x, z = g.x0 + px / 16, g.z0 + py / 16
      if x <= g.x1 and z <= g.z1 then
        local l, u, v
        if g.outdoor then l, u, v = S.where(g, x, z) else l, u, v = S.room(g, x, z) end
        -- Past a map's edge Papermon can put a block of its own choice
        if l:midAt(u, v) == slot then put(l.realPair, l:floorAt(u, v), px, py)
        else put(S.picture(p.name, slot, px, py)) end
      else put(S.picture(p.name, slot, px, py)) end
    end
    at = at + p.count
  end
  table.sort(order)
  meta.pairs = {}
  for _, pair in ipairs(order) do
    for _, v in ipairs(by[pair]) do out[#out + 1] = v end
    meta.pairs[#meta.pairs + 1] = {name = pair, count = #by[pair] / 3}
  end
  return out
end
function S.room(g, x, z)
  local l = g.def.midLayout
  if x >= 0 and z >= 0 and x < l.width and z < l.height then return l, x, z end
  for _, e in ipairs(H.Map.world) do
    local o, u, v = e.def.midLayout, x - e.ox, z - e.oy
    if u >= 0 and v >= 0 and u < o.width and v < o.height then return o, u, v end
  end
  return l, x, z
end

-- Which map a cell is on, and the FireRed pair its block stands for
function S.cells(Grid)
  if Grid.source == S.asked then return end
  S.where = Grid.source
  function S.asked(self, x, z)
    local l, u, v, pair, a, b, c = S.where(self, x, z)
    return l, u, v, l.pairAt and l:pairAt(u, v) or pair, a, b, c
  end
  Grid.source = S.asked
end
return S
