-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Things rebuilt from their own picture. The game's maps are drawn from the south and above, so what a thing hides lies behind it: its front
-- is the lowest part of its picture, and what's above that is its top, moved back by its height. Built that way, it looks from Papermon's
-- camera as it does on the map, and it's solid from there on: it casts a shadow, and the player can stand behind it.
return function(S, H, owner)
local floor, min, max = math.floor, math.min, math.max
local T = {}

-- The colours of a block, row by row
local pictures = {}
local function picture(pair, mid)
  local bank = pictures[pair]
  if not bank then bank = {} pictures[pair] = bank end
  if bank[mid] then return bank[mid] end
  local ts, out = S.plain(pair), {}
  local x, y = mid % ts.cols * 16, floor(mid / ts.cols) * 16
  for j = 0, 15 do for i = 0, 15 do
    local r, g, b, a = ts.overImageData:getPixel(x + i, y + j)
    if a < .5 then r, g, b = ts.imageData:getPixel(x + i, y + j) end
    out[j * 16 + i] = floor(r * 255 + .5) * 65536 + floor(g * 255 + .5) * 256 + floor(b * 255 + .5)
  end end
  bank[mid] = out
  return out
end

local function block(g, x, z)
  local l, u, v
  if g.outdoor then l, u, v = S.where(g, x, z) else l, u, v = S.room(g, x, z) end
  if not l or not l.realAt then return end
  local mid = l:realAt(u, v)
  local tileset, n = owner(l.realPair, mid)
  return l.realPair, mid, tileset .. ' ' .. n
end

T.picture, T.block = picture, block

-- A boulder in a cave is a rock of two by two cells: corners behind, and two in front. Each is a thing of its own.
local corners = {{[672] = true, [648] = true, [682] = true}, {[674] = true, [650] = true, [683] = true}, {[664] = true, [707] = true}, {[666] = true, [709] = true}}
local function boulder(g, x, z)
  if not g.cave then return end
  if not g.boulders then
    g.boulders = {}
    local function is(i, j, k)
      local c = i <= g.x1 and j <= g.z1 and g:at(i, j)
      return c and not c.void and c.coll == 7 and corners[k][c.mid] and not g.boulders[g.key(i, j)]
    end
    for j = g.z0, g.z1 do for i = g.x0, g.x1 do
      if is(i, j, 1) and is(i + 1, j, 2) and is(i, j + 1, 3) and is(i + 1, j + 1, 4) and not S.awash(g, i, j) then
        local rule = {model = 'boulder', boulder = {i, j}}
        for _, q in ipairs({{0, 0}, {1, 0}, {0, 1}, {1, 1}}) do g.boulders[g.key(i + q[1], j + q[2])] = rule end
      end
    end end
  end
  return g.boulders[g.key(x, z)]
end
-- Whether a cell belongs to all four blocks of a rock. A rock's quarter can also be a cliff's corner. The row lists the upper two blocks and
-- then each pair that can lie under them.
local function whole(g, x, z, name, rule)
  local at
  for i, n in ipairs(rule.blocks) do if name == rule.of .. ' ' .. n then at = i - 1 end end
  local i, j = x - at % 2, z - min(1, floor(at / 2))
  local function is(X, Z, n)
    return X >= g.x0 and X <= g.x1 and Z >= g.z0 and Z <= g.z1 and select(3, block(g, X, Z)) == rule.of .. ' ' .. rule.blocks[n]
  end
  if not is(i, j, 1) or not is(i + 1, j, 2) then return false end
  for n = 3, #rule.blocks, 2 do if is(i, j + 1, n) and is(i + 1, j + 1, n + 1) then return true end end
  return false
end
function T.rule(g, x, z)
  local _, _, name = block(g, x, z)
  for _, q in ipairs(S.mends[S.map()] or {}) do
    if q.thing and (not q.of or q.of == name) and x >= q[1] and z >= q[2] and x <= q[3] and z <= q[4] then return q.thing end
  end
  local rule = name and S.named(name)
  if rule and rule.whole and not whole(g, x, z, name, rule) then rule = nil end
  return rule or name and boulder(g, x, z)
end
function T.flat(g, x, z)
  local _, _, name = block(g, x, z)
  return name and S.halls.flat[name]
end
-- A room's floor without the black round it, in strips of rows that begin and end alike
function T.floor(m, g, x, z)
  local pair, mid = block(g, x, z)
  local p, from, l, r = picture(pair, mid), nil, nil, nil
  for j = 0, 16 do
    local a, b
    for i = 0, j < 16 and 15 or -1 do if p[j * 16 + i] ~= 0 then a, b = a or i, i + 1 end end
    if from and (a ~= l or b ~= r) then
      m:floor(x + l / 16, z + from / 16, (r - l) / 16, (j - from) / 16, 0, x + l / 16, z + from / 16)
      from = nil
    end
    if a and not from then from, l, r = j, a, b end
  end
end

-- Finds the things on a map: cells that touch and belong to one row of the table
local function scan(g)
  local cells = {}
  local function row(x, z)
    if x < g.x0 or x > g.x1 or z < g.z0 or z > g.z1 then return end
    local pair, mid, name = block(g, x, z)
    local rule = name and T.rule(g, x, z)
    if g.rules then rule = g.rules[g.key(x, z)] and rule or g.rules[g.key(x, z)] end
    return rule, pair, mid
  end
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local rule = not cells[g.key(x, z)] and row(x, z)
    if rule then
      local t = {rule = rule, cells = {}, x0 = x, x1 = x, z0 = z, z1 = z}
      local todo = {{x, z}}
      cells[g.key(x, z)] = t
      while #todo > 0 do
        local at = table.remove(todo)
        local i, j = at[1], at[2]
        t.cells[#t.cells + 1] = at
        t.x0, t.x1, t.z0, t.z1 = min(t.x0, i), max(t.x1, i), min(t.z0, j), max(t.z1, j)
        for _, q in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
          local a, b = i + q[1], j + q[2]
          if not cells[g.key(a, b)] and row(a, b) == rule then
            cells[g.key(a, b)] = t
            todo[#todo + 1] = {a, b}
          end
        end
      end
      table.sort(t.cells, function(a, b) return a[2] == b[2] and a[1] < b[1] or a[2] < b[2] end)
    end
  end end
  return cells
end

-- The ground under a cell: the open block near it whose picture shows round the thing. Failing that, the next open one to the south or north.
local function ground(g, cells, x, z, own, named)
  -- The ground a row names, from the nearest place that has it
  for far = 1, named and 24 or 0 do
    for j = max(g.z0, z - far), min(g.z1, z + far) do for i = max(g.x0, x - far), min(g.x1, x + far) do
      local c = (math.abs(i - x) == far or math.abs(j - z) == far) and g:at(i, j)
      if c and not c.void then
        local pair, mid, name = block(g, i, j)
        if name == named then return {c = c, p = picture(pair, mid), x = i, z = j, named = true} end
      end
    end end
  end
  local seen, best, most = {}, nil, 12
  for far = 1, own and 4 or 0 do
    for j = z - far, z + far do for i = x - far, x + far do
      local c = math.abs(i - x) == far or math.abs(j - z) == far
      c = c and i >= g.x0 and i <= g.x1 and j >= g.z0 and j <= g.z1 and not cells[g.key(i, j)] and not g.building[g.key(i, j)] and g:at(i, j)
      if c and not c.void and (c.coll == 0 or c.beh ~= 0) then
        local pair, mid, name = block(g, i, j)
        if pair and not seen[pair .. mid] and not S.halls.uneven[name] then
          seen[pair .. mid] = true
          local p, n = picture(pair, mid), 0
          for k = 0, 255 do if p[k] == own[k] then n = n + 1 end end
          if n > most then best, most = {c = c, p = p, x = i, z = j}, n end
        end
      end
    end end
  end
  if best then return best end
  for far = 1, 12 do
    for _, j in ipairs({z + far, z - far}) do
      if j >= g.z0 and j <= g.z1 and not cells[g.key(x, j)] then
        local c = g:at(x, j)
        if c and not c.void then return {c = c, x = x, z = j} end
      end
    end
  end
end

-- The columns a room's block has a picture in, and the row that ends at. Outside a side wall and in front of a front wall it's black.
local function inside(p)
  local function black(u)
    for j = 0, 15 do if p[j * 16 + u] ~= 0 then return false end end
    return true
  end
  local l, r = 0, 16
  while l < 15 and black(l) do l = l + 1 end
  while r > l + 1 and black(r - 1) do r = r - 1 end
  local last = 256
  while last > 16 and p[last - 1] == 0 do last = last - 1 end
  return l, r, math.ceil(last / 16)
end
function T.side(g, x, z)
  local l, r = inside(picture(block(g, x, z)))
  return r - l > 1 and r - l < 13
end

local function build(m, g, t, cells)
  local rule, W, D = t.rule, (t.x1 - t.x0 + 1) * 16, (t.z1 - t.z0 + 1) * 16
  -- Which pixels are the thing's and not the ground's
  local ink = {}
  for _, at in ipairs(t.cells) do
    local pair, mid = block(g, at[1], at[2])
    local own = picture(pair, mid)
    -- What passes overhead covers all of its cells, and the ground goes on under it
    local named = rule.ground
    if type(named) == 'table' then named = named[select(3, block(g, at[1], at[2]))] end
    local under = not rule.wall and ground(g, cells, at[1], at[2], not rule.lift and own or nil, named) or nil
    at.under = under
    local p, lawn = under and under.p, {}
    -- A side wall can have the floor's colours in it
    if not g.outdoor then
      if T.side(g, at[1], at[2]) then p = nil end
    end
    -- Tufts can lie differently under a thing, so any green of the lawn is lawn
    for k = 0, p and 255 or -1 do
      local r, green, b = floor(p[k] / 65536), floor(p[k] / 256) % 256, p[k] % 256
      if green > r and green > b then lawn[p[k]] = true end
    end
    for _, colour in ipairs(p and rule.bare or {}) do lawn[colour] = true end
    for j = 0, 15 do for i = 0, 15 do
      local own = own[j * 16 + i]
      if (not p or p[j * 16 + i] ~= own and not lawn[own]) and (g.outdoor or own ~= 0) then
        ink[((at[2] - t.z0) * 16 + j) * W + (at[1] - t.x0) * 16 + i] = true
      end
    end end
  end
  -- Ground is what can be reached from outside. The rest only has the ground's colours, except in things one can look through.
  local out, todo = {}, {}
  local function reach(u, v)
    local k = v * W + u
    if u >= 0 and u < W and v >= 0 and v < D and not ink[k] and not out[k] then out[k] = true todo[#todo + 1] = k end
  end
  for u = 0, W - 1 do reach(u, 0) reach(u, D - 1) end
  for v = 0, D - 1 do reach(0, v) reach(W - 1, v) end
  while #todo > 0 do
    local k = table.remove(todo)
    local u, v = k % W, floor(k / W)
    reach(u - 1, v) reach(u + 1, v) reach(u, v - 1) reach(u, v + 1)
  end
  for k = 0, (rule.stand or rule.wall) and -1 or W * D - 1 do if not out[k] then ink[k] = true end end
  -- Pieces that hang together, so that each stands on its own lowest row. A few stray pixels are the ground's.
  local piece = {}
  for v = 0, D - 1 do for u = 0, W - 1 do
    local k = v * W + u
    if ink[k] and not piece[k] then
      local id, all, todo = {foot = v}, {}, {k}
      piece[k] = id
      while #todo > 0 do
        local q = table.remove(todo)
        all[#all + 1] = q
        local a, b = q % W, floor(q / W)
        id.foot = max(id.foot, b)
        for j = max(0, b - 1), min(D - 1, b + 1) do for i = max(0, a - 1), min(W - 1, a + 1) do
          local n = j * W + i
          if ink[n] and not piece[n] then piece[n] = id todo[#todo + 1] = n end
        end end
      end
      if #all < 9 then for _, q in ipairs(all) do ink[q] = nil end end
    end
  end end
  local X, Z = t.x0, t.z0
  local function at(u, y, d) return {X + u / 16, y / 16, Z + d / 16} end
  local function skin(a, b, c, d, u, v, w, h, light) m:quad(a, b, c, d, X + u / 16, Z + v / 16, w / 16, h / 16, light, nil, 10) end
  -- One stretch of columns with the same rows: from u to U, rows v to V (not included)
  local lift = rule.lift or 0
  local function column(u, U, v, V, foot)
    local up, front, back
    if rule.stand then
      -- Upright on the foot of its piece
      front, back = foot, foot - rule.stand
      local y, Y = foot - V, foot - v
      skin(at(u, Y, front), at(U, Y, front), at(U, y, front), at(u, y, front), u, v, U - u, V - v, 1.1)
      skin(at(u, Y, back), at(U, Y, back), at(U, Y, front), at(u, Y, front), u, v, U - u, 1, 1.05)
      return y, Y, back, front, v
    end
    up = lift + (rule.float and foot - V or 0)
    front = V + up
    local high = min(max(rule.high - up, 1), V - v)
    local y, Y = up, up + high
    skin(at(u, Y, front), at(U, Y, front), at(U, y, front), at(u, y, front), u, V - high, U - u, high, 1.1)
    back = front
    if V - v > high then
      back = v + Y
      skin(at(u, Y, back), at(U, Y, back), at(U, Y, front), at(u, Y, front), u, v, U - u, V - v - high, 1.05)
    end
    return y, Y, back, front, V - high
  end
  local open, beside = {}, {}
  -- Whether the columns next to a stretch hide its side
  local function hidden(r, list)
    for _, n in ipairs(list) do if n.v <= r.v + 3 and n.V >= r.V - 3 and math.abs(n.foot - r.foot) < 4 then return true end end
  end
  local function close(r, list)
    local y, Y, back, front, row = column(r.u, r.U, r.v, r.V, r.foot)
    -- Its sides, in the colour of its edge
    if front - back >= 1 and not r.hidden then
      skin(at(r.u, Y, back), at(r.u, Y, front), at(r.u, y, front), at(r.u, y, back), r.u, row, 1, Y - y, .92)
    end
    if front - back >= 1 and not hidden(r, list) then
      skin(at(r.U, Y, front), at(r.U, Y, back), at(r.U, y, back), at(r.U, y, front), r.U - 1, row, 1, Y - y, .86)
    end
  end
  for u = 0, W do
    local now, v, list = {}, 0, {}
    while u < W and v < D do
      if ink[v * W + u] then
        local V, foot = v, piece[v * W + u].foot + 1
        while V < D and ink[V * W + u] do V = V + 1 end
        local r = {u = u, U = u + 1, v = v, V = V, foot = foot}
        now[v .. ' ' .. V .. ' ' .. foot], list[#list + 1] = r, r
        r.hidden = hidden(r, beside)
        v = V
      else v = v + 1 end
    end
    local kept = {}
    for _, r in ipairs(open) do
      local same = now[r.v .. ' ' .. r.V .. ' ' .. r.foot]
      if same and u % 64 ~= 0 then r.U, same.joined = u + 1, true kept[#kept + 1] = r
      else close(r, list) end
    end
    local fresh = {}
    for _, r in pairs(now) do if not r.joined then fresh[#fresh + 1] = r end end
    table.sort(fresh, function(a, b) return a.v < b.v end)
    for _, r in ipairs(fresh) do kept[#kept + 1] = r end
    open, beside = kept, list
  end
  local up = rule.upright
  if up then
    for u = 0, W - 1, up.every or W do
      local l, r, a, b = u + up[1], u + up[3], up[2], up[4]
      if r <= W then
        local y, d = rule.high, b + rule.high
        skin(at(l, y + b - a, d - 1), at(r, y + b - a, d - 1), at(r, y, d - 1), at(l, y, d - 1), l, a, r - l, b - a, 1.15)
        skin(at(l, y + b - a, d - 4), at(r, y + b - a, d - 4), at(r, y + b - a, d - 1), at(l, y + b - a, d - 1), l, a, r - l, 1, 1.1)
      end
    end
  end
end

-- The picture of a block that a row names, as the floor of a cell
local function named(m, g, x, z, name, water)
  local from = (g.named or {})[name]
  if not from then
    g.named = g.named or {}
    for j = g.z0, g.z1 do for i = g.x0, g.x1 do
      if not from and select(3, block(g, i, j)) == name then from = {i, j} end
    end end
    g.named[name] = from
  end
  if not from then return end
  if water then
    -- Papermon's water, with the picture of that very block
    local plain = m.floor
    function m.floor(self, X, Z, w, d, y, u, v, ...)
      return plain(self, X, Z, w, d, y, u and u - floor(u) + from[1], v and v - floor(v) + from[2], ...)
    end
    local wet = water(m, g, x, z, g:at(from[1], from[2]))
    m.floor = nil
    if wet then return end
  end
  m:floor(x, z, 1, 1, 0, from[1], from[2])
end
-- A thing that's a model of the region's own
local function modelled(m, g, x, z, t, module, water)
  local rule, _, _, name = t.rule, block(g, x, z)
  if not t.built and rule.model then
    S.pieces[rule.model](module('parts').at(m, g, t.x0, t.z0), t, function(i, j) return (select(3, block(g, i, j))) end,
      function(u, v)
        local i, j = t.x0 + floor(u / 16), t.z0 + floor(v / 16)
        local pair, mid = block(g, i, j)
        return pair and picture(pair, mid)[v % 16 * 16 + u % 16]
      end)
  end
  t.built = true
  if rule.door == name then
    g.entrances = g.entrances or {}
    g.entrances[g.key(x, z)] = {doorHeight = 1}
  end
  local under = rule.under
  if type(under) == 'table' then
    if under[name] == nil then under = under[1] else under = under[name] end
  end
  if under == 'sky' then
    -- What lies this far below gets no shadow from the roof
    g.below = 6
    m:floor(x, z, 1, 1, -g.below, x, z, nil, 8)
  elseif under then named(m, g, x, z, under, rule.wet and water) end
  return true
end

-- Draws the thing on a cell, if there's one, and the ground under it. The thing itself is drawn once, with its last cell.
function T.draw(m, g, x, z, water, module)
  if not g.things then g.things = scan(g) end
  local t = g.things[g.key(x, z)]
  if not t then return false end
  if t.rule.under ~= nil then return modelled(m, g, x, z, t, module, water) end
  if t.rule.model and not t.built then
    modelled(m, g, x, z, t, module)
    for _, at in ipairs(t.cells) do
      at.under = t.rule.beside or ground(g, g.things, at[1], at[2], picture(block(g, at[1], at[2])))
      t[g.key(at[1], at[2])] = at
    end
  end
  if not t.built then
    t.built = true
    build(m, g, t, g.things)
    for _, at in ipairs(t.cells) do t[g.key(at[1], at[2])] = at end
  end
  if not t.rule.wall then g:contact(x + .5, z + .5, 1.2, 1.1, .3) end
  local under = t[g.key(x, z)].under
  if under then
    local b = under.c.beh
    local wet = b >= 0x10 and b <= 0x15 or b >= 0x50 and b <= 0x53
    -- A shore that a row names keeps its bank. Papermon draws the water in such a cell as this kind.
    local drawn = water and wet and water(m, g, x, z, under.c)
    if wet and under.named then m:floor(x, z, 1, 1, drawn and .004 or 0, under.x, under.z, 1, 20) return true end
    if drawn then return true end
    -- Not outside a room, where a wall's picture is black
    local l, r, front = 0, 16, 16
    if not g.outdoor then l, r, front = inside(picture(block(g, x, z))) end
    m:floor(x + l / 16, z, (r - l) / 16, front / 16, 0, under.x + l / 16, under.z)
    return true
  end
  if t.rule.floor then named(m, g, x, z, t.rule.floor) end
  if t.rule.wall then return true end
  local u, v = g:swatch(2 + (x + (g.originX or 0) + (z + (g.originZ or 0)) * 3) % 4, 0)
  m:floor(x, z, 1, 1, 0, u, v)
  return true
end
return T
end
