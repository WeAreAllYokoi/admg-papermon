-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- What Papermon asks its engine for, answered from our own exported maps. Papermon's files are loaded as they are, but for `mended`.
local H = {}
local function noop() end
local function no() return false end
local function zero() return 0 end

function H.read(path)
  local f = assert(io.open(path, 'rb'), 'missing ' .. path)
  local s = f:read('*a')
  f:close()
  return s
end

-- Tilesets ------------------------------------------------------------------------------------------------------------
local Tiles, behaviors = {_pairs = {}}, {}
function Tiles.get(pair)
  if H.shapes and not Tiles._pairs[pair] then Tiles._pairs[pair] = H.shapes.sheet(pair, Tiles.plain) end
  return Tiles._pairs[pair] or Tiles.plain(pair)
end
local plainPairs = {}
-- A tileset pair as the setup wrote it
function Tiles.plain(pair)
  local ts = plainPairs[pair]
  if ts then return ts end
  local a = assert(loadstring(H.read(H.data .. '/atlas/' .. pair .. '.lua')))()
  local w, h = a.cols * 16, a.rows * 16
  ts = {pair = pair, cols = a.cols, rows = a.rows, midCount = a.cols * a.rows, slots = {}, quads = {}}
  for _, mid in ipairs(a.mids) do ts.slots[mid] = mid end
  ts.imageData = love.image.newImageData(w, h, 'rgba8', H.read(H.data .. '/atlas/' .. pair .. '.under'))
  ts.overImageData = love.image.newImageData(w, h, 'rgba8', H.read(H.data .. '/atlas/' .. pair .. '.over'))
  ts.image, ts.overImage = love.graphics.newImage(ts.imageData), love.graphics.newImage(ts.overImageData)
  ts.image:setFilter('nearest', 'nearest')
  ts.overImage:setFilter('nearest', 'nearest')
  behaviors[pair] = a.behaviors
  plainPairs[pair] = ts
  if not H.shapes then Tiles._pairs[pair] = ts end
  return ts
end
function Tiles.slotFor(ts, mid) return ts and ts.slots[mid] end
function Tiles.quad(ts, slot)
  local q = ts.quads[slot]
  if not q then
    q = love.graphics.newQuad(slot % ts.cols * 16, math.floor(slot / ts.cols) * 16, 16, 16, ts.cols * 16, ts.rows * 16)
    ts.quads[slot] = q
  end
  return q
end
Tiles.overQuad = Tiles.quad
function Tiles.flush() end

-- Collision codes, as far as Papermon tells them apart -----------------------------------------------------------------
local function set(...) local t = {} for _, v in ipairs({...}) do t[v] = true end return t end
local WATER = set(0x10, 0x11, 0x12, 0x13, 0x15, 0x1a, 0x1b, 0x50, 0x51, 0x52, 0x53)
local DOOR = set(0x60, 0x62, 0x63, 0x64, 0x65, 0x67, 0x69)
local WARP = set(0x61, 0x66, 0x68, 0x6a, 0x6b, 0x6c, 0x6d, 0x6e, 0x6f, 0x71)
local LEDGE = {[0x38] = 0xa0, [0x39] = 0xa1, [0x3a] = 0xa2, [0x3b] = 0xa3}
local SPECIAL = {[0x84] = 0x82, [0x87] = 0x82, [0x88] = 0x82, [0x83] = 0x93, [0x80] = 0x90}
local function code(solid, b, indoor, warp)
  if LEDGE[b] then return LEDGE[b] end
  if WATER[b] then return solid and 7 or 0x29 end
  if SPECIAL[b] then return SPECIAL[b] end
  if DOOR[b] or WARP[b] then
    if solid and not warp then return 7 end
    return (DOOR[b] and not indoor) and 0x71 or 0x72
  end
  if solid then return 7 end
  if b == 0x02 or b == 0xd1 then return 0x18 end
  if b == 0x08 then return 0x2b end
  return 0
end

-- Maps ----------------------------------------------------------------------------------------------------------------
local Map = {world = {}, neighborList = {}}
local function layout(id, m)
  local a = behaviors[m.pair] or (Tiles.plain(m.pair) and behaviors[m.pair])
  local indoor = m.mapType == 8 or m.mapType == 4 or m.mapType == 9
  local warps = {}
  for _, w in ipairs(m.warps) do warps[w.y * 1024 + w.x] = true end
  local l = {width = m.width, height = m.height, trueWidth = m.width, trueHeight = m.height, pair = m.pair, _revision = 0, mapId = id}
  local floor = math.floor
  local function inside(x, y) return x >= 0 and y >= 0 and x < m.width and y < m.height end
  function l:midAt(x, y)
    if inside(x, y) then return m.blocks[y * m.width + x + 1] % 1024 end
    return m.border[y % m.borderHeight * m.borderWidth + x % m.borderWidth + 1]
  end
  function l:collAt(x, y)
    if not inside(x, y) then return 255 end
    local v = m.blocks[y * m.width + x + 1]
    return code(floor(v / 1024) % 4 ~= 0, H.shapes and H.shapes.behavior and H.shapes.behavior(m.pair, v % 1024) or a[v % 1024] or 0, indoor, warps[y * 1024 + x])
  end
  function l:elevAt(x, y)
    if not inside(x, y) then return 0 end
    return floor(m.blocks[y * m.width + x + 1] / 4096)
  end
  if H.shapes then return H.shapes.layout(l, m) end
  return l
end
local maps, raw
function H.raw()
  if not raw then
    raw = assert(loadstring(H.read(H.data .. '/maps.lua')))()
    if H.shapes then H.shapes.kinds(raw) end
  end
  return raw
end
function H.maps()
  if maps then return maps end
  local raw = H.raw()
  -- Layouts are made when first used: a def with no layout yet answers through its metatable
  maps = {}
  for id, m in pairs(raw) do
    maps[id] = setmetatable({pair = m.pair, mapType = m.mapType, connections = m.connections, warps = m.warps, id = id},
      {__index = function(t, k)
        if k ~= 'midLayout' then return end
        local l = layout(id, m)
        rawset(t, k, l)
        return l
      end})
  end
  return maps
end

function Map.computeWorld(all, root, hops, reachW, reachH)
  local out, placed = {}, {[root] = true}
  local base = all[root].midLayout
  local queue, at = {{def = all[root], ox = 0, oy = 0, hops = 0}}, 1
  while queue[at] do
    local cur = queue[at]
    at = at + 1
    for _, c in ipairs(cur.def.connections) do
      local def = all[c.map]
      if def and not placed[c.map] then
        local l, from = def.midLayout, cur.def.midLayout
        local x = c.dir == 'west' and -l.width or c.dir == 'east' and from.width or c.offset
        local y = c.dir == 'north' and -l.height or c.dir == 'south' and from.height or c.offset
        x, y = cur.ox + x, cur.oy + y
        local near = reachW and reachH and x + l.width > -reachW and x < base.width + reachW
          and y + l.height > -reachH and y < base.height + reachH
        if cur.hops + 1 <= hops or near then
          placed[c.map] = true
          out[#out + 1] = {id = c.map, def = def, ox = x, oy = y}
          if cur.hops + 1 < hops or near then queue[#queue + 1] = {def = def, ox = x, oy = y, hops = cur.hops + 1} end
        end
      end
    end
  end
  return out
end
function Map.worldMidAt(x, y, def)
  local l = def.midLayout
  local function at(o, u, v) return o:midAt(u, v), o.pairAt and o:pairAt(u, v) or o.pair end
  if x >= 0 and y >= 0 and x < l.width and y < l.height then return at(l, x, y) end
  for _, e in ipairs(Map.world) do
    local o = e.def.midLayout
    local u, v = x - e.ox, y - e.oy
    if u >= 0 and v >= 0 and u < o.width and v < o.height then return at(o, u, v) end
  end
  return l:midAt(x, y), l.pair, true
end
function Map.enter(id)
  Map.current = id
  Map.world = Map.computeWorld(H.maps(), id, 2)
end

-- Characters ----------------------------------------------------------------------------------------------------------
local Sprites, sheets = {_loaded = true}, {}
local FACING = {down = 0, up = 1, left = 2, right = 2}
function Sprites.getDraw(gid) return sheets[gid] end
function Sprites.add(gid, w, h, columns, pixels, width, height)
  local data = love.image.newImageData(width, height, 'rgba8', pixels)
  local sheet = {image = love.graphics.newImage(data), imageData = data, width = w, height = h, quads = {}, drawOffX = 0, drawOffY = 0}
  sheet.image:setFilter('nearest', 'nearest')
  for i = 0, columns - 1 do sheet.quads[i] = love.graphics.newQuad(i * w, 0, w, h, width, height) end
  sheets[gid] = sheet
end
function Sprites.pose(_, facing) return FACING[facing] or 0, facing == 'right' end
function Sprites.playerGraphicsId() return 'player' end
function Sprites.draw() return false end

local Player = {px = 0, py = 0, facing = 'down', moving = false, visible = true, spriteYOffset = 0, spriteXOffset = 0,
  walkPhase = zero, drawFlip = no, jumpSpriteY = zero}
function Player.isVisible() return Player.visible and sheets.player ~= nil end
function Player.place(x, y, facing)
  Player.cellX, Player.cellY, Player.targetX, Player.targetY = x, y, x, y
  Player.px, Player.py, Player.facing = x * 16, y * 16, facing or 'down'
end

H.Map, H.Tiles, H.Player, H.Sprites = Map, Tiles, Player, Sprites
local G3 = 'src.core.game3.'
H.modules = {
  [G3 .. 'map'] = Map, [G3 .. 'tileset_native'] = Tiles, [G3 .. 'player'] = Player, [G3 .. 'ow_sprites'] = Sprites,
  [G3 .. 'scripting.interaction_scripts'] = {behaviors = behaviors},
  [G3 .. 'runtime'] = {getSession = function() return {map = Map.current} end},
  [G3 .. 'doors'] = {getActiveAnim = noop, draw = noop},
  [G3 .. 'field_weather'] = {getWeather = zero, draw = noop},
  [G3 .. 'weather'] = {NONE = 0, SUNNY = 2, rseEngine = no, draw = noop},
  [G3 .. 'field_effects'] = {_anims = {}, bgFlashAlpha = zero, loadSheet = noop, drawOverlay = noop, drawFront = noop,
    collectActors = noop, flyActive = no, surfBlobWorldPos = noop, surfBlobY2 = zero, drawSurfBlob = no,
    playerReflectionPose = function() return nil, 0, 0 end},
  [G3 .. 'pokecenter_heal'] = {isActive = no}, [G3 .. 'itemfinder'] = {isActive = no},
  [G3 .. 'field_move_show_mon'] = {isActive = no}, [G3 .. 'asset_stream'] = {poll = noop},
  [G3 .. 'field_view'] = {hideActors = false, flashRadius = noop, bgMosaicLevel = zero},
  [G3 .. 'battle_transition'] = {isActive = no}, [G3 .. 'display'] = {W = 240, H = 160},
  [G3 .. 'objects'] = {forDraw = function() return {} end, walkPhase = zero, fadeAlpha = function() return 1 end},
  [G3 .. 'ghosts'] = {forDraw = noop}, [G3 .. 'warp_arrow'] = {_state = {visible = false}}, [G3 .. 'surf_bob'] = {},
  [G3 .. 'ss_anne_cutscene'] = {isActive = no}, [G3 .. 'field'] = {}, [G3 .. 'scripting.space'] = {},
  ['src.world.game3.Follower'] = {actor = noop}, ['src.ui.game3.fade'] = {barnDoorWipeActive = no},
  ['src.ui.game3.map_name_popup'] = {isActive = no}, ['src.mods.Runtime'] = {}, ['src.render.Playfield'] = {},
  ['src.render.Tilt'] = {setLevel = noop}, ['src.render.Renderer'] = {},
  ['src.render.Pipelines'] = {list = function() return {} end, level = function() return H.level end},
}
local original = require
-- Goes on to another map of a region with a table: its sheets and shapes are its own, so Papermon starts afresh
function H.fresh(id, folder)
  Tiles._pairs = {}
  H.shapes.plain, H.shapes.tiles = Tiles.plain, Tiles
  function H.shapes.behavior(pair, mid)
    local a = behaviors[pair] or Tiles.plain(pair) and behaviors[pair]
    return a and not H.shapes.halls.dry[pair .. ' ' .. mid] and a[mid] or 0
  end
  H.shapes.enter(id)
  H.modules[G3 .. 'scripting.interaction_scripts'].behaviors = H.shapes.behaviors(behaviors)
  return select(2, H.papermon(folder))
end
function H.install()
  _G.unpack = unpack or table.unpack
  _G.require = function(name)
    local m = H.modules[name]
    if m then return m end
    if name:sub(1, 4) == 'src.' then error('no stand-in for ' .. name, 2) end
    return original(name)
  end
end

-- Papermon itself -----------------------------------------------------------------------------------------------------
function H.chunk(name, env)
  local f = assert(love.filesystem.load(name .. '.lua'))
  return env and setfenv(f, env) or f
end
-- Papermon knows this door of Vermilion's only on houses of other widths. Where a mod puts one on a house three squares wide, it took the
-- square beside the house for part of it.
local function mended(name, text)
  if name ~= 'buildings.lua' then return text end
  for _, change in ipairs({
    {'', 'elseif code==0x29e and grid:mid(x+1,z)==0x2ba then w,tail=3,nil\n    ', 'elseif code==0x29e and grid:mid(x+3,z)==0x2f4 then w=5 end'},
    {'a.ribbed=a.d==4 and ', 'not (a.code==0x29e and a.w==3) and ', ''},
  }) do
    local before, new, after = unpack(change)
    local at = text:find(before .. after, 1, true)
    assert(at and not text:find(before .. after, at + 1, true), 'Papermon has changed: ' .. before .. after)
    text = text:sub(1, at + #before - 1) .. new .. text:sub(at + #before)
  end
  return text
end
function H.papermon(folder)
  H.folder = folder
  local pipeline
  local mod = {generation = 3, exports = {}, path = folder,
    read = function(_, name)
      local text = mended(name, H.read(folder .. '/' .. name))
      return H.shapes and H.shapes.source(name, text) or text
    end,
    events = {on = noop}, hooks = {wrap = noop},
    content = {render_pipelines = {register = function(_, _, def) pipeline = def end}}}
  -- main.lua keeps its module table to itself; the last line exposes it to this builder and changes nothing else
  local source = H.read(folder .. '/main.lua') .. '\nreturn module\n'
  local modules = assert(loadstring(source, '@papermon/main.lua'))(mod)
  return pipeline, modules
end
return H
