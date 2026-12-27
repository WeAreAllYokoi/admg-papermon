-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- High cliffs, whose rows of rock share out the height between the ground above them and the ground below. A map lists how high its places lie, in
-- courses above the sea: from x, y to x, y, the ground's height, then the height of rock with a flat top. A later entry counts before an earlier one.
-- `from` is the first row that this works on. The row above it has to be listed too.
-- `whole` is for a big rock that stands on the ground: it isn't part of the cliff below it. `foot` is how high a row of rock ends that has to be level
-- with a ledge beside it.
local face, side = {}, {[112] = -1, [114] = 1, [115] = -1, [117] = 1}
for _, n in ipairs({120, 121, 122, 123, 124, 125, 137, 169, 178, 179}) do face[n] = true end
return function(g, places, block)
  local course, to, left, right = g.bankHeight, -math.huge, math.huge, -math.huge
  for _, p in ipairs(places) do left, right, to = math.min(left, p[1]), math.max(right, p[3]), math.max(to, p[4]) end
  local function place(x, z)
    for i = #places, 1, -1 do
      local p = places[i]
      if not p.foot and x >= p[1] and z >= p[2] and x <= p[3] and z <= p[4] then return p end
    end
  end
  local function level(x, z)
    local p, c = place(x, z), g:at(x, z)
    -- A single stone, block 167, lies on the ground
    return p and (c.bankEdges and c.coll ~= 0 and select(2, block(g, x, z)) ~= 167 and not p.whole and p[6] or p[5])
  end
  local function wall(x, z)
    local c, p = g:at(x, z), place(x, z)
    return p and not p.whole and c and not c.void and face[c.mid]
  end
  local function ledge(x, z)
    for _, p in ipairs(places) do if p.foot and x >= p[1] and z == p[2] and x <= p[3] then return p.foot end end
  end
  local base = {}
  local function set(x, z, low, high)
    local c = g:at(x, z)
    base[x .. ',' .. z] = low
    if c.bankEdges then c.bankBase, c.bankRise = low * course, (high - low) * course end
  end
  for x = left, right do
    local z = places.from
    while z <= to do
      if wall(x, z) then
        local first = z
        while wall(x, z) do z = z + 1 end
        local low = level(x, z) or 0
        local above = level(x, first - 1) or low
        local high = math.max(above, low + 1)
        -- The inner corner of a rim, between flat rock on both sides, is level with it
        if (g:at(x, first).mid == 178 or g:at(x, first).mid == 179) and above <= low then low, high = low - 1, low end
        -- The row with a cave's door is one course high
        if g:at(x, z - 1).mid == 169 then
          -- Whoever stands in it is as high as its foot
          g:at(x, z - 1).plate = low * course
          if z - first > 1 then set(x, z - 1, low, low + 1) z, low = z - 1, low + 1 end
        end
        for last = first, z - 1 do
          local foot = last == z - 1 and low or ledge(x, last)
          if foot then
            local rise = (high - foot) / (last - first + 1)
            for i = first, last do set(x, i, foot + (last - i) * rise, foot + (last - i + 1) * rise) end
            first, high = last + 1, foot
          end
        end
        while wall(x, z) do z = z + 1 end
      else z = z + 1 end
    end
  end
  for z = places.from, to do
    for x = left, right do
      local c, p = g:at(x, z), place(x, z)
      if p and c and not c.void and not wall(x, z) then
        if not c.bankEdges then
          if c.mid ~= 137 and c.beh ~= 0x13 then c.plate = p[5] * course end
        else
          local high = p.whole and p[6] or level(x, z)
          local low, near = high - 1, side[c.mid] and x + side[c.mid]
          -- The side of a flat top reaches down to what lies beside it
          if near and place(near, z) and not p.whole then low = math.min(low, base[near .. ',' .. z] or level(near, z)) end
          set(x, z, low, high)
        end
      end
    end
  end
end
