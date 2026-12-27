-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Rooms with blocks Papermon doesn't know. Its own builder makes what it knows and takes the rest for empty space. The rest is made here from
-- the map's picture: floors lie flat, the wall at the back stands up, and furniture has a front and a top (see things.lua).
return function(S, H, things)
local floor, min, max = math.floor, math.min, math.max
local R = {}

-- How many of a cell's pixels aren't black
local function shows(g, x, z)
  local pair, mid = things.block(g, x, z)
  if not pair then return 0 end
  local p, n = things.picture(pair, mid), 0
  for k = 0, 255 do if p[k] ~= 0 then n = n + 1 end end
  return n
end

local function water(b) return b >= 0x10 and b <= 0x1B or b >= 0x50 and b <= 0x53 end

-- What each unknown cell is: `floor`, or the rule its thing is built by
local function plan(g, taken)
  local l = g.def.midLayout
  local w, d = l.width, l.trueHeight or l.height
  local mine, solid, count, shown = {}, {}, 0, 0
  local function inside(x, z) return x >= 0 and z >= 0 and x < w and z < d end
  local blank, named = {}, {}
  for z = 0, d - 1 do for x = 0, w - 1 do
    local k, c = g.key(x, z), g:at(x, z)
    if not c then blank[k] = true
    else
      local n = shows(g, x, z)
      blank[k] = n < 12
      if not blank[k] then
        shown = shown + 1
        named[k] = things.rule(g, x, z)
        -- The edge of a doormat isn't furniture
        solid[k] = named[k] or n > 80 and (c.coll == 7 or c.coll >= 0x82) and not water(c.beh) and not things.flat(g, x, z) or nil
      end
      if taken[k] then solid[k], named[k] = nil, nil
      elseif S.unnamed(g, x, z) then
        if blank[k] then mine[k] = false else mine[k], count = true, count + 1 end
      end
    end
  end end
  if count == 0 then return end
  -- A room that's mostly unknown is made here whole. Otherwise a wall or a piece of furniture is, as soon as one block of it is unknown.
  local whole = count > shown * .35 or S.halls[l.realPair:match('__(.+)$')] == 'whole'
  local alone = S.halls.alone[l.realPair:match('__(.+)$')] and not S.halls.apart[S.map():match('^JO_(.-)_?%d?F?$')]
  if alone then whole = false end
  local function claim(cells)
    if alone then return end
    local any = whole
    for _, k in ipairs(cells) do any = any or mine[k] end
    if any then for _, k in ipairs(cells) do mine[k] = true end end
  end
  if whole then
    for z = 0, d - 1 do for x = 0, w - 1 do
      local k = g.key(x, z)
      if mine[k] == nil then mine[k] = not blank[k] end
    end end
  end
  local function wall(x, z)
    local c = inside(x, z) and g:at(x, z)
    return c and not blank[g.key(x, z)] and (c.coll == 7 or c.coll >= 0x82)
  end
  -- The wall at the back is as high as the first solid cells of many columns. Furniture against it makes others longer.
  local first, uses, high, columns = {}, {}, nil, 0
  for x = 0, w - 1 do
    local z = 0
    while z < d and blank[g.key(x, z)] do z = z + 1 end
    local n = 0
    while wall(x, z + n) do n = n + 1 end
    first[x] = {z = z, n = n}
    if n > 1 then uses[n], columns = (uses[n] or 0) + 1, columns + 1 end
  end
  for n = 2, 4 do if not high and (uses[n] or 0) >= columns * .1 then high = n end end
  high = high or 2
  -- A doorway in it belongs to it
  for x = 1, w - 2 do
    local f, l, r = first[x], first[x - 1], first[x + 1]
    if f.n == high - 1 and l.z == f.z and r.z == f.z and l.n >= high and r.n >= high then
      local k = g.key(x, f.z + f.n)
      -- Stairs have a model of their own
      if not blank[k] and not named[k] and not taken[k] and not g:at(x, f.z + f.n).object then f.n, solid[k] = high, true end
    end
  end
  local back = {high = high * 16, wall = true}
  local rules, walls = {}, {}
  for k, rule in pairs(named) do rules[k], mine[k] = rule, true end
  for x = 0, w - 1 do
    local f = first[x]
    local side = f.n > high and (not wall(x, f.z + f.n) and f.z + f.n >= d - 1)
    -- A side wall has nothing on its other side
    local function edge(z)
      return x == 0 or x == w - 1 or blank[g.key(x - 1, z)] or blank[g.key(x + 1, z)]
    end
    -- One that ends before the last row is low from end to end
    local low = not side and f.n > high * 2 and edge(f.z + high) and things.side(g, x, f.z + high)
    for z = f.z, f.z + (side and f.n or low and 0 or min(f.n, high)) - 1 do
      local k = g.key(x, z)
      if solid[k] and not rules[k] and (z < f.z + high or edge(z)) then rules[k], walls[#walls + 1] = back, k end
    end
  end
  claim(walls)
  -- What's left is furniture, piece by piece
  for z = 0, d - 1 do for x = 0, w - 1 do
    local k = g.key(x, z)
    if solid[k] and not rules[k] then
      local rule = {high = 10}
      local x0, x1, z0, z1, todo = x, x, z, z, {{x, z}}
      local cells = {k}
      rules[k] = rule
      while #todo > 0 do
        local at = table.remove(todo)
        x0, x1, z0, z1 = min(x0, at[1]), max(x1, at[1]), min(z0, at[2]), max(z1, at[2])
        for _, q in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
          local a, b = at[1] + q[1], at[2] + q[2]
          local n = g.key(a, b)
          if inside(a, b) and solid[n] and not rules[n] then rules[n], cells[#cells + 1] = rule, n todo[#todo + 1] = {a, b} end
        end
      end
      claim(cells)
      -- A narrow, tall one stands up: a plant, a statue
      -- Two of the same block are two small ones, one behind the other
      local function name(z) return select(3, things.block(g, x0, z)) end
      if x0 == x1 and z1 - z0 == 1 and name(z0) ~= name(z1) then rule.high, rule.stand = 32, 8 end
    end
  end end
  for k in pairs(rules) do if not mine[k] then rules[k] = nil end end
  return mine, rules
end

function R.rule(g, x, z) return g.rules and g.rules[g.key(x, z)] end

-- Finds the models of `fixtures.lua` in a room. Their cells become plain floor or wall, so that Papermon makes the room as if they weren't
-- there. Returns what draws them afterwards.
local function fixtures(m, g)
  local found, taken, over, rug = {}, {}, {}, {}
  g.bare = {}
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local _, _, name = things.block(g, x, z)
    local f = name and g:at(x, z) and S.fixtures[name]
    if f and (f.crossing and not S.crossing() or f.map and f.map ~= S.map()) then f = nil end
    if f and f.unless and g.def.midLayout.realPair:match('__(.+)$') == f.unless then f = nil end
    if f then
      local function at(i, j) return (select(3, things.block(g, x + i, z + j))) end
      local wide = f.wide
      if f.last then
        local last = name:match('^%S+') .. ' ' .. f.last
        wide = 1
        while x + wide <= g.x1 and at(wide - 1, 0) ~= last do wide = wide + 1 end
      end
      found[#found + 1] = {f = f, x = x, z = z, wide = wide, name = at}
      for j = 0, f.high - 1 do for i = 0, wide - 1 do
        local k = g.key(x + i, z + j)
        local c = g:at(x + i, z + j)
        if f.on then -- hangs on the wall, which stays as it is
        elseif f.over then over[k] = true
        elseif f.free and c and c.coll ~= 0 and j < f.high - 1 then
          -- The top of it is painted on the wall: the wall is the one beside it
          for _, q in ipairs({-1, 1, -2, 2}) do
            local e = g:at(x + i + q, z + j)
            if not taken[k] and e and e.coll ~= 0 and not S.fixtures[select(3, things.block(g, x + i + q, z + j)) or ''] then taken[k] = {e.mid} end
          end
          taken[k] = taken[k] or true
        else taken[k] = f.wall and f.wall[j + 1] or true rug[k] = f.rug end
      end end
      for _, q in ipairs(f.around and f.around(wide, at) or {}) do taken[g.key(x + q[1], z + q[2])] = q[3] or true end
    end
  end end
  if #found == 0 then return function() end, taken end
  -- The room's plain floor: what's walked on most
  local uses, under = {}, nil
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = g:at(x, z)
    if c and not c.void and c.coll == 0 and not taken[g.key(x, z)] and not S.dark(g, x, z) then
      -- By Johto's own number: several of its blocks can stand for one of FireRed's
      local name = select(3, things.block(g, x, z)) or c.mid
      local u = uses[name] or {n = 0, c = c, x = x, z = z, name = name}
      uses[name], u.n = u, u.n + 1
      if not under or u.n > under.n then under = u end
    end
  end end
  -- Under one thing: that floor if some of it lies beside it, otherwise the nearest there's enough of
  local around = {{0, 1}, {1, 0}, {-1, 0}, {0, -1}}
  for far = 2, 7 do for i = -far, far do
    local j = far - math.abs(i)
    around[#around + 1] = {i, j}
    if j > 0 then around[#around + 1] = {i, -j} end
  end end
  local function beside(x, z)
    local best, near
    for n, q in ipairs(around) do
      local i, j = x + q[1], z + q[2]
      local c = i >= g.x0 and i <= g.x1 and j >= g.z0 and j <= g.z1 and g:at(i, j)
      if c and not c.void and c.coll == 0 and not taken[g.key(i, j)] and not S.dark(g, i, j) then
        local name = select(3, things.block(g, i, j)) or c.mid
        if under and name == under.name and n < 4 then return under end
        if uses[name].n > max(8, under.n / 10) then best = best or {c = c, x = i, z = j} end
        near = near or {c = c, x = i, z = j}
      end
    end
    return best or under or near
  end
  local kept, from = {}, {}
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local k = g.key(x, z)
    local f, c = taken[k], g:at(x, z)
    if c and over[k] then
      kept[#kept + 1] = {c, c.mid, c.coll, c.beh}
      c.coll = 0
    elseif f and c then
      kept[#kept + 1] = {c, c.mid, c.coll, c.beh, c.object}
      -- What Papermon saw in the picture is made here
      c.object = nil
      if f ~= true then
        c.mid = type(f) == 'table' and f[1] or S.number(g, f)
        g.bare[k] = c.mid
      else
        local at = beside(x, z)
        -- A rug under a table, by Papermon's number: the map may show no square of it that's bare
        if at and rug[k] then
          local u, v = g:sampleOr(rug[k], x, z, c.pair)
          at = {c = {mid = rug[k]}, x = u, z = v}
        end
        if at then c.mid, c.coll, c.beh, from[k] = at.c.mid, 0, 0, at end
      end
    end
  end end
  -- The floor under a thing has the picture of the floor beside it
  local plain = m.floor
  function m.floor(self, x, z, w, d, y, u, v, ...)
    local cell = u and from[g.key(floor(u), floor(v))]
    if cell then u, v = u - floor(u) + cell.x, v - floor(v) + cell.z end
    return plain(self, x, z, w, d, y, u, v, ...)
  end
  return function()
    m.floor = nil
    for _, k in ipairs(kept) do k[1].mid, k[1].coll, k[1].beh, k[1].object = k[2], k[3], k[4], k[5] or k[1].object end
    for _, at in ipairs(found) do
      local foot = at.z + (at.f.foot or 0)
      at.f.draw(S.parts.at(m, g, at.x, foot, at.x, foot), g:at(at.x, foot), at.wide, at.name)
    end
  end, taken
end

-- Johto's stairs are left by walking against their side. Papermon goes by FireRed's behaviors for stairs, so they have those while it
-- builds. Floor nobody can reach counts as floor, and the middle of a rock that nobody can reach either counts as rock.
local flights = {house_stairs = 0x6c, stairs_down = 0x6f, gate_stairs = 0x6c, gate_well = 0x6f}
local function stairs(g)
  local kept = {}
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = g:at(x, z)
    local as = c and c.beh >= 0x62 and c.beh <= 0x65 and c.object and flights[c.object.key]
    if as then
      kept[#kept + 1] = {c, c.coll, c.beh}
      c.coll, c.beh = 0x72, as
    elseif c and not c.void and c.coll ~= 0 and things.flat(g, x, z) then
      kept[#kept + 1] = {c, c.coll, c.beh}
      c.coll = 0
    elseif c and c.coll == 0 and S.halls.rock[select(3, things.block(g, x, z)) or ''] then
      kept[#kept + 1] = {c, c.coll, c.beh}
      c.coll = 7
    end
  end end
  return function() for _, k in ipairs(kept) do k[1].coll, k[1].beh = k[2], k[3] end end
end

function R.draw(m, g, room)
  local after, taken = fixtures(m, g)
  local restore = stairs(g)
  R.build(m, g, room, taken)
  restore()
  after()
end

function R.build(m, g, room, taken)
  local mine, rules = plan(g, taken)
  if not mine then return room(m, g) end
  g.rules, g.building = rules, g.building or {}
  local kept, known = {}, false
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = g:at(x, z)
    if c and not c.void then
      if mine[g.key(x, z)] ~= nil then kept[#kept + 1] = {x, z, c} c.void = true else known = true end
    end
  end end
  if known then room(m, g) end
  for _, at in ipairs(kept) do at[3].void = false end
  for _, at in ipairs(kept) do
    local x, z = at[1], at[2]
    if mine[g.key(x, z)] and not things.draw(m, g, x, z, nil, function() return S.parts end) then things.floor(m, g, x, z) end
  end
end
return R
end
