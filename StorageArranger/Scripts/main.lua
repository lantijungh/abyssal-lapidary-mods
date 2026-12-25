-- StorageArranger for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- Works inside the storage page's own auto-arrange:
--   Auto-Sort, F7      sorts the room the way the game's panel says, in neat rows; no space is set aside for new ore
--                      again on a sorted room: the other way round, ascending and descending in turn. Another key: key_sort in options.txt
--   two new buttons    undo and redo, also Ctrl+Z and Ctrl+Y (Ctrl+F7 undoes too)
--   settings panel     direction, sorting, "make room" and ignored cells are the game's own and are respected; below the game's
--                      sort rules is a row with more of them, such as weight and breakage; the new group switches smart
--                      packing (off: the game's own way), turning, making room
--   line below         free cells, and what the last click did
-- Makes room, whatever puts ore into the storage: buying, the workbench, the machines, auctions, visitors. When the ore
-- does not fit but would after sorting, the storage is sorted just before the ore goes in.
-- The words are in texts.lua and follow the game's language.
-- Save files are never touched; only the running game's storage layout changes.

local CONFIG = {
  Layouts = 1200,          -- layouts tried for one arrangement, about 50 ms of work for 50 ores and 200 ms for 240
  SliceMs = 2,             -- of that per frame, so that the game does not stutter
  NeatMs = 60,             -- making room: once there is a layout with room, look for a neater one for so long; more makes no visible difference
  GlideSeconds = 0.32,     -- how long ores slide to their new places, 0 = jump
  UndoSteps = 20,
}

local ROOT = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[\\/])[Ss]cripts[\\/]")
do -- UE4SS gives this path in UTF-8, but Lua opens files in the letters of the player's Windows: with a Steam library in a folder
  -- such as D:\游戏 it would find nothing. The game runs in the folder of its exe, and from there the way has plain letters only.
  local here = io.open(ROOT .. "Scripts/main.lua", "r")
  if here then here:close() else ROOT = ROOT:match("^.*[\\/][Ww]in64[\\/](.*)$") or ROOT end
end
-- Started from the Workshop folder, where another mod such as WorkshopLoader runs what the player has subscribed to? Then
-- a copy in the game folder comes first, also one that is switched off or of an older version: twice at a time is no good.
do
  local library = ROOT:match("^(.*[\\/])workshop[\\/]content[\\/]3797790[\\/]")
  local copy = library and io.open(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/StorageArranger/Scripts/main.lua", "r")
  if copy then
    copy:close()
    print("[StorageArranger] the copy in the game folder is used, the one from the Workshop stays off\n")
    return
  end
end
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

-- UE4SS takes only UTF-8 here and stops with an error at anything else, such as a path with a Chinese user name in it
local function log(fmt, ...)
  local s = "[StorageArranger] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?")))
end
-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always.
-- That check only works for objects fetched in this very frame. The game frees what it no longer uses (a closed window, a
-- sold ore) within a minute, and touching such a leftover crashes too. So nothing but the player and the storage itself
-- is kept from frame to frame; ores are looked up again, and our own widgets are found from the page down first.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
-- The one object of its kind in a level. Going through all objects of the game to find it takes milliseconds, asking for it by its
-- name does not. So the names are kept until the next level is loaded.
local names = {}
local function only(class)
  local o = names[class] and StaticFindObject(names[class])
  if alive(o) then return o end
  o = first(class)
  names[class] = o and o:GetFullName():match("^%S+ (.+)$")
  return o
end
-- A part of a widget. In another version of the game it may be missing, and that does not come back as nil but as a null object.
local function part(o, name)
  local p = o[name]
  if alive(p) then return p end
  error("the game has no " .. name, 0)
end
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
  local known = code -- zh-Hant-TW, zh-Hant, zh: the closest one there is
  while known and not TEXTS[known] do known = known:match("^(.+)%-") end
  spoken, T = code, TEXTS[known] or TEXTS.en
  return true
end
local function guid(g)
  return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

---------------------------------------------------------------- sort rules that the game does not have

-- the answer of a function that has it in a parameter, whatever that is called; -1 while the game is still working it out
local function told(ore, name) local t = {}; ore[name](ore, t); local _, v = next(t); return v or -1 end
local function weight(ore) local v = told(ore, "GetNetWeight"); return v >= 0 and v or nil end
-- in tenths of a percent, as exact as the game shows it
local function share(v) return v >= 0 and math.floor(v * 1000 + 0.5) or nil end
local function gemRank(ore)
  local name, index, mineral = {}, {}, {}
  ore:GetMajorMineral(name, index, mineral)
  return mineral.GemRank or 0
end

-- What each of them looks at: a group, low ones come first whichever way it is sorted, and the number that is sorted by in it,
-- nil if there is none yet. All of it is something the game tells the player, on the card of an ore or at the tables.
local OWN = {
  facet = function(ore) -- can go on the faceting table; needs some work first; its mineral is not for faceting
    return ore:IsValidFacetTarget() and 0 or ore:IsValidFacetTarget_MaterialType() and 1 or 2, weight(ore)
  end,
  weight = function(ore) return 0, weight(ore) end,
  breakage = function(ore) return 0, share(told(ore, "GetDamagedRatio")) end,
  quickening = function(ore) return 0, ore.AnomalyVariantDetected == true and share(ore:GetMajorAnomalyVariantRatio()) or 0 end,
  corruption = function(ore) return 0, share(ore.FacetTarget_CorruptedRatio) end,
  impurity = function(ore) -- plain rock comes last
    local purity = ore:GetPurity()
    return gemRank(ore) > 0 and 0 or 1, purity >= 0 and share(math.max(0, 1 - purity)) or nil
  end,
}
-- The ones that are on, by room: { rule = one of the above, up = small numbers first }. The game's rule for the room stays as it
-- is, because it goes into the save, and counts again as soon as the player picks one of the game's.
local chosen = {}
local noOwn = false -- there are no buttons for them, so they do not count
local LAST = 9 -- the group of ores of which the game has no number yet
local failed = {} -- said once: by rule
local function ownInfo(rule, ore)
  local ok, group, value = pcall(OWN[rule], ore)
  if not ok and not failed[rule] then failed[rule] = true; log("ERROR no %s of an ore: %s", rule, tostring(group)) end
  if ok and value then return group, value end
  return LAST, 0
end

---------------------------------------------------------------- options, kept in a small file next to this mod

-- buy: make room for new ore, not only when buying; down: the last sorting was a descending one
local OPTIONS = { smart = true, turn = true, buy = true, down = false }
M.options = OPTIONS
-- the hotkey: any name from UE4SS's table Key. The Mods Manager reads this line and options.txt too, keep the form of both.
local KEYS = { key_sort = "F7" }
local KEY_NOTE = "# 快捷键，改好后重启游戏。The hotkey, restart the game after a change: F1 - F12, A - Z, NUM_ONE, HOME ..."
local hotkey = KEYS.key_sort -- the one in use

-- the lines of options.txt; nil if there is no such file
local function optionLines()
  local f = io.open(ROOT .. "options.txt", "r")
  if not f then return end
  local lines = {}
  for line in f:lines() do lines[#lines + 1] = #lines == 0 and line:gsub("^\239\187\191", "") or line end -- some editors put a mark in front
  f:close()
  return lines
end
local function option(line) return line:match("^%s*([%w_]+)%s*=%s*([%w_]*)") end

-- Switches change while the game runs, and the player or the manager may have changed the file in the meantime. So only
-- the switches are written anew, and our sort rules, one line for a room: rule_1=weight, rule_1=weight_up the other way round,
-- rule_1=game when the game's own rule counts. Everything else stays as it is in the file.
local function saveOptions()
  local lines, there, now, order = optionLines() or {}, {}, {}, {}
  for room, r in pairs(chosen) do now["rule_" .. room] = r.rule .. (r.up and "_up" or ""); order[#order + 1] = "rule_" .. room end
  table.sort(order)
  for k, on in pairs(OPTIONS) do now[k] = on and "1" or "0" end
  for i, line in ipairs(lines) do
    local k = option(line)
    if k then there[k] = true end
    if k and (now[k] or k:find("^rule_%d+$")) then lines[i] = k .. "=" .. (now[k] or "game") end
  end
  for i, k in ipairs({ "smart", "turn", "buy", "down" }) do table.insert(order, i, k) end
  for _, k in ipairs(order) do if not there[k] then lines[#lines + 1] = k .. "=" .. now[k] end end
  if not there.key_sort then lines[#lines + 1] = KEY_NOTE; lines[#lines + 1] = "key_sort=" .. KEYS.key_sort end
  local f = io.open(ROOT .. "options.txt", "w")
  if not f then log("could not save the options") return end
  f:write(table.concat(lines, "\n"), "\n")
  f:close()
end
local function loadOptions()
  local lines, name = optionLines(), nil
  for _, line in ipairs(lines or {}) do
    local k, v = option(line)
    local room, rule = k and k:match("^rule_(%d+)$"), v and v:gsub("_up$", "")
    if k == "key_sort" then name = v
    elseif room and OWN[rule] then chosen[tonumber(room)] = { rule = rule, up = rule ~= v }
    elseif k and OPTIONS[k] ~= nil and v:find("^%d") then OPTIONS[k] = v:sub(1, 1) == "1" end
  end
  if not name then saveOptions() return end -- the first start, or a file of a version without this setting
  if Key[name:upper()] then hotkey = name:upper()
  else log("options.txt: there is no key called \"%s\", using %s", name, hotkey) end
end

---------------------------------------------------------------- the storage

local S -- the open storage page: pawn, page, our widgets, the plan worked out for the present layout
local glide -- ores sliding to their places

-- the room on the open page
local function shown() local m = S.pawn.StorageMgr; local st = alive(m) and m:GetViewedStorage(); return alive(st) and st or nil end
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
  local st, pawn = viewed(S and S.pawn or only("BP_OreStorage_C"))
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

local history = {} -- by room: { undo = { layout, ... }, redo = { layout, ... }, rule = the last sorting's, number = the room's }
local function past(st)
  local room = st:GetFullName()
  history[room] = history[room] or { undo = {}, redo = {} }
  return history[room]
end

-- which room it is, counted from 1 as the game does; 0 if the game does not say
local function number(st)
  local h = past(st)
  if h.number then return h.number end
  local pages = only("OreStoragePages")
  for i = 0, pages and #pages.Managers - 1 or -1 do
    local s = pages:GetOpenDepositStorage(i)
    if alive(s) and s:GetAddress() == st:GetAddress() then h.number = i + 1 end
  end
  return h.number or 0
end
-- our own rule for the room, nil while the game's counts
local function own(st) return not noOwn and next(chosen) and chosen[number(st)] or nil end
-- what the room is sorted by: a name from OWN or a number of the game's
local function ruleOf(st) local r = own(st) return r and r.rule or st.AutoArrangeRule end

-- true: descending. The way of the last sorting stays until a click finds nothing left to do, see M.plan and work. A rule
-- that was just chosen starts with ascending if it is the game's; ours are for finding the heaviest, the most broken and so
-- on, they start with descending.
local function direction(st)
  local r, rule = own(st), past(st).rule
  if r then return not r.up end
  return OPTIONS.down and (rule == nil or rule == st.AutoArrangeRule)
end

-- everything that decides how the room would be arranged
local function signature(st, extra)
  local t = { st:GetFullName(), st.StorageSize.X, st.StorageSize.Y, ruleOf(st), st.AutoArrangeStartDirection,
    tostring(st.bAutoArrangeMakeRoom), tostring(OPTIONS.turn), tostring(direction(st)), extra or "" }
  for _, it in ipairs(readItems(st)) do t[#t + 1] = it.id .. it.x .. "," .. it.y .. "," .. it.w .. "," .. it.h end
  local cells = st.AutoArrangeIgnoredCells
  for k = 1, #cells do t[#t + 1] = cells[k].X .. ":" .. cells[k].Y end
  return table.concat(t, ";")
end

---------------------------------------------------------------- the wanted order

-- what the game's own sorting looks at, or ours; also covers ores that matter more right now, for a request or a customer
local function sortInfo(pawn, ore, rule)
  local i = {}
  pawn:GetArrangeInfo(ore, i)
  local e = { priority = i.ContextPriority, quality = i.Quality, name = i.Name:ToString(), price = i.bHasPrice and i.Price or -1,
    mineral = i.MineralTypeRank, color = i.ColorRank, hue = i.Hue, rank = 0 }
  if rule == GEM_RANK then e.rank = gemRank(ore) end
  if OWN[rule] then e.group, e.value = ownInfo(rule, ore) end
  return e
end
local NOTHING = { priority = 0, quality = 0, name = "", price = -1, mineral = 99, color = 99, hue = 999, rank = 0, group = LAST, value = 0 }

local function compare(a, b)
  for k = 1, #a do if a[k] ~= b[k] then return a[k] < b[k] end end
end

-- The game's order, read off its own arrangements: ores for the present request (low priority numbers) first, then size
-- if "make room" is on, then the chosen rule. The game sorts colors and minerals up and everything else down; here down
-- decides, and only about the rule. Ties go by name, quality and price, so that arranging twice the same way changes
-- nothing. A rule of our own is there to find an ore by, so size only comes after it. Returns the list sorted; items that are
-- equal by the rule itself share a key.
function M.sort(list, infos, rule, room, down)
  local ours = OWN[rule] ~= nil
  for _, it in ipairs(list) do
    local e, area = infos[it.id] or NOTHING, it.w * it.h
    local by = ours and e.value or rule == QUALITY and e.quality or rule == GEM_RANK and e.rank or rule == HUE and e.color
      or rule == MINERAL and e.mineral or rule == PRICE and e.price or area
    local sign = down and -1 or 1
    it.main = { e.priority, ours and e.group or room and rule ~= SIZE and -area or 0, sign * by }
    it.rest = { rule == HUE and sign * e.hue or 0, (rule == PRICE or ours and room) and -area or 0, e.name, -e.quality, -e.price, it.id }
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
-- need = { {w=, h=}, ... } also finds places for ores that are about to be added, behind the others if possible.
-- stuck = { [id] = true } ores that have to stay as well, leaving = id of an ore that will be gone by then
local function puzzle(st, infos, down, need, stuck, leaving)
  local W, H, side = st.StorageSize.X, st.StorageSize.Y, st.AutoArrangeStartDirection
  local upright = side == TOP or side == BOTTOM
  local o = { U = upright and H or W, V = upright and W or H, items = {}, blocked = {}, turn = OPTIONS.turn,
    layouts = CONFIG.Layouts, need = {} }
  for k, n in ipairs(need or {}) do o.need[k] = { du = n.w, dv = n.h } end
  local now, locked, movable = readItems(st), {}, {}
  local function block(x, y) local u, v = toLines(side, W, H, x, y, 1, 1); o.blocked[#o.blocked + 1] = { u = u, v = v } end
  local cells = st.AutoArrangeIgnoredCells
  for k = 1, #cells do locked[cells[k].Y * W + cells[k].X] = true; block(cells[k].X, cells[k].Y) end
  for _, it in ipairs(now) do
    local fixed = stuck and stuck[it.id]
    for y = it.y, it.y + it.h - 1 do for x = it.x, it.x + it.w - 1 do fixed = fixed or locked[y * W + x] end end
    if fixed and it.id ~= leaving then
      for y = it.y, it.y + it.h - 1 do for x = it.x, it.x + it.w - 1 do if not locked[y * W + x] then block(x, y) end end end
    elseif it.id ~= leaving then movable[#movable + 1] = { id = it.id, w = it.w, h = it.h } end
  end
  for k, it in ipairs(M.sort(movable, infos, ruleOf(st), st.bAutoArrangeMakeRoom, down)) do
    local _, _, du, dv = toLines(side, W, H, 0, 0, it.w, it.h)
    o.items[k] = { id = it.id, du = du, dv = dv, key = it.key }
  end
  return { o = o, now = now, W = W, H = H, side = side, down = down, leaving = leaving }
end

-- The game's own way to find places for new ores: one after the other, column by column from the left and each from the
-- bottom up, as they are or else turned. Cells that sorting ignores count as free. Returns the places, or nothing if
-- not all of them fit. leaving = id of an ore that will be gone by then
function M.places(W, H, list, sizes, leaving)
  local used, out = {}, {}
  local function fill(t) for y = t.y, t.y + t.h - 1 do for x = t.x, t.x + t.w - 1 do used[y * W + x] = true end end end
  local function free(x, y, w, h)
    for b = y, y + h - 1 do for a = x, x + w - 1 do if used[b * W + a] then return false end end end
    return true
  end
  local function look(w, h)
    for x = 0, W - w do for y = 0, H - h do if free(x, y, w, h) then return { x = x, y = y, w = w, h = h } end end end
  end
  for _, it in ipairs(list) do if it.id ~= leaving then fill(it) end end
  for k, s in ipairs(sizes) do
    out[k] = look(s.w, s.h) or s.w ~= s.h and look(s.h, s.w) or nil
    if not out[k] then return nil end
    fill(out[k])
  end
  return out
end

-- the packer's answer as places in the grid
local function read(c, r, why)
  if not r then return nil, why end
  local bad = packer.verify(c.o, r)
  if bad then return nil, "invalid plan: " .. bad end
  local target, moved, out = {}, 0, nil
  local function turned(rot) return rot % 2 == 0 and rot + 1 or rot - 1 end
  for k, it in ipairs(c.now) do
    local p = r.placed[it.id]
    target[k] = it
    if p then
      local x, y, w, h = fromLines(c.side, c.W, c.H, p.u, p.v, p.du, p.dv)
      target[k] = { id = it.id, x = x, y = y, w = w, h = h, rot = p.turned and turned(it.rot) or it.rot }
    elseif it.id == c.leaving then out = k end
  end
  if out then -- until it is taken out it needs a place, too; that may be where the new one will go
    local it = c.now[out]
    local t = M.places(c.W, c.H, target, { it }, it.id)
    if not t then return nil, "no place for the ore that leaves" end
    t = t[1]
    target[out] = { id = it.id, x = t.x, y = t.y, w = t.w, h = t.h, rot = t.w == it.w and it.rot or turned(it.rot) }
  end
  for k, it in ipairs(c.now) do
    local t = target[k]
    if t.x ~= it.x or t.y ~= it.y or t.rot ~= it.rot then moved = moved + 1 end
  end
  bad = overlaps(c.W, c.H, target)
  if bad then return nil, "invalid plan: " .. bad end
  return { now = c.now, target = target, moved = moved, down = c.down, free = M.freeCells(c.W, c.H, target) }
end

local function askAll(pawn, ores, rule)
  local infos = {}
  for id, ore in pairs(ores) do infos[id] = sortInfo(pawn, ore, rule) end
  return infos
end

-- in one go, for the hotkey away from the storage page
function M.plan(st, pawn)
  local infos = askAll(pawn, actors(st), ruleOf(st))
  local function try(down)
    local c = puzzle(st, infos, down)
    return read(c, packer.solve(c.o))
  end
  local down = direction(st)
  local p, why = try(down)
  if p and p.moved > 0 then return p, why end
  return try(not down) or p, why -- sorted that way already: turn it round
end

-- The same with places for new ores, need = { {w=, h=}, ..., leaving = id of the ore they replace }, in two steps.
-- The first one asks the game for all that matters. Returns the puzzles, and true if some ores cannot be moved just now.
local function askRoom(st, pawn, need)
  local ores, stuck, any = actors(st), {}, false
  local items = st.PlacedItems
  for k = 1, #items do -- still loading, or on the way to its place
    local id = guid(items[k].GUID)
    local ore = ores[id]
    if not ore or ore.TweeningPlaceOnGround or st:HasQuickstoneMoveReservation(items[k].GUID) then stuck[id], any = true, true end
  end
  local infos, down = askAll(pawn, ores, ruleOf(st)), direction(st)
  local list = { puzzle(st, infos, down, need, stuck) }
  if need.leaving then table.insert(list, 1, puzzle(st, infos, down, need, stuck, need.leaving)) end
  return list, any
end
-- The second one does not touch the game, so it can go on over several frames; watch gives the pause for one run of
-- packer.solve, watch(true) for one to the end. Returns the plan, or nil and the reason.
local function planRoom(list, need, watch)
  local why
  for _, c in ipairs(list) do
    for run = 0, #need > 1 and 7 or 0 do -- four short ones first, that is mostly enough
      c.o.seed, c.o.pause = run % 4, watch(run > 3)
      local p, reason = read(c, packer.solve(c.o))
      if not p then why = reason break end
      -- the game finds the places for several ores in its own way, and that has to work out
      if M.places(c.W, c.H, p.target, need, c.leaving) then return p end
      why = "the ores do not fit one after the other"
    end
  end
  return nil, why
end

-- a little per frame: first the game's opinion on every ore, then the packing. Only the packing runs in a coroutine,
-- because UE4SS functions cannot be called from inside one.
local function startJob(st, sig)
  S.job = { sig = sig, st = st, rule = ruleOf(st), down = direction(st), infos = {}, unknown = 0, patient = os.clock() + 1 }
end
local function work(ms)
  local j = S.job
  j.stop = os.clock() + ms / 1000
  if not j.asked then
    local measuring = false -- the game is just working out an ore: that takes some frames
    for id, ore in pairs(actors(j.st)) do
      if not j.infos[id] then
        local e = sortInfo(S.pawn, ore, j.rule)
        local unknown = e.group == LAST
        if unknown and os.clock() < j.patient then measuring = true else j.infos[id], j.unknown = e, j.unknown + (unknown and 1 or 0) end
        if os.clock() > j.stop then return end
      end
    end
    if measuring then return end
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
  if plan then plan.unknown = j.unknown end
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
  local ores, target, from, steps, left = actors(st), {}, {}, {}, {}
  for _, t in ipairs(layout) do target[t.id] = t end
  for k = 1, #items do
    local it = items[k]
    local id = guid(it.GUID)
    local t = target[id]
    if not t then return false, T.changed end
    local w, h = it.Size.X, it.Size.Y
    if not (t.w == w and t.h == h or t.w == h and t.h == w) then return false, T.resized end
    if t.x ~= it.Position.X or t.y ~= it.Position.Y or t.rot ~= it.RotationSteps then
      if not ores[id] then return false, T.loading end
      if st:HasQuickstoneMoveReservation(it.GUID) then return false, T.moving end
    elseif not ores[id] or ores[id].TweeningPlaceOnGround or st:HasQuickstoneMoveReservation(it.GUID) then
      left[id] = true -- it stays where it is, and the game is not done with it
    end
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
    if not left[t.id] then
      st:SyncVoxelWorldCtlFromStorage(ores[t.id], true, false)
      pawn:SelectionPlace(ores[t.id], ground(st, pawn, t))
    end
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
  local r = own(st)
  if r then
    if (p.unknown or 0) > 0 then log("%d ores without a number for %s, they are at the end", p.unknown, r.rule) end
    if r.up == p.down then r.up = not p.down; saveOptions() end
  else
    past(st).rule = st.AutoArrangeRule
    if OPTIONS.down ~= p.down then OPTIONS.down = p.down; saveOptions() end
  end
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
  if not OPTIONS.smart and not own(st) then original(st, pawn) return end -- the game cannot sort by a rule of ours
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

---------------------------------------------------------------- making room

-- rooms a new ore may go to, the game's default one first
local function depositRooms(pawn)
  local rooms, pages = {}, only("OreStoragePages")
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

-- the cells an ore needs, nil if the game has not measured it yet
local function footprint(ore)
  local fp = ore:GetDepositFootprint()
  if fp.X >= 1 and fp.Y >= 1 then return { w = fp.X, h = fp.Y } end
end
local function inWords(need)
  local t = {}
  for k, s in ipairs(need) do t[k] = s.w .. "x" .. s.h end
  return table.concat(t, ", ")
end

local function fits(st, need)
  if #need == 1 and not need.leaving then return st:CanFitItem({ X = need[1].w, Y = need[1].h }) end
  return M.places(st.StorageSize.X, st.StorageSize.Y, readItems(st), need, need.leaving) ~= nil
end
local function anyFits(rooms, need)
  for _, st in ipairs(rooms) do if fits(st, need) then return true end end
  return false
end

-- the player for whom room may be made: not while they are handling the ores themselves
local function owner()
  local pawn = only("BP_OreStorage_C")
  if not OPTIONS.buy or not pawn or pawn.InDrag then return end
  if S then
    local selection = pawn.SelectionOverlay
    if pawn.bQuickDiscardMode or pawn.InManualIgnoreArrange or alive(selection) and selection:IsSelectionGestureActive() then return end
  end
  return pawn
end

-- How to make room, worked out once for each layout: { plan = the plan, false if there is none, nil while the search goes on,
-- found = true as soon as there is a layout with room. For one ore that is a yes; several are put in one after the other, and
-- only the end shows whether that works }. The first layout with room mostly comes up within two milliseconds, some more time
-- makes it a neat one. That there is no way is certain only after some tenths of a second.
local answers, answerCount = {}, 0
local function search(a, ms) -- goes on for so many milliseconds, or to the end
  a.last = os.clock()
  a.stop = ms and a.last + ms / 1000 or math.huge
  local ok, plan, why = coroutine.resume(a.co)
  if ok and coroutine.status(a.co) ~= "dead" then return end
  a.co, a.plan, a.found = nil, ok and plan or false, ok and plan ~= nil
  a.till = ok and not plan and a.later and os.clock() + 1 or math.huge
  if not ok then error(plan, 0) end
  if not plan then log("%s: no room even after packing (%s)", a.words, why) end
end
local function answer(st, pawn, need)
  if st.bIsDragging then return { plan = false } end
  local key = signature(st, inWords(need) .. " " .. (need.leaving or ""))
  local a = answers[key]
  if a and (a.co or os.clock() < a.till) then return a end
  local list, later = askRoom(st, pawn, need)
  a = { words = inWords(need), later = later }
  local function watch(whole)
    local left = whole and math.huge or CONFIG.NeatMs / 1000 -- of work, the frames in between do not count
    return function(cost)
      local now = os.clock()
      if cost then a.found, left = true, left - (now - a.last) end
      if left <= 0 then return true end
      a.last = now
      if now > a.stop then coroutine.yield() end
    end
  end
  a.co = coroutine.create(function() return planRoom(list, need, watch) end)
  if answerCount >= 50 then answers, answerCount = {}, 0 end
  answers[key], answerCount = a, answerCount + 1
  return a
end
-- A short look at one room after the other, until there is one with a way. Returns the answers so far, by room.
local function ask(rooms, pawn, need)
  local list = {}
  for i, st in ipairs(rooms) do
    local a = answer(st, pawn, need)
    list[i] = a
    if a.co and not a.found then search(a, 8) end
    if a.found then break end
  end
  return list
end
-- Goes on with them by turns, because a room without a way takes longest: until there is one, or for so many milliseconds.
-- Returns the number of the room, nil if there is none so far.
local function seek(list, ms)
  local stop, open = os.clock() + ms / 1000, true
  for i, a in ipairs(list) do if a.found then return i end end
  while open and os.clock() < stop do
    open = false
    for i, a in ipairs(list) do
      if a.co then search(a, 8) end
      if a.found then return i end
      open = open or a.co ~= nil
    end
  end
end

local function carryOutRoom(st, pawn, need, p)
  local ok, why = M.apply(st, pawn, p.target)
  if not ok then answers = {} return false, why end -- something has started to move since; look again next time
  if not fits(st, need) then
    M.apply(st, pawn, p.now)
    return false, "the game still found no room"
  end
  remember(st, p.now)
  log("made room for %s, moved %d of %d items", inWords(need), p.moved, #p.target)
  return true
end

-- In the first of the rooms where it can be done; ms = give up after that time if there is no way so far
local function clearRoom(pawn, rooms, need, ms)
  while #rooms > 0 do
    local list = ask(rooms, pawn, need)
    local i = seek(list, ms or math.huge)
    if not i then return false end
    local a = list[i]
    if a.co then search(a) end
    if a.plan then
      local ok, why = carryOutRoom(rooms[i], pawn, need, a.plan)
      if ok then return true end
      log("could not make room for %s: %s", inWords(need), why)
    end
    table.remove(rooms, i)
  end
  return false
end

-- For ores that are going into the storage right now, see askRoom for need; room = the one they can go to, ms: see clearRoom.
-- Does nothing if they fit anyway. Returns true when it made room.
function M.makeRoom(need, room, ms)
  local pawn = #need > 0 and owner()
  if not pawn then return false end
  local rooms = room and { room } or depositRooms(pawn)
  return not anyFits(rooms, need) and clearRoom(pawn, rooms, need, ms)
end

-- Pieces that are about to be cut off an ore. Their sizes are not known yet, only that they are not larger than the ore;
-- so make room for a block of its size, or for a smaller one if a larger one does not turn up soon.
function M.makeRoomForPieces(size)
  for _, part in ipairs({ 1, 0.7, 0.5 }) do
    if M.makeRoom({ { w = math.ceil(size.w * part), h = math.ceil(size.h * part) } }, nil, part > 0.5 and 60 or nil) then return true end
  end
  return false
end

-- The game refuses although another room has space: the player picked a full room by hand. Which one the mod cannot see,
-- but if only one is full, it is that one. Too late for this click, so tell the player to try again.
function M.makeRoomInFullRoom(need)
  local pawn, full = #need > 0 and owner(), nil
  local rooms = pawn and depositRooms(pawn) or {}
  if #rooms < 2 then return false end
  for _, st in ipairs(rooms) do
    if not fits(st, need) then
      if full then return false end
      full = st
    end
  end
  if not full or not M.makeRoom(need, full) then return false end
  language()
  pawn:PresentDepositNotice(FText(T.again))
  return true
end

-- Buying happens in two steps, because the game charges before it stores the ore.
--   1. M.offer    the game said no: work out on paper whether packing would make room. Moves nothing.
--   2. M.commit   the money check just passed: carry it out. If that fails, the payment is refused.
-- When the player pays, both come in the same frame. In the bazaar the game asks 1. before that, too, once, when the mouse gets
-- to an ore. So the first look is a short one, and M.think goes on while nobody asks: then all is ready when the player pays.
local pending -- the ore that may be bought because of 1.
local offers = {} -- by size: the answers of the rooms, till = when to look at the storage again; last = the one that was asked last

-- true when the card of an ore is open: then it is the player who wants to buy, not the mouse that has come by
local function paying()
  local pc = only("BP_GCMCPlayerController_C")
  local pawn = pc and pc.Pawn
  return alive(pawn) and alive(pawn.CurrentClickedOre)
end

function M.offer(ore)
  pending = nil
  if not alive(ore) then return false end
  local size, now = footprint(ore), os.clock()
  if not size then return false end
  local need = { size }
  local key = inWords(need)
  local o = offers[key]
  if not o or now >= o.till then
    local pawn = owner()
    local rooms = pawn and depositRooms(pawn) or {}
    if anyFits(rooms, need) then rooms = {} end -- it was refused for some other reason, that is not our business
    o = ask(rooms, pawn, need)
    o.till, offers[key] = now + 1, o
  end
  offers.last = o
  if not seek(o, 60) and not (paying() and seek(o, 200)) then return false end -- a wrong no is worse than a short pause then
  pending = need
  return true
end

-- in every frame: a bit more work on the last answer
function M.think()
  local way
  for _, a in ipairs(offers.last or {}) do
    if a.found then way = a break end
    way = way or a.co and a
  end
  if way and way.co then search(way, CONFIG.SliceMs) else offers.last = nil end
end

-- true: go ahead with the payment, false: stop it
function M.commit()
  local need = pending
  pending, offers = nil, {}
  if not need then return true end
  local pawn = owner()
  local rooms = pawn and depositRooms(pawn) or {}
  if anyFits(rooms, need) or clearRoom(pawn, rooms, need) then return true end
  log("purchase stopped, there is no room for %s any more", inWords(need))
  return false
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
  local e = { w = b, box = s, run = run, inner = part(b, "Button") }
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

-- A click on one of the sort rules, nil: on one of the game's, which has taken care of its own part. A rule that is on already
-- stays on, as with the game's.
function M.choose(rule)
  local st = shown()
  if not st then return end
  local r, room = own(st), number(st)
  if rule == (r and r.rule) then return end
  chosen[room] = rule and { rule = rule, up = false }
  past(st).rule = false -- see direction
  saveOptions()
  S.look = 0
  log("storage room %d: sort by %s", room, rule or "the game's rule")
end

-- A click can come and go between two looks. So every button throws a small empty widget of its own out of a box where all of them
-- are: one look at that box is enough for all buttons, and no click is missed. The button gets a new widget for the next click,
-- the game may have thrown the old one away already.
local function listen(b)
  local flag = construct("SizeBox", S.page)
  b.inner.OnClicked:Add(flag, "RemoveFromParent")
  S.flags:AddChildToVerticalBox(flag)
  b.flag = flag:GetAddress()
end

-- the row with the groups of the settings panel, and its last group
local function settingsRow(page)
  local model = part(page, "WBP_GCMCWindow_自动整理_排序规则")
  return part(part(model, "Slot"), "Parent"), model
end

local function child(panel, i)
  local c = panel:GetChildAt(i)
  if alive(c) then return c end
  error("the game has less in " .. panel:GetFullName(), 0)
end
-- the column of one of the game's groups in the panel: 0 title, 1 line, 2 buttons
local function columnOf(page, name) return child(child(part(part(page, "WBP_GCMCWindow_自动整理_" .. name), "NamedSlot"), 0), 0) end

-- the game's sort rules by their numbers, and ours with their icons, in the order of the buttons
local GAMES = { [0] = "品质", "矿物等级", "大小", "颜色_0", "类型_0", "价格_0" }
local OURS = { { "facet", "NobleCrystal" }, { "weight", "injustice" }, { "breakage", "Silex" },
  { "quickening", "JewelryDesign_SunburstGem" }, { "corruption", "FleshMass_Corruption" }, { "impurity", "Waste" } }

-- one more row of buttons in the game's group of sort rules
local function moreRules(page)
  local column, line = columnOf(page, "排序规则"), construct("HorizontalBox", page)
  clear(column)
  -- The other groups grow with this one, and the thin line below their title would fill the new room: let it stay as it is.
  for _, name in ipairs({ "忽略整理", "堆叠位置" }) do part(child(columnOf(page, name), 1), "Slot"):SetSize({ Value = 1, SizeRule = 0 }) end
  for _, d in ipairs(OURS) do
    local e = icon(named(ICONS, d[2]), T[d[1]], 60, function() M.choose(d[1]) end)
    line:AddChildToHorizontalBox(e.box):SetPadding(pad(10, 10, 10, 10))
    e.w:Refresh_1()
    S.rules[d[1]] = e
  end
  for i = 0, #GAMES do
    local b = part(page, "Button_排序规则_" .. GAMES[i])
    S.buttons[#S.buttons + 1] = { w = b, inner = part(b, "Button"), run = M.choose }
  end
  local row = wrapped(page, line)
  column:AddChildToVerticalBox(row)
  S.at.rules = row:GetAddress()
end

local deaf = false -- the buttons cannot tell about clicks, so they are looked at in every frame
local function build()
  -- all of the game that is needed, before anything is changed
  local page = S.page
  local auto, settings = part(page, "Button_AutoArrange"), part(page, "Button_自动整理设置")
  local bar, column, row, model = part(page, "AutoArrangeControls_0"), part(page, "VerticalBox_AutoArrange"), settingsRow(page)
  part(page, "On_AutoArrange") -- see takeOver
  S.buttons = { { w = auto, inner = part(auto, "Button"), run = M.arrange } }
  explain(auto, T.arrange:format(hotkey)) -- these two have no tooltip in the game
  explain(settings, T.settings)
  -- the bar: undo and redo behind the game's button
  clear(bar)
  S.undo = icon(named(PACK, "Undo_256x256"), T.undo, 50, M.undo)
  S.redo = icon(named(PACK, "Redo_256x256"), T.redo, 50, M.redo)
  for _, e in ipairs({ S.undo, S.redo }) do
    bar:AddChildToHorizontalBox(e.box):SetPadding(pad(10, 0, 0, 0))
    e.w:Refresh_1()
  end
  -- the panel: one more group behind the game's three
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
  part(win, "NamedSlot"):SetContent(col)
  local group = wrapped(page, win)
  row:AddChildToHorizontalBox(group):SetPadding(pad(45, 0, 0, 0))
  -- the line below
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
  local both = construct("VerticalBox", page)
  S.flags = construct("VerticalBox", page) -- see listen
  S.flags:SetVisibility(COLLAPSED)
  both:AddChildToVerticalBox(back); both:AddChildToVerticalBox(S.flags)
  S.line, S.lineBox = tb, wrapped(page, both)
  S.lineBox:SetVisibility(NO_CLICKS)
  slot = column:AddChildToVerticalBox(S.lineBox)
  slot:SetHorizontalAlignment(CENTER); slot:SetPadding(pad(0, 5, 0, 0))
  S.at = { undo = S.undo.box:GetAddress(), redo = S.redo.box:GetAddress(), group = group:GetAddress(), line = S.lineBox:GetAddress() }
  -- our sort rules; when the game's group looks different in another version, all the rest works without them
  S.rules = {}
  local count, was = #S.buttons, noOwn
  local ok, err = pcall(moreRules, page)
  noOwn = not ok
  if noOwn then
    S.rules = {}
    for i = #S.buttons, count + 1, -1 do S.buttons[i] = nil end
    if not was then log("no more sort rules than the game's: %s", tostring(err)) end
  end
  ok, err = pcall(function() for _, b in ipairs(S.buttons) do listen(b) end end)
  if not ok and not deaf then deaf = true; log("very short clicks may be missed: %s", tostring(err)) end
end

-- is everything of ours still where we put it? Asked every frame, from the page down, before any of it is used
local function holds(panel, address)
  if not alive(panel) then return false end
  for i = panel:GetChildrenCount() - 1, 0, -1 do -- ours came last
    local c = panel:GetChildAt(i)
    if alive(c) and c:GetAddress() == address then return true end
  end
  return false
end
local function intact(page)
  local bar, at = page.AutoArrangeControls_0, S.at
  return holds(bar, at.redo) and holds(bar, at.undo) and holds(page.VerticalBox_AutoArrange, at.line) and holds(settingsRow(page), at.group)
    and (not at.rules or holds(columnOf(page, "排序规则"), at.rules))
end

-- the page that we have changed, if the game still has it
local function changed()
  local page = alive(S.pawn) and S.pawn.WBP_Storage
  return alive(page) and page:GetAddress() == S.pageAt and page
end

-- the game's button does its work through this event; while the page is open we answer it instead
local function takeOver(on)
  local page = changed()
  local d = page and page.On_AutoArrange
  if not alive(d) then return end
  d:Remove(S.pawn, EVENT)
  if not on then d:Add(S.pawn, EVENT) end
end

-- Only one sort rule is lit, ours or the game's. The game lights its own again after every click in the panel, so look at it in
-- every frame as long as the panel is open. There is no variable for that, only the color of the icon.
local function dim()
  S.dimmed = true
  local panel = S.page["Window_自动整理设置"]
  if not alive(panel) or panel:GetVisibility() == COLLAPSED then return end
  for i = 0, #GAMES do
    local b = S.page["Button_排序规则_" .. GAMES[i]]
    if alive(b) and alive(b.Icon) and b.Icon.Brush.TintColor.SpecifiedColor.R > 0.5 then b:SetHighlighted(false) end
  end
end
local function light()
  S.dimmed = nil
  local st = shown()
  for i = 0, st and #GAMES or -1 do
    local b = S.page["Button_排序规则_" .. GAMES[i]]
    if alive(b) then b:SetHighlighted(i == st.AutoArrangeRule) end
  end
end

-- the page as the game has made it
local function tidy()
  local page = changed()
  if not page then return end
  if S.dimmed then light() end
  for _, name in ipairs({ "AutoArrangeControls_0", "VerticalBox_AutoArrange" }) do if alive(page[name]) then clear(page[name]) end end
  if S.at and S.at.rules then clear(columnOf(page, "排序规则")) end
  clear(settingsRow(page))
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
  for name, e in pairs(S.rules) do show(name, S.own ~= nil and S.own.rule == name, function(v) e.w:SetHighlighted(v) end) end
  if S.own then dim() elseif S.dimmed then light() end
  local h = S.room and history[S.room] or { undo = {}, redo = {} }
  show("undo", #h.undo > 0, function(v) S.undo.w:SetEnable(v) end)
  show("redo", #h.redo > 0, function(v) S.redo.w:SetEnable(v) end)
end

-- the buttons that were clicked since the last frame
local function clicks()
  local hit = {}
  if deaf then
    for _, b in ipairs(S.buttons) do
      local was = b.down
      b.down = b.inner:IsPressed()
      if was and not b.down and b.inner:IsHovered() then hit[#hit + 1] = b end
    end
    return hit
  end
  local n, there = S.flags:GetChildrenCount(), {}
  if n == #S.buttons then return hit end
  for i = 0, n - 1 do there[S.flags:GetChildAt(i):GetAddress()] = true end
  for _, b in ipairs(S.buttons) do if not there[b.flag] then hit[#hit + 1] = b; listen(b) end end
  return hit
end

---------------------------------------------------------------- every frame while the storage page is open

local pc_, nextLook, failures = nil, 0, 0

function M.close(tidyUp) -- otherwise our widgets stay for the next time, build replaces them
  if glide then pcall(slide, true) end
  if S then pcall(takeOver, false) end
  if S and tidyUp then pcall(tidy) end
  S = nil
end

-- SortAnimation reads this, and leaves the ores to us while it is on
local function ours(on) pcall(function() ModRef:SetSharedVariable("StorageArranger", on) end) end

local function open(pawn, pc)
  local page = pawn.WBP_Storage
  if not alive(page) then return end
  S = { pawn = pawn, pc = pc, page = page, pawnAt = pawn:GetAddress(), pageAt = page:GetAddress(), shown = {}, look = 0,
    dimmed = next(chosen) ~= nil } -- maybe still from the last time
  ours(true)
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
      pc_ = only("BP_GCMCPlayerController_C")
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
  for _, b in ipairs(clicks()) do b.run() end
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
      S.own = own(st)
      if (OPTIONS.smart or S.own) and S.planned ~= sig and not S.job and (S.go or now - S.since > 0.4 and not glide) then startJob(st, sig) end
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

-- UE4SS looks at the keyboard itself, so a hotkey also fires while the player writes into a text field, such as the search
-- box of the storage's filter. There Ctrl+Z and letters belong to the text. F1 to F12 write nothing and always work.
local TEXT_FIELDS = { "EditableTextBox", "EditableText", "MultiLineEditableTextBox", "MultiLineEditableText" }
local function typing()
  for _, class in ipairs(TEXT_FIELDS) do
    for _, o in ipairs(FindAllOf(class) or {}) do if alive(o) and o:HasKeyboardFocus() then return true end end
  end
  return false
end
local unsure = false
local function forText(key)
  if key:find("^F%d+$") then return false end
  local ok, yes = pcall(typing)
  if not ok and not unsure then unsure = true; log("ERROR %s", tostring(yes)) end
  return ok and yes -- when in doubt the hotkey works
end

local function guarded(key, fn)
  return function()
    ExecuteInGameThread(function()
      if forText(key) then return end
      if not S then pcall(language) end -- on the page, the page itself notices a new language and rebuilds
      local ok, err = pcall(fn)
      if not ok then log("ERROR %s", tostring(err)) end
    end)
  end
end
-- Ctrl+Z and Ctrl+Y belong to the storage page only
local function onPage(key, fn) return guarded(key, function() if S then fn() end end) end

-- Listening to the game's own functions, which its blueprints call. The callbacks get the parameters wrapped, after the
-- object; the later one also gets the result before them. Returning a value there replaces the result, nil keeps it.
-- Only plain functions: those that go on over several frames, or take a delegate, are not safe to hook.
local busy = false -- this mod is at work, and the calls it makes itself do not count
local spent = 0 -- seconds of that since the last frame, the game waits for so long
local asked = false -- the game is storing an ore, and will ask next whether it fits
local armed = false -- a button for storing was clicked in this frame
local wanted -- what the click is about to store
local NO_GUID = ("0"):rep(32)

local function quietly(name, fn, ...)
  if busy then return end
  busy = true
  local start = os.clock()
  local ok, result = pcall(fn, ...)
  busy, spent = false, spent + os.clock() - start
  if ok then return result end
  log("ERROR %s: %s", name, tostring(result))
end
local function hook(name, before, after)
  local function wrap(fn) return function(...) if fn then return quietly(name, fn, ...) end end end
  local ok, err = pcall(RegisterHook, "/Script/GCMC." .. name, wrap(before), wrap(after))
  if not ok then log("cannot listen to %s: %s", name, tostring(err)) end
  return ok
end

-- the ores a machine is about to hand over together
local MACHINES = { BP_OreCrusher_C = { "PendingSmallOres", "PendingOres" }, BP_Monolith_C = { "CatalysisInputOres" } }
local function handedOver(from, ore)
  local need = {}
  if alive(ore) then need[1] = footprint(ore) return need end
  for _, name in ipairs(alive(from) and MACHINES[from:GetClass():GetFName():ToString()] or {}) do
    local ores = from[name]
    for k = 1, #ores do if alive(ores[k]) then need[#need + 1] = footprint(ores[k]) end end
  end
  return need
end

local function hooks()
  -- buying
  hook("StorageDepositButton:CanPurchaseOre", nil, function(_, Result, Ore)
    if Result:get() then pending = nil; return end
    if M.offer(Ore:get()) then return true end
  end)
  hook("StorageDepositButton:CheckOrePayment", nil, function(_, Result)
    if not pending then return end
    if not Result:get() then pending = nil; return end
    local ok, go = pcall(M.commit)
    if not ok then log("ERROR %s", tostring(go)) end
    if not (ok and go) then return false end
  end)
  -- a button that stores something was clicked: workbench, crusher, monolith, display cabinet, auction
  local arming = hook("StorageDepositButton:ArmPrimary", function() armed = true end)
  hook("StorageDepositButton:PrepareFacilityDeposit", function(_, From, Ore)
    local clicked, ore = armed or not arming, Ore:get()
    armed, wanted = false, nil
    -- without a click the game does not check yet, and the ore may be meant to replace another: BeginAdmission knows
    if alive(ore) and not clicked then return end
    wanted = handedOver(From:get(), ore)
    M.makeRoom(wanted)
  end, function(_, Result)
    local need = wanted
    wanted = nil
    if need and not Result:get() then M.makeRoomInFullRoom(need) end
  end)
  -- the small pieces of the ore on the workbench; when the ore itself goes along, there is room for all of it already
  hook("StorageDepositButton:StartOreSplit", function(_, Ore, Whole)
    local ore = Ore:get()
    if Whole:get() or not alive(ore) then return end
    local size = footprint(ore)
    if size then M.makeRoomForPieces(size) end
  end)
  -- one ore on its way into the storage; everything passes here, also what comes by itself, such as gifts and deliveries.
  -- With an id it replaces that ore in the room on view. Pieces that were cut off have their places already.
  hook("StorageDepositButton:BeginAdmission", function(_, Room, Ore, World, Leaving)
    local ore, world, room, leaving = Ore:get(), World:get(), Room:get(), guid(Leaving:get())
    asked, offers = false, {}
    if not alive(ore) then return end
    local need = { footprint(ore) }
    if leaving ~= NO_GUID then
      need.leaving = leaving
      if alive(room) then M.makeRoom(need, room) end
      return
    end
    local pawn = only("BP_OreStorage_C")
    if pawn and alive(world) then
      for _, st in ipairs(depositRooms(pawn)) do if st:IsPreparedStorageCopy(world) then return end end
    end
    M.makeRoom(need)
    asked = true
  end)
  hook("StorageDepositButton:ResolveAdmission", function() asked = true end)
  -- the last question before the ore goes in: the game has decided on the room by now
  hook("StorageMgr:CanFitItem", function(Room, Size)
    if not asked then return end
    asked = false
    local size = Size:get()
    if size.X >= 1 and size.Y >= 1 then M.makeRoom({ { w = size.X, h = size.Y } }, Room:get()) end
  end)
  -- the ore on the workbench goes back in exchange for one from the storage
  hook("StorageMgr:CanFitItemExcludingGUID", function(Room, Size, Leaving)
    local size = Size:get()
    if size.X >= 1 and size.Y >= 1 then M.makeRoom({ { w = size.X, h = size.Y }, leaving = guid(Leaving:get()) }, Room:get()) end
  end)
end

loadOptions()
if not STORAGE_ARRANGER_NO_KEYS then
  RegisterKeyBind(Key[hotkey], guarded(hotkey, M.arrange))
  if hotkey ~= "Z" and hotkey ~= "Y" then RegisterKeyBind(Key[hotkey], { ModifierKey.CONTROL }, guarded(hotkey, M.undo)) end -- those two are taken, see below
  RegisterKeyBind(Key.Z, { ModifierKey.CONTROL }, onPage("Z", M.undo))
  RegisterKeyBind(Key.Y, { ModifierKey.CONTROL }, onPage("Y", M.redo))
  hooks()
  RegisterLoadMapPreHook(function() -- everything from the old level is gone
    S, glide, pc_, pending = nil, nil, nil, nil
    history, answers, offers, names = {}, {}, {}, {}
  end)
  LoopInGameThreadWithDelay(1, function()
    asked, armed, wanted = false, false, nil
    if spent >= 0.05 then log("the game had to wait for %.0f ms", spent * 1000) end
    spent = 0
    if offers.last then quietly("thinking", M.think) end
    if failures >= 3 then return end
    local ok, err = pcall(M.tick)
    if ok then return end
    failures = failures + 1
    log("ERROR %s", tostring(err))
    pcall(M.close, true)
    nextLook = os.clock() + 5
    if failures < 3 then return end
    noOwn = true
    ours(false)
    log("the buttons on the storage page are off after 3 errors, the game's own Auto-Sort is back; %s and making room still work", hotkey)
  end)
  dofile(ROOT .. "Scripts/workshop.lua")("StorageArranger", log) -- a small thing that all of our mods do, see there
  log("ready")
end
return M
