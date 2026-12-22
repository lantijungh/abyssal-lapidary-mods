-- StorageArranger for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- Works inside the storage page's own auto-arrange:
--   Auto-Sort, F7      sorts the room the way the game's panel says, in neat rows; no space is set aside for new ore
--                      again on a sorted room: the other way round, ascending and descending in turn
--   two new buttons    undo and redo, also Ctrl+Z and Ctrl+Y (Ctrl+F7 undoes too)
--   settings panel     direction, sorting, "make room" and ignored cells are the game's own and are respected; the new
--                      group switches smart packing (off: the game's own way), turning, making room when buying
--   line below         free cells, and what the last click did
--   buying             an ore that does not fit but would after sorting: the storage is sorted as you pay for it
-- The words are in texts.lua and follow the game's language.
-- Save files are never touched; only the running game's storage layout changes.

local CONFIG = {
  Key = Key.F7,
  Layouts = 1200,          -- layouts tried for one arrangement, about 50 ms of work for 50 ores and 200 ms for 240
  SliceMs = 2,             -- of that per frame, so that the game does not stutter
  GlideSeconds = 0.32,     -- how long ores slide to their new places, 0 = jump
  UndoSteps = 20,
}

local src = debug.getinfo(1, "S").source:gsub("^@", "")
local ROOT = src:match("^(.*[\\/])[Ss]cripts[\\/]")
local packer, TEXTS = dofile(ROOT .. "Scripts/packer.lua"), dofile(ROOT .. "Scripts/texts.lua")
local T, spoken = TEXTS.en, nil -- the words in use, and the game language they are for
local M = { packer = packer, texts = TEXTS, config = CONFIG }

local ORE_CLASS = "/Game/AGCMC/OreAndGem/BP_VoxelWorldCtl.BP_VoxelWorldCtl_C"
local STORAGE_CLASS = "/Game/AGCMC/OreAndGem/OreStorage/BP_OreStorage.BP_OreStorage_C"
local WIDGETS = "/Game/AGCMC/UIMisc/WBPs/"
local ICONS, PACK = "/Game/AGCMC/UIMisc/Texture/T_Icon_", "/Game/ProIconPack/Textures/Generic_Icons/256x256/T_"
local EVENT = "On_AutoArrange_Event" -- the storage's own reaction to the auto-arrange button
local TOP, BOTTOM, LEFT, RIGHT = 0, 1, 2, 3 -- EStorageAutoArrangeStartDirection
local QUALITY, GEM_RANK, SIZE, HUE, MINERAL, PRICE = 0, 1, 2, 3, 4, 5 -- EStorageAutoArrangeRule

local function log(fmt, ...) print("[StorageArranger] " .. string.format(fmt, ...) .. "\n") end
-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always.
-- That check only works for objects fetched in this very frame. The game frees what it no longer uses (a closed window, a
-- sold ore) within a minute, and touching such a leftover crashes too. So nothing but the player and the storage itself
-- is kept from frame to frame; ores are looked up again, and our own widgets are found from the page down first.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
local function find(path)
  local o = StaticFindObject(path)
  if not alive(o) then o = LoadAsset(path) end
  if alive(o) then return o end
  error("not found: " .. path, 0)
end
-- true when the player has changed the game's language since the last look
local function language()
  local code = find("/Script/Engine.Default__KismetInternationalizationLibrary"):GetCurrentLanguage():ToString()
  if code == spoken then return false end
  spoken, T = code, TEXTS[code] or TEXTS[code:match("^%a+") or ""] or TEXTS.en
  return true
end
local function guid(g)
  return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

---------------------------------------------------------------- options, kept in a small file next to this mod

local OPTIONS = { smart = true, turn = true, buy = true, down = false } -- down: the last sorting was a descending one
M.options = OPTIONS

local function loadOptions()
  local f = io.open(ROOT .. "options.txt", "r")
  if not f then return end
  for line in f:lines() do
    local k, v = line:match("^(%w+)=(%d)")
    if k and OPTIONS[k] ~= nil then OPTIONS[k] = v == "1" end
  end
  f:close()
end
local function saveOptions()
  local f = io.open(ROOT .. "options.txt", "w")
  if not f then log("could not save the options") return end
  for _, k in ipairs({ "smart", "turn", "buy", "down" }) do f:write(k, "=", OPTIONS[k] and "1" or "0", "\n") end
  f:close()
end

---------------------------------------------------------------- the storage

local S -- the open storage page: pawn, page, our widgets, the plan worked out for the present layout
local glide -- ores sliding to their places

-- the room the player looks at, unless ores are being dragged or selected right now
local function viewed(pawn)
  if not alive(pawn) or not alive(pawn.StorageMgr) then return nil, T.noStorage end
  local st = pawn.StorageMgr:GetViewedStorage()
  if not alive(st) then return nil, T.noRoom end
  local selection = pawn.SelectionOverlay
  if st.bIsDragging or pawn.InDrag or alive(selection) and selection:IsSelectionGestureActive() then return nil, T.holding end
  return st, pawn
end
-- the same, for moving ores: not while the player picks ores to discard or cells to ignore
function M.findStorage()
  local st, pawn = viewed(S and S.pawn or first("BP_OreStorage_C"))
  if st and pawn.bQuickDiscardMode then return nil, T.discarding end
  if st and pawn.InManualIgnoreArrange then return nil, T.selecting end
  return st, pawn
end

function M.readItems(st)
  local list, items = {}, st.PlacedItems
  for k = 1, #items do
    local it = items[k]
    list[k] = { id = guid(it.GUID), x = it.Position.X, y = it.Position.Y, w = it.Size.X, h = it.Size.Y, rot = it.RotationSteps }
  end
  return list
end
local readItems = M.readItems

-- every ore in this room, by id
local function actors(st)
  local out, ores = {}, {}
  st:GetPlacedOreActors(find(ORE_CLASS), out, false)
  for _, ore in ipairs(out.OutActors or out) do
    if type(ore) == "userdata" and ore.get then ore = ore:get() end
    if alive(ore) then ores[guid(ore.Guid)] = ore end
  end
  return ores
end

function M.overlaps(W, H, list)
  local used = {}
  for _, it in ipairs(list) do
    if it.x < 0 or it.y < 0 or it.x + it.w > W or it.y + it.h > H then return "out of bounds " .. it.id end
    for y = it.y, it.y + it.h - 1 do for x = it.x, it.x + it.w - 1 do
      if used[y * W + x] then return "overlap at " .. x .. "," .. y end
      used[y * W + x] = true
    end end
  end
end
local overlaps = M.overlaps

function M.freeCells(W, H, list)
  local free = W * H
  for _, it in ipairs(list) do free = free - it.w * it.h end
  return free
end

local history = {} -- by room: { undo = { layout, ... }, redo = { layout, ... }, rule = the last sorting's }
local function past(st)
  local room = st:GetFullName()
  history[room] = history[room] or { undo = {}, redo = {} }
  return history[room]
end

-- true: descending. The way of the last sorting stays until a click finds nothing left to do, see M.plan and work; a rule
-- that was just chosen starts with ascending.
local function direction(st)
  local rule = past(st).rule
  return OPTIONS.down and (rule == nil or rule == st.AutoArrangeRule)
end

-- everything that decides how the room would be arranged
local function signature(st, extra)
  local t = { st:GetFullName(), st.StorageSize.X, st.StorageSize.Y, st.AutoArrangeRule, st.AutoArrangeStartDirection,
    tostring(st.bAutoArrangeMakeRoom), tostring(OPTIONS.turn), tostring(direction(st)), extra or "" }
  for _, it in ipairs(readItems(st)) do t[#t + 1] = it.id .. it.x .. "," .. it.y .. "," .. it.w .. "," .. it.h end
  local cells = st.AutoArrangeIgnoredCells
  for k = 1, #cells do t[#t + 1] = cells[k].X .. ":" .. cells[k].Y end
  return table.concat(t, ";")
end

---------------------------------------------------------------- the wanted order

-- what the game's own sorting looks at; also covers ores that matter more right now, for a request or a customer
local function sortInfo(pawn, ore, rule)
  local i = {}
  pawn:GetArrangeInfo(ore, i)
  local e = { priority = i.ContextPriority, quality = i.Quality, name = i.Name:ToString(), price = i.bHasPrice and i.Price or -1,
    mineral = i.MineralTypeRank, color = i.ColorRank, hue = i.Hue, rank = 0 }
  if rule == GEM_RANK then
    local name, index, mineral = {}, {}, {}
    ore:GetMajorMineral(name, index, mineral)
    e.rank = mineral.GemRank or 0
  end
  return e
end
local NOTHING = { priority = 0, quality = 0, name = "", price = -1, mineral = 99, color = 99, hue = 999, rank = 0 }

local function compare(a, b)
  for k = 1, #a do if a[k] ~= b[k] then return a[k] < b[k] end end
end

-- The game's order, read off its own arrangements: ores for the present request (low priority numbers) first, then size
-- if "make room" is on, then the chosen rule. The game sorts colors and minerals up and everything else down; here down
-- decides, and only about the rule. Ties go by name, quality and price, so that arranging twice the same way changes
-- nothing. Returns the list sorted; items that are equal by the rule itself share a key.
function M.sort(list, infos, rule, room, down)
  for _, it in ipairs(list) do
    local e, area = infos[it.id] or NOTHING, it.w * it.h
    local by = rule == QUALITY and e.quality or rule == GEM_RANK and e.rank or rule == HUE and e.color
      or rule == MINERAL and e.mineral or rule == PRICE and e.price or area
    local sign = down and -1 or 1
    it.main = { e.priority, room and rule ~= SIZE and -area or 0, sign * by }
    it.rest = { rule == HUE and sign * e.hue or 0, rule == PRICE and -area or 0, e.name, -e.quality, -e.price, it.id }
  end
  table.sort(list, function(a, b)
    local r = compare(a.main, b.main)
    if r == nil then r = compare(a.rest, b.rest) end
    return r or false
  end)
  local key = 0
  for k, it in ipairs(list) do
    if k == 1 or compare(list[k - 1].main, it.main) ~= nil then key = key + 1 end
    it.key = key
  end
  return list
end

---------------------------------------------------------------- planning

-- Grid x goes right and y goes up. The packer fills line 0 first, which is the side chosen in the game's panel; inside a
-- line it starts at the top or at the left.
local function toLines(side, W, H, x, y, w, h)
  if side == TOP then return H - y - h, x, h, w end
  if side == BOTTOM then return y, x, h, w end
  if side == RIGHT then return W - x - w, H - y - h, w, h end
  return x, H - y - h, w, h
end
local function fromLines(side, W, H, u, v, du, dv)
  if side == TOP then return v, H - u - du, dv, du end
  if side == BOTTOM then return v, u, dv, du end
  if side == RIGHT then return W - u - du, H - v - dv, du, dv end
  return u, H - v - dv, du, dv
end

-- the puzzle for the packer: what may move, in the wanted order, and what has to stay.
-- need = { w=, h= } also finds a place for an ore that is about to be added, behind the others if possible
local function puzzle(st, infos, down, need)
  local W, H, side = st.StorageSize.X, st.StorageSize.Y, st.AutoArrangeStartDirection
  local upright = side == TOP or side == BOTTOM
  local o = { U = upright and H or W, V = upright and W or H, items = {}, blocked = {}, turn = OPTIONS.turn,
    layouts = CONFIG.Layouts, need = need and { du = need.w, dv = need.h } }
  local now, locked, movable = readItems(st), {}, {}
  local function block(x, y) local u, v = toLines(side, W, H, x, y, 1, 1); o.blocked[#o.blocked + 1] = { u = u, v = v } end
  local cells = st.AutoArrangeIgnoredCells
  for k = 1, #cells do locked[cells[k].Y * W + cells[k].X] = true; block(cells[k].X, cells[k].Y) end
  for _, it in ipairs(now) do
    local fixed = false
    for y = it.y, it.y + it.h - 1 do for x = it.x, it.x + it.w - 1 do fixed = fixed or locked[y * W + x] end end
    if fixed then
      for y = it.y, it.y + it.h - 1 do for x = it.x, it.x + it.w - 1 do if not locked[y * W + x] then block(x, y) end end end
    else movable[#movable + 1] = { id = it.id, w = it.w, h = it.h } end
  end
  for k, it in ipairs(M.sort(movable, infos, st.AutoArrangeRule, st.bAutoArrangeMakeRoom, down)) do
    local _, _, du, dv = toLines(side, W, H, 0, 0, it.w, it.h)
    o.items[k] = { id = it.id, du = du, dv = dv, key = it.key }
  end
  return { o = o, now = now, W = W, H = H, side = side, down = down }
end

-- the packer's answer as places in the grid
local function read(c, r, why)
  if not r then return nil, why end
  local bad = packer.verify(c.o, r)
  if bad then return nil, "invalid plan: " .. bad end
  local target, moved = {}, 0
  for k, it in ipairs(c.now) do
    local p, t = r.placed[it.id], it
    if p then
      local x, y, w, h = fromLines(c.side, c.W, c.H, p.u, p.v, p.du, p.dv)
      t = { id = it.id, x = x, y = y, w = w, h = h, rot = p.turned and (it.rot % 2 == 0 and it.rot + 1 or it.rot - 1) or it.rot }
    end
    if t.x ~= it.x or t.y ~= it.y or t.rot ~= it.rot then moved = moved + 1 end
    target[k] = t
  end
  bad = overlaps(c.W, c.H, target)
  if bad then return nil, "invalid plan: " .. bad end
  return { now = c.now, target = target, moved = moved, down = c.down, free = M.freeCells(c.W, c.H, target) }
end

-- in one go: when buying, and for F7 away from the storage page
function M.plan(st, pawn, need)
  local infos, rule = {}, st.AutoArrangeRule
  for id, ore in pairs(actors(st)) do infos[id] = sortInfo(pawn, ore, rule) end
  local function try(down)
    local c = puzzle(st, infos, down, need)
    return read(c, packer.solve(c.o))
  end
  local down = direction(st)
  local p, why = try(down)
  if need or p and p.moved > 0 then return p, why end
  return try(not down) or p, why -- sorted that way already: turn it round
end

-- a little per frame: first the game's opinion on every ore, then the packing. Only the packing runs in a coroutine,
-- because UE4SS functions cannot be called from inside one.
local function startJob(st, sig)
  S.job = { sig = sig, st = st, rule = st.AutoArrangeRule, down = direction(st), infos = {} }
end
local function work(ms)
  local j = S.job
  j.stop = os.clock() + ms / 1000
  if not j.asked then
    for id, ore in pairs(actors(j.st)) do
      if not j.infos[id] then
        j.infos[id] = sortInfo(S.pawn, ore, j.rule)
        if os.clock() > j.stop then return end
      end
    end
    j.asked = true
  end
  if not j.co then
    j.c = puzzle(j.st, j.infos, j.down)
    j.c.o.pause = function() if os.clock() > j.stop then coroutine.yield() end end
    j.co = coroutine.create(packer.solve)
  end
  local ok, r, why = coroutine.resume(j.co, j.c.o)
  if not ok then error(r, 0) end
  if coroutine.status(j.co) ~= "dead" then return end
  local plan, reason = read(j.c, r, why)
  if not j.first and not (plan and plan.moved > 0) then -- sorted that way already: turn it round
    j.first, j.down, j.co = { plan, reason }, not j.down, nil
    return
  end
  if not plan and j.first then plan, reason = j.first[1], j.first[2] end
  S.job, S.plan, S.reason, S.planned = nil, plan, reason, j.sig
end

---------------------------------------------------------------- moving the ores

-- where an ore of that size stands when it is put there; rooms you are not looking at sit elsewhere
local function ground(st, pawn, t)
  local g = pawn:GetWorldPositionByStoragePosition({ X = t.x, Y = t.y }, { X = t.w, Y = t.h })
  g = st:PositionInOwningRoom({ X = g.X, Y = g.Y, Z = g.Z })
  return { X = g.X, Y = g.Y, Z = g.Z }
end

-- one frame of the slide; finish = true puts everything in place at once
local function slide(finish)
  local g, now, busy = glide, os.clock(), false
  local ores = actors(g.st)
  for _, e in ipairs(g.list) do
    local ore = ores[e.id]
    local p = finish and 1 or math.max(0, math.min(1, (now - g.at - e.wait) / CONFIG.GlideSeconds))
    if p < 1 then busy = true end
    if ore and e.p ~= p then
      e.p = p
      local s = 1 - (1 - p) ^ 3
      e.here = { X = e.from.X + (e.to.X - e.from.X) * s, Y = e.from.Y + (e.to.Y - e.from.Y) * s, Z = e.to.Z + e.hop * 4 * s * (1 - s) }
      g.pawn:SelectionPlace(ore, e.here)
      if e.turn ~= 0 then ore:K2_SetActorRotation({ Pitch = 0, Yaw = e.yaw - e.turn * (1 - s), Roll = 0 }, true) end
    end
  end
  if busy then return end
  glide = nil
  if not finish then g.pawn:SelectionAudioFeedback(2) end -- the sound of putting an ore down
end

-- the ores stand in their new places already; show them coming from the old ones
local function startGlide(st, pawn, ores, from, layout, steps)
  if CONFIG.GlideSeconds <= 0 then return end
  local side, W, H, list = st.AutoArrangeStartDirection, st.StorageSize.X, st.StorageSize.Y, {}
  for _, t in ipairs(layout) do
    local a, b = from[t.id], ground(st, pawn, t)
    local turn = (t.rot - steps[t.id]) % 4 * 90
    if turn == 270 then turn = -90 end
    if a and ores[t.id] and (turn ~= 0 or math.abs(a.X - b.X) + math.abs(a.Y - b.Y) > 0.01) then
      local u = toLines(side, W, H, t.x, t.y, t.w, t.h)
      local area = t.w * t.h -- small pieces hop over the rocks
      list[#list + 1] = { id = t.id, from = a, to = b, yaw = t.rot * 90, turn = turn, wait = 0.08 * u / math.max(W, H),
        hop = (area <= 2 and 16 or area <= 6 and 11 or 3) + #list * 0.05 }
    end
  end
  if #list == 0 then return end
  glide = { st = st, pawn = pawn, at = os.clock(), list = list }
  slide()
end

function M.apply(st, pawn, layout, smooth)
  local items = st.PlacedItems
  if #items ~= #layout then return false, T.changed end
  local ores, target, from, steps = actors(st), {}, {}, {}
  for _, t in ipairs(layout) do target[t.id] = t end
  for k = 1, #items do
    local it = items[k]
    local id = guid(it.GUID)
    local t = target[id]
    if not t then return false, T.changed end
    local w, h = it.Size.X, it.Size.Y
    if not (t.w == w and t.h == h or t.w == h and t.h == w) then return false, T.resized end
    if not ores[id] then return false, T.loading end
    if st:HasQuickstoneMoveReservation(it.GUID) then return false, T.moving end
  end
  if smooth then
    for _, it in ipairs(readItems(st)) do from[it.id], steps[it.id] = ground(st, pawn, it), it.rot end
    if glide then for _, e in ipairs(glide.list) do if e.here then from[e.id] = e.here end end end
  end
  glide = nil
  if S then pawn:SelectionReset() end -- the game, too, drops the player's selection before it arranges
  for k = 1, #items do
    local it = items[k]
    local t = target[guid(it.GUID)]
    it.Position.X, it.Position.Y = t.x, t.y
    it.Size.X, it.Size.Y = t.w, t.h
    it.RotationSteps = t.rot
  end
  -- the sync call updates size and rotation only; SelectionPlace is the game's own "put it here" step
  for _, t in ipairs(layout) do
    st:SyncVoxelWorldCtlFromStorage(ores[t.id], true, false)
    pawn:SelectionPlace(ores[t.id], ground(st, pawn, t))
  end
  if smooth then startGlide(st, pawn, ores, from, layout, steps) end
  return true
end

---------------------------------------------------------------- arrange, undo, redo

local function remember(st, layout)
  local h = past(st)
  h.redo = {}
  h.undo[#h.undo + 1] = layout
  if #h.undo > CONFIG.UndoSteps then table.remove(h.undo, 1) end
end
M.past = past

-- a short message under the bar
local function say(s, bad)
  log("%s", s)
  if S then S.note = { text = s, bad = bad, till = os.clock() + (bad and 5 or 3.5) } end
end

local function rest(free) return free == 0 and T.noneLeft or "" end

local function carryOut(st, pawn, p, smooth)
  if p.moved == 0 then say(T.sorted .. rest(p.free)) return end
  local ok, why = M.apply(st, pawn, p.target, smooth)
  if not ok then say(why, true) return end
  remember(st, p.now)
  past(st).rule = st.AutoArrangeRule
  if OPTIONS.down ~= p.down then OPTIONS.down = p.down; saveOptions() end
  say((p.down and T.movedDown or T.movedUp):format(p.moved) .. rest(p.free))
end

-- the game's own arrangement, with undo and the slide added
local function original(st, pawn)
  if glide then slide(true) end
  local before, from, steps, was = readItems(st), {}, {}, {}
  for _, it in ipairs(before) do from[it.id], steps[it.id], was[it.id] = ground(st, pawn, it), it.rot, it end
  pawn[EVENT](pawn)
  local after, moved = readItems(st), 0
  for _, it in ipairs(after) do
    local b = was[it.id]
    if not b or b.x ~= it.x or b.y ~= it.y or b.rot ~= it.rot then moved = moved + 1 end
  end
  if moved == 0 then say(T.originalSame) return end
  remember(st, before)
  if S then startGlide(st, pawn, actors(st), from, after, steps) end
  say(T.originalMoved:format(moved) .. rest(M.freeCells(st.StorageSize.X, st.StorageSize.Y, after)))
end

function M.arrange()
  local st, pawn = M.findStorage()
  if not st then say(pawn, true) return end
  if not OPTIONS.smart then original(st, pawn) return end
  if not S then
    local p, why = M.plan(st, pawn)
    if p then carryOut(st, pawn, p) else log("no plan: %s", tostring(why)) end
    return
  end
  S.go = true -- carried out as soon as the plan for the present layout is ready, see tick
end

local function travel(from, to)
  local st, pawn = M.findStorage()
  if not st then say(pawn, true) return end
  local h = past(st)
  local layout = table.remove(h[from])
  if not layout then say(T[from .. "None"]) return end
  local now, old, target = readItems(st), {}, {}
  for _, t in ipairs(layout) do old[t.id] = t end
  for k, it in ipairs(now) do -- ores that came later stay where they are
    local t = old[it.id]
    target[k] = t and (t.w == it.w and t.h == it.h or t.w == it.h and t.h == it.w) and t or it
  end
  if overlaps(st.StorageSize.X, st.StorageSize.Y, target) then h[from][#h[from] + 1] = layout; say(T[from .. "Blocked"], true) return end
  local ok, why = M.apply(st, pawn, target, S ~= nil)
  if not ok then h[from][#h[from] + 1] = layout; say(why, true) return end
  h[to][#h[to] + 1] = now
  say(T[from .. "Done"])
end
function M.undo() travel("undo", "redo") end
function M.redo() travel("redo", "undo") end

---------------------------------------------------------------- buying

-- rooms a new ore may go to, the game's default one first
local function depositRooms(pawn)
  local rooms, pages = {}, first("OreStoragePages")
  if pages then
    local default = pages:DefaultDepositRoom()
    for i = 0, #pages.Managers - 1 do
      local ok, s = pcall(function() return pages:GetOpenDepositStorage(i) end)
      if ok and alive(s) then table.insert(rooms, i == default and 1 or #rooms + 1, s) end
    end
  end
  if #rooms == 0 and alive(pawn.StorageMgr) then rooms[1] = pawn.StorageMgr end
  return rooms
end

-- Buying happens in two steps, because the game charges before it stores the ore, and because the
-- bazaar asks "can this be bought?" every frame for whatever is under the cursor.
--   1. M.offer    the game said no: work out on paper whether packing would make room. Moves nothing.
--   2. M.commit   the money check just passed: carry out that plan. If it fails, the payment is refused.
local pending, answers, answerCount = nil, {}, 0

local function anyRoomFits(rooms, size)
  for _, st in ipairs(rooms) do if st:CanFitItem(size) then return true end end
  return false
end

function M.offer(ore)
  pending = nil
  if not OPTIONS.buy or not alive(ore) then return false end -- the bazaar asks even with nothing under the cursor
  local pawn = first("BP_OreStorage_C")
  if not pawn or pawn.InDrag then return false end
  local fp = ore:GetDepositFootprint()
  local size = { X = fp.X, Y = fp.Y }
  if size.X < 1 or size.Y < 1 then return false end
  local rooms = depositRooms(pawn)
  if anyRoomFits(rooms, size) then return false end -- refused for some other reason, not our business
  for _, st in ipairs(rooms) do
    if not st.bIsDragging then
      local key = signature(st, size.X .. "x" .. size.Y)
      local p = answers[key]
      if p == nil then
        local why
        p, why = M.plan(st, pawn, { w = size.X, h = size.Y })
        if not p then p = false; log("%dx%d ore: no room even after packing (%s)", size.X, size.Y, why) end
        if answerCount >= 50 then answers, answerCount = {}, 0 end
        answers[key] = p; answerCount = answerCount + 1
      end
      if p then pending = { st = st, pawn = pawn, size = size, plan = p }; return true end
    end
  end
  return false
end

-- true: go ahead with the payment, false: stop it
function M.commit()
  local o = pending
  pending = nil
  if not o then return true end
  if not alive(o.st) or not alive(o.pawn) then return false end
  if anyRoomFits(depositRooms(o.pawn), o.size) then return true end
  local ok, why = M.apply(o.st, o.pawn, o.plan.target)
  if not ok then log("purchase stopped, could not make room: %s", why); return false end
  if not o.st:CanFitItem(o.size) then
    M.apply(o.st, o.pawn, o.plan.now)
    log("purchase stopped, the game still found no room")
    return false
  end
  remember(o.st, o.plan.now)
  log("made room for a %dx%d ore, moved %d of %d items", o.size.X, o.size.Y, o.plan.moved, #o.plan.target)
  return true
end

---------------------------------------------------------------- widgets

local MARK = 1.3125 -- an odd minimum height that tells our boxes from the game's
local COLLAPSED, NO_CLICKS = 1, 3 -- ESlateVisibility
local CENTER = 2 -- alignment
local function rgba(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local CREAM, GOLD, RED = rgba(0.62, 0.58, 0.50), rgba(1, 0.70, 0.24), rgba(0.90, 0.26, 0.17)
local function pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end

local function construct(class, outer)
  local o = StaticConstructObject(find("/Script/UMG." .. class), outer)
  if not alive(o) then error("could not create " .. class, 0) end
  return o
end
local function create(pc, path)
  local o = find("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, find(path), pc)
  if not alive(o) then error("could not create " .. path, 0) end
  return o
end
-- texts have to be set through the engine, a plain assignment would share memory
local function setText(o, property, s)
  find("/Script/Engine.Default__KismetSystemLibrary"):SetTextPropertyByName(o, FName(property), FText(s))
end
local function wrapped(page, child)
  local s = construct("SizeBox", page)
  s.MinDesiredHeight = MARK
  s:SetContent(child)
  return s
end

-- the game's buttons make their own tooltip out of this text
local function explain(b, s) setText(b, "TooltipTextGCMC", s) end

-- one of the game's own icon buttons
local function icon(texture, tip, size, run)
  local b = create(S.pc, WIDGETS .. "WBP_GCMCButton.WBP_GCMCButton_C")
  b.Texture = find(texture)
  b.EnableIcon, b.EnableFrame, b.AutoHoverAnim, b.EnableSound, b.BlockWorkpawnInput, b.TextWithButton = true, true, true, true, true, false
  setText(b, "Text", ""); setText(b, "Text_WithIcon", ""); explain(b, tip)
  local s = wrapped(S.page, b)
  s:SetWidthOverride(size); s:SetHeightOverride(size)
  local e = { w = b, box = s, run = run, inner = b.Button }
  S.buttons[#S.buttons + 1] = e
  return e
end
local function named(path, n) return path .. n .. "." .. path:match("[^/]*$") .. n end

-- boxes left over from an earlier start of this mod
local function clear(panel)
  local boxClass = find("/Script/UMG.SizeBox")
  for i = panel:GetChildrenCount() - 1, 0, -1 do
    local c = panel:GetChildAt(i)
    if alive(c) and c:IsA(boxClass) and c.MinDesiredHeight == MARK then panel:RemoveChildAt(i) end
  end
end

function M.toggle(name)
  OPTIONS[name] = not OPTIONS[name]
  saveOptions()
  say(T[name .. (OPTIONS[name] and "On" or "Off")])
end

local function build()
  local page = S.page
  S.buttons = { { w = page.Button_AutoArrange, inner = page.Button_AutoArrange.Button, run = M.arrange } }
  explain(page.Button_AutoArrange, T.arrange) -- these two have no tooltip in the game
  explain(page["Button_自动整理设置"], T.settings)
  -- the bar: undo and redo behind the game's button
  local bar = page.AutoArrangeControls_0
  clear(bar)
  S.undo = icon(named(PACK, "Undo_256x256"), T.undo, 50, M.undo)
  S.redo = icon(named(PACK, "Redo_256x256"), T.redo, 50, M.redo)
  for _, e in ipairs({ S.undo, S.redo }) do
    bar:AddChildToHorizontalBox(e.box):SetPadding(pad(10, 0, 0, 0))
    e.w:Refresh_1()
  end
  -- the panel: one more group behind the game's three
  local model = page["WBP_GCMCWindow_自动整理_排序规则"]
  local row = model.Slot.Parent
  clear(row)
  local win = create(S.pc, WIDGETS .. "WBP_GCMCWindow.WBP_GCMCWindow_C")
  local shade = model["Border Brush Color"]
  win.ShowRec, win.WindowStyle, win["Border Brush Color"] = model.ShowRec, model.WindowStyle, rgba(shade.R, shade.G, shade.B, shade.A)
  local col, line = construct("VerticalBox", win), construct("HorizontalBox", win)
  local title = create(S.pc, "/Game/AGCMC/UIMisc/TextStyles/WBP_GCMCText.WBP_GCMCText_C")
  setText(title, "Text", T.group)
  local slot = col:AddChildToVerticalBox(title)
  slot:SetPadding(pad(5, 5, 5, 5)); slot:SetHorizontalAlignment(CENTER)
  local rule = construct("SizeBox", win) -- as wide as the group, not wider
  rule:SetWidthOverride(0)
  rule:SetContent(create(S.pc, WIDGETS .. "WBP_GCMCLine.WBP_GCMCLine_C"))
  col:AddChildToVerticalBox(rule)
  col:AddChildToVerticalBox(line):SetHorizontalAlignment(CENTER)
  S.switches = {}
  for _, d in ipairs({ { "smart", "SnapToGrid" }, { "turn", "Reset" }, { "buy", "Cash_BagMoney" } }) do
    local e = icon(named(ICONS, d[2]), T[d[1]], 60, function() M.toggle(d[1]) end)
    line:AddChildToHorizontalBox(e.box):SetPadding(pad(10, 10, 10, 10))
    e.w:Refresh_1()
    S.switches[d[1]] = e
  end
  win.NamedSlot:SetContent(col)
  local group = wrapped(page, win)
  row:AddChildToHorizontalBox(group):SetPadding(pad(45, 0, 0, 0))
  -- the line below
  local column = page.VerticalBox_AutoArrange
  clear(column)
  local back, tb = construct("Border", page), construct("TextBlock", page)
  local brush = back.Background
  brush.DrawAs = 4 -- rounded box
  brush.TintColor = { SpecifiedColor = rgba(0.010, 0.008, 0.007, 0.78), ColorUseRule = 0 }
  brush.OutlineSettings.RoundingType = 0
  brush.OutlineSettings.CornerRadii = { X = 3, Y = 3, Z = 3, W = 3 }
  brush.OutlineSettings.Width = 0
  back:SetPadding(pad(12, 2, 12, 3))
  local font = StaticFindObject("/Game/AGCMC/UIMisc/Fonts/SourceHanSerifSC-SemiBold_Font.SourceHanSerifSC-SemiBold_Font")
  if alive(font) then tb.Font.FontObject = font; tb.Font.TypefaceFontName = FName("None") end
  tb.Font.Size = 12
  back:SetContent(tb)
  S.line, S.lineBox = tb, wrapped(page, back)
  S.lineBox:SetVisibility(NO_CLICKS)
  slot = column:AddChildToVerticalBox(S.lineBox)
  slot:SetHorizontalAlignment(CENTER); slot:SetPadding(pad(0, 5, 0, 0))
  S.at = { undo = S.undo.box:GetAddress(), redo = S.redo.box:GetAddress(), group = group:GetAddress(), line = S.lineBox:GetAddress() }
end

-- is everything of ours still where we put it? Asked every frame, from the page down, before any of it is used
local function holds(panel, address)
  for i = panel:GetChildrenCount() - 1, 0, -1 do -- ours came last
    local c = panel:GetChildAt(i)
    if alive(c) and c:GetAddress() == address then return true end
  end
  return false
end
local function intact(page)
  local bar, at = page.AutoArrangeControls_0, S.at
  return holds(bar, at.redo) and holds(bar, at.undo) and holds(page.VerticalBox_AutoArrange, at.line)
    and holds(page["WBP_GCMCWindow_自动整理_排序规则"].Slot.Parent, at.group)
end

-- the game's button does its work through this event; while the page is open we answer it instead
local function takeOver(on)
  local page = alive(S.pawn) and S.pawn.WBP_Storage
  if not alive(page) or page:GetAddress() ~= S.pageAt then return end
  local d = page.On_AutoArrange
  d:Remove(S.pawn, EVENT)
  if not on then d:Add(S.pawn, EVENT) end
end

-- only touch a widget when something changed
local function show(key, value, run) if S.shown[key] ~= value then S.shown[key] = value; run(value) end end

local function refresh(now)
  if S.note and now > S.note.till then S.note = nil end
  local s, color = "", CREAM
  if S.note then s, color = S.note.text, S.note.bad and RED or GOLD
  elseif S.free then s = S.free == 0 and T.full or T.free:format(S.free) end
  show("line", s, function(v) S.line:SetText(FText(v)) end)
  show("color", color, function(v) S.line:SetColorAndOpacity({ SpecifiedColor = v, ColorUseRule = 0 }) end)
  show("box", s == "" and COLLAPSED or NO_CLICKS, function(v) S.lineBox:SetVisibility(v) end)
  for name, e in pairs(S.switches) do show(name, OPTIONS[name], function(v) e.w:SetHighlighted(v) end) end
  local h = S.room and history[S.room] or { undo = {}, redo = {} }
  show("undo", #h.undo > 0, function(v) S.undo.w:SetEnable(v) end)
  show("redo", #h.redo > 0, function(v) S.redo.w:SetEnable(v) end)
end

local function clicked(b)
  local was = b.down
  b.down = b.inner:IsPressed()
  return was and not b.down and b.inner:IsHovered()
end

---------------------------------------------------------------- every frame while the storage page is open

local pc_, nextLook, failures = nil, 0, 0

function M.close()
  if glide then pcall(slide, true) end
  local s = S
  if s then pcall(takeOver, false) end
  S = nil
end

local function open(pawn, pc)
  local page = pawn.WBP_Storage
  if not alive(page) then return end
  S = { pawn = pawn, pc = pc, page = page, pawnAt = pawn:GetAddress(), pageAt = page:GetAddress(), shown = {}, look = 0 }
  language()
  takeOver(true)
  build()
end

function M.tick()
  local now = os.clock()
  if not S then
    if now < nextLook then return end
    nextLook = now + 0.1
    if not alive(pc_) then
      nextLook = now + 1
      pc_ = first("BP_GCMCPlayerController_C")
      if not pc_ then return end
    end
    local pawn = pc_.Pawn
    local class = StaticFindObject(STORAGE_CLASS)
    if not alive(pawn) or not alive(class) or not pawn:IsA(class) then return end
    open(pawn, pc_)
    if not S then return end
  end
  -- still the same page? Nothing of ours may be touched once the game has thrown it away.
  local pawn = alive(pc_) and pc_.Pawn
  if not alive(pawn) or pawn:GetAddress() ~= S.pawnAt or not alive(pawn.WBP_Storage) or pawn.WBP_Storage:GetAddress() ~= S.pageAt then
    M.close()
    return
  end
  if not intact(pawn.WBP_Storage) then -- somebody took our widgets away: make new ones, but not over and over
    M.close()
    nextLook = now + 1
    return
  end
  for _, b in ipairs(S.buttons) do if clicked(b) then b.run() end end
  if glide then slide(pawn.LMBPressing or pawn.InDrag) end
  if now >= S.look then -- four times a second: has anything changed?
    S.look = now + 0.25
    if language() then M.close() return end -- comes back at once in the new language
    takeOver(true)
    local st = viewed(pawn)
    if st then
      local sig = signature(st)
      if sig ~= S.sig then
        S.sig, S.since, S.room = sig, now, st:GetFullName()
        if S.job and S.job.sig ~= sig then S.job = nil end
        S.free = M.freeCells(st.StorageSize.X, st.StorageSize.Y, readItems(st))
      end
      if OPTIONS.smart and S.planned ~= sig and not S.job and (S.go or now - S.since > 0.4 and not glide) then startJob(st, sig) end
    end
  end
  if S.go then
    local st, why = M.findStorage()
    if not st then S.go = nil; say(why, true)
    else
      local sig = signature(st)
      if S.planned == sig then
        S.go = nil
        if S.plan then carryOut(st, pawn, S.plan, true); S.look = 0
        else log("no plan: %s", tostring(S.reason)); say(T.noBetter) end
      elseif not S.job or S.job.sig ~= sig then startJob(st, sig) end
    end
  end
  if S.job then work(S.go and 8 or CONFIG.SliceMs) end
  refresh(now)
end

function M.state() return S, glide end

---------------------------------------------------------------- start

local function guarded(fn)
  return function()
    ExecuteInGameThread(function()
      if not S then pcall(language) end -- on the page, the page itself notices a new language and rebuilds
      local ok, err = pcall(fn)
      if not ok then log("ERROR %s", tostring(err)) end
    end)
  end
end
-- Ctrl+Z and Ctrl+Y belong to the storage page only
local function onPage(fn) return guarded(function() if S then fn() end end) end

loadOptions()
if not STORAGE_ARRANGER_NO_KEYS then
  RegisterKeyBind(CONFIG.Key, guarded(M.arrange))
  RegisterKeyBind(CONFIG.Key, { ModifierKey.CONTROL }, guarded(M.undo))
  RegisterKeyBind(Key.Z, { ModifierKey.CONTROL }, onPage(M.undo))
  RegisterKeyBind(Key.Y, { ModifierKey.CONTROL }, onPage(M.redo))
  -- callbacks after the game's own function; returning a value replaces its answer, nil keeps it
  RegisterHook("/Script/GCMC.StorageDepositButton:CanPurchaseOre", function() end, function(_, Result, Ore)
    if Result:get() then pending = nil; return end
    local ok, yes = pcall(M.offer, Ore:get())
    if not ok then pending = nil; log("ERROR %s", tostring(yes)); return end
    if yes then return true end
  end)
  RegisterHook("/Script/GCMC.StorageDepositButton:CheckOrePayment", function() end, function(_, Result)
    if not pending then return end
    if not Result:get() then pending = nil; return end
    local ok, go = pcall(M.commit)
    if not ok then log("ERROR %s", tostring(go)) end
    if not (ok and go) then return false end
  end)
  RegisterLoadMapPreHook(function() S, glide, pc_, pending, history = nil, nil, nil, nil, {} end) -- everything from the old level is gone
  LoopInGameThreadWithDelay(1, function()
    if failures >= 3 then return end
    local ok, err = pcall(M.tick)
    if ok then return end
    failures = failures + 1
    log("ERROR %s", tostring(err))
    pcall(M.close)
    nextLook = os.clock() + 5
    if failures >= 3 then log("the buttons on the storage page are off after 3 errors; F7 and buying still work") end
  end)
  log("ready")
end
return M
