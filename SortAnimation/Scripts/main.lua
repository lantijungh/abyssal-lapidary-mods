-- SortAnimation for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- When the game's own Auto-Sort button is clicked, the ores slide to their new places instead of jumping there.
-- It only watches: while the mouse is on that button it compares the storage with the frame before, and when ores have
-- changed places it shows them coming from the old ones. The sorting, its settings and the button stay the game's own.
-- No keys, no widgets, no hooks; neither the storage nor the save files are written to.
-- Smart Auto-Sort (StorageArranger) slides the ores itself: next to it this mod does nothing.

local SECONDS = 0.32 -- how long ores slide to their new places, unless options.txt says otherwise

local ROOT = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[\\/])[Ss]cripts[\\/]") or ""
do -- UE4SS gives this path in UTF-8, but Lua opens files in the letters of the player's Windows: with a Steam library in a folder
  -- such as D:\游戏 it would find nothing. The game runs in the folder of its exe, and from there the way has plain letters only.
  local here = io.open(ROOT .. "Scripts/main.lua", "r")
  if here then here:close() else ROOT = ROOT:match("^.*[\\/][Ww]in64[\\/](.*)$") or ROOT end
end
-- Started from the Workshop folder, where another mod such as WorkshopLoader runs what the player has subscribed to? Then
-- a copy in the game folder comes first, also one that is switched off or of an older version: twice at a time is no good.
do
  local library = ROOT:match("^(.*[\\/])workshop[\\/]content[\\/]3797790[\\/]")
  local copy = library and io.open(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/SortAnimation/Scripts/main.lua", "r")
  if copy then
    copy:close()
    print("[SortAnimation] the copy in the game folder is used, the one from the Workshop stays off\n")
    return
  end
end
local ORE_CLASS = "/Game/AGCMC/OreAndGem/BP_VoxelWorldCtl.BP_VoxelWorldCtl_C"
local STORAGE_CLASS = "/Game/AGCMC/OreAndGem/OreStorage/BP_OreStorage.BP_OreStorage_C"
local TOP, BOTTOM, RIGHT = 0, 1, 3 -- EStorageAutoArrangeStartDirection, 2 is left

-- UE4SS takes only UTF-8 here and stops with an error at anything else, such as a path with a Chinese user name in it
local function log(fmt, ...)
  local s = "[SortAnimation] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?")))
end
-- Calling a method on a null object crashes the whole game, and so does touching one that the game has freed since the
-- last frame; pcall does not help. So everything is fetched again in every frame and checked first. Only the player is
-- kept, and the storage while ores are sliding.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function guid(g)
  return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

local seconds = SECONDS
local function loadOptions()
  seconds = SECONDS
  local f = io.open(ROOT .. "options.txt", "r")
  if not f then return end
  for line in f:lines() do
    local v = line:match("^%s*seconds%s*=%s*(%S+)")
    if v then
      local n = tonumber(v)
      if n then seconds = math.max(0, math.min(5, n)) else log("options.txt: %s is not a number", v) end
    end
  end
  f:close()
end

---------------------------------------------------------------- the storage

-- the room the player looks at, unless an ore is being dragged right now
local function viewed(pawn)
  local st = alive(pawn.StorageMgr) and pawn.StorageMgr:GetViewedStorage()
  if alive(st) and not st.bIsDragging and not pawn.InDrag then return st end
end

local function readItems(st)
  local list, items = {}, st.PlacedItems
  for k = 1, #items do
    local it = items[k]
    list[k] = { id = guid(it.GUID), x = it.Position.X, y = it.Position.Y, w = it.Size.X, h = it.Size.Y, rot = it.RotationSteps }
  end
  return list
end
-- the quick look for every frame
local function unchanged(st, list)
  local items = st.PlacedItems
  if #items ~= #list then return false end
  for k, was in ipairs(list) do
    local it = items[k]
    local p = it.Position
    if p.X ~= was.x or p.Y ~= was.y or it.RotationSteps ~= was.rot then return false end
  end
  return true
end

-- every ore in this room, by id
local function actors(st)
  local out, ores, class = {}, {}, StaticFindObject(ORE_CLASS)
  if not alive(class) then return ores end
  st:GetPlacedOreActors(class, out, false)
  for _, ore in ipairs(out.OutActors or out) do
    if type(ore) == "userdata" and ore.get then ore = ore:get() end
    if alive(ore) then ores[guid(ore.Guid)] = ore end
  end
  return ores
end

-- where an ore of that size stands when it is put there; rooms you are not looking at sit elsewhere
local function ground(st, pawn, t)
  local g = pawn:GetWorldPositionByStoragePosition({ X = t.x, Y = t.y }, { X = t.w, Y = t.h })
  g = st:PositionInOwningRoom({ X = g.X, Y = g.Y, Z = g.Z })
  return { X = g.X, Y = g.Y, Z = g.Z }
end

-- Smart Auto-Sort answers the button instead of the game and slides the ores itself. Since 1.2.1 it says so in a variable
-- that all mods share. The versions before that are known by the boxes around their undo and redo buttons in the bar: those
-- have an odd minimum height.
local function marked(page)
  local bar, class = page.AutoArrangeControls_0, StaticFindObject("/Script/UMG.SizeBox")
  if not alive(bar) or not alive(class) then return false end
  for i = bar:GetChildrenCount() - 1, 0, -1 do
    local c = bar:GetChildAt(i)
    if alive(c) and c:IsA(class) and c.MinDesiredHeight == 1.3125 then return true end
  end
  return false
end
local noticed = false
local function smartSort(page)
  local ok, said = pcall(function() return ModRef:GetSharedVariable("StorageArranger") == true end)
  said = ok and said
  local seen = marked(page)
  if (said or seen) and not noticed then
    noticed = true
    log("Smart Auto-Sort is here and slides the ores itself (it says so: %s, its buttons are there: %s)", said, seen)
  end
  return said or seen
end

---------------------------------------------------------------- the animation

local glide -- ores sliding to their places

-- one frame of the slide; finish = true puts everything in place at once
local function slide(finish)
  local g, now, busy = glide, os.clock(), false
  local ores = actors(g.st)
  for _, e in ipairs(g.list) do
    local ore = ores[e.id]
    local p = finish and 1 or math.max(0, math.min(1, (now - g.at - e.wait) / g.seconds))
    if p < 1 then busy = true end
    if ore and not e.done then -- in every frame: a second click has the game put them all in place again
      e.done = p == 1
      local s = 1 - (1 - p) ^ 3
      e.here = { X = e.from.X + (e.to.X - e.from.X) * s, Y = e.from.Y + (e.to.Y - e.from.Y) * s,
        Z = e.from.Z + (e.to.Z - e.from.Z) * s + e.hop * 4 * s * (1 - s) }
      e.facing = e.yaw - e.turn * (1 - s)
      g.pawn:SelectionPlace(ore, e.here) -- the game's own "put it here" step
      if e.turn ~= 0 then ore:K2_SetActorRotation({ Pitch = 0, Yaw = e.facing, Roll = 0 }, true) end
    end
  end
  if busy then return end
  glide = nil
  if not finish then g.pawn:SelectionAudioFeedback(2) end -- the sound of putting an ore down
end

-- the ores stand in their new places already; show them coming from the old ones
local function startGlide(st, pawn, old, new)
  local room = st:GetAddress()
  if glide and glide.room ~= room then slide(true) end
  local was, flying, ores, list = {}, {}, actors(st), {}
  for _, it in ipairs(old) do was[it.id] = it end
  if glide then for _, e in ipairs(glide.list) do if e.here then flying[e.id] = e end end end
  local side, W, H = st.AutoArrangeStartDirection, st.StorageSize.X, st.StorageSize.Y
  for _, t in ipairs(new) do
    local a, e = was[t.id], flying[t.id] -- those still on their way go on from where they are
    if a and ores[t.id] and (e or a.x ~= t.x or a.y ~= t.y or a.rot ~= t.rot) then
      local turn = (t.rot * 90 - (e and e.facing or a.rot * 90)) % 360
      if turn > 180 then turn = turn - 360 end
      -- the side where the sorting begins starts first
      local line = side == TOP and H - t.y - t.h or side == BOTTOM and t.y or side == RIGHT and W - t.x - t.w or t.x
      local area = t.w * t.h -- small pieces hop over the rocks
      list[#list + 1] = { id = t.id, from = e and e.here or ground(st, pawn, a), to = ground(st, pawn, t), yaw = t.rot * 90,
        turn = turn, wait = 0.25 * seconds * line / math.max(W, H), hop = (area <= 2 and 16 or area <= 6 and 11 or 3) + #list * 0.05 }
    end
  end
  if #list == 0 then return end
  glide = { st = st, pawn = pawn, room = room, at = os.clock(), seconds = seconds, list = list }
  slide()
  log("%d of %d ores slide to new places", #list, #new)
end

---------------------------------------------------------------- every frame while the storage page is open

local pc -- the player
local at -- address of the storage the player is at, nil while the page is closed
local seen -- while the mouse is on the button: the room, and the places in the last frame
local nextLook, failures = 0, 0

local function storagePage()
  if not alive(pc) then pc = FindFirstOf("BP_GCMCPlayerController_C") end
  local pawn = alive(pc) and pc.Pawn
  if not alive(pawn) then return end
  if pawn:GetAddress() ~= at then
    local class = StaticFindObject(STORAGE_CLASS)
    if not alive(class) or not pawn:IsA(class) then return end
  end
  local page = pawn.WBP_Storage
  if alive(page) then return pawn, page end
end

local function tick()
  local now = os.clock()
  if not at and now < nextLook then return end
  local pawn, page = storagePage()
  if not pawn then
    if glide then slide(true) end
    at, seen, nextLook = nil, nil, now + (alive(pc) and 0.1 or 1)
    return
  end
  if not at then loadOptions() end
  at = pawn:GetAddress()
  local box = page.Button_AutoArrange
  local button = alive(box) and box.Button
  local over = alive(button) and button:IsHovered()
  if glide then slide((pawn.LMBPressing or pawn.InDrag) and not over) end -- the player reaches for an ore
  local st = (over or seen) and seconds > 0 and viewed(pawn)
  if not st then seen = nil return end
  -- A click has been carried out by now, but not drawn yet: the game reads the mouse, then comes this, then the picture.
  local room = st:GetAddress()
  if not seen or seen.room ~= room then
    seen = { room = room, items = not smartSort(page) and readItems(st) }
  elseif seen.items and not unchanged(st, seen.items) then
    local items = readItems(st)
    if not smartSort(page) then startGlide(st, pawn, seen.items, items) end
    seen.items = items
  end
  if not over then seen = nil end -- this was the last look, the click may have come just before the mouse left
end

RegisterLoadMapPreHook(function() pc, at, seen, glide = nil, nil, nil, nil end) -- everything from the old level is gone
LoopInGameThreadWithDelay(1, function()
  if failures >= 3 then return end
  local ok, err = pcall(tick)
  if ok then return end
  failures = failures + 1
  log("ERROR %s", tostring(err))
  if glide then pcall(slide, true) end
  at, seen, glide, nextLook = nil, nil, nil, os.clock() + 5
  if failures >= 3 then log("no more animations after 3 errors; the game's Auto-Sort works as usual") end
end)
dofile(ROOT .. "Scripts/workshop.lua")("SortAnimation", log) -- a small thing that all of our mods do, see there
log("ready")
