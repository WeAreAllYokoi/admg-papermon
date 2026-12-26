-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- lovec builder <papermon folder> <input folder> <output folder> <first map> <region> <part> <parts> [map or place]: builds one part of a region's maps, from a place in the list on, or one map, with no window.
-- Hoenn's shapes come from the Emerald voxel mod, in the folder voxel-mod beside this one.
local H = require('host')
-- The voxel mod goes on without a piece it could not make. When the PC ran out of memory, the whole map has to be built again instead.
local plain = pcall
local function noted(ok, ...)
  local problem = not ok and tostring((...)):lower() or ''
  if problem:match('not enough memory') or problem:match('out of memory') then H.short = true end
  return ok, ...
end
function pcall(...) return noted(plain(...)) end
function love.load(args)
  local ok, problem = xpcall(function()
    H.data = args[2]
    H.install()
    H.voxels = args[5] == 'hoenn' and 'voxel-mod' or nil
    -- A region with a table of its own, which says what each of its blocks is
    if love.filesystem.getInfo('regions/' .. args[5]) then
      H.shapes = require('shapes')
      H.shapes.load(args[5])
    end
    require('export')(args[3], args[1], args[4], tonumber(args[6]), tonumber(args[7]), args[8])
  end, debug.traceback)
  if not ok then io.stderr:write(tostring(problem)) end
  io.stdout:flush()
  love.event.quit(ok and 0 or 1)
end
