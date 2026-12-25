-- OreMarks for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- Marks for ores, so that in the storage you still know what you had in mind when you bought them.
--   1 to 4       mark the ore you point at, at a merchant's, at the counter of the shop or in the storage, or the one on the
--                workbench; the same key again takes the mark off. If several ores are selected in the storage, all get it.
--   right click  on an ore in the storage: a menu with the marks, where they can be renamed and up to five more be added
--   storage      every marked ore shows its mark. The line at the bottom counts them: click a mark there to see only its ores,
--                right click it to rename it.
--   cutting      the pieces keep the mark of the ore they come from
-- A mark belongs to the number that the game itself gives every ore, and is kept in a small file of its own. Nothing in the
-- save changes. Keys and names are in options.txt, all other words are in texts.lua.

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
  local copy = library and io.open(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/OreMarks/Scripts/main.lua", "r")
  if copy then
    copy:close()
    print("[OreMarks] the copy in the game folder is used, the one from the Workshop stays off\n")
    return
  end
end
local TEXTS = dofile(ROOT .. "Scripts/texts.lua")
local T, spoken = TEXTS.en, nil -- the words in use, and the game language they are for
local M = { texts = TEXTS }

local STORAGE = "BP_OreStorage_C" -- what the player controls while the storage page is open
local CRUSHER = "BP_OreCrusher_C"
local WINDOW, WINDOW_ORE = "WBP Storage Click Ore", "Voxel World Ctl" -- the storage's window about one ore, and that ore
local ORE = "BP_VoxelWorldCtl_C"
local ORE_CLASS = "/Game/AGCMC/OreAndGem/BP_VoxelWorldCtl." .. ORE
local TOOLS = "/Script/GCMC.ToolHandlingComponent"
local FRAME = "/Game/AGCMC/UIMisc/WBPs/WBP_GCMCBorder.WBP_GCMCBorder_C"
local FONTS = "/Game/AGCMC/UIMisc/Fonts/SourceHanSerifSC-"
local NO_ID = ("0"):rep(32)
local KEEP = 5000 -- so many ores are remembered; beyond that the marks that were set first are forgotten

-- UE4SS takes only UTF-8 here and stops with an error at anything else, such as a path with a Chinese user name in it
local function log(fmt, ...)
  local s = "[OreMarks] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?")))
end
-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always.
-- That check only works for objects fetched in this very frame: the game throws away what it no longer needs, such as an ore
-- that was sold, and touching such a leftover crashes, too. So only the player and our own widgets are kept from frame to
-- frame. Of an ore we keep its card: number, name and address.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function find(path) local o = StaticFindObject(path); if alive(o) then return o end error("not loaded: " .. path, 0) end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
local function guid(g)
  return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end
local function className(o) return o:GetClass():GetFName():ToString() end
-- true when the player has changed the game's language since the last look
local function language()
  local code = find("/Script/Engine.Default__KismetInternationalizationLibrary"):GetCurrentLanguage():ToString()
  if code == spoken then return false end
  local known = code -- zh-Hant-TW, zh-Hant, zh: the closest one there is
  while known and not TEXTS[known] do known = known:match("^(.+)%-") end
  spoken, T = code, TEXTS[known] or TEXTS.en
  return true
end
-- width of a text, counted in Chinese characters
local WIDE = {}
for _, c in utf8.codes("MWmwЖМШЩЫЮжмфшщыю") do WIDE[c] = true end
local function width(s)
  local w = 0
  for _, c in utf8.codes(s) do
    local russian = c >= 0x400 and c < 0x500 -- the game's font has them a little wider than Latin letters
    local capital = c >= 65 and c <= 90 or russian and c < 0x430
    w = w + (c > 0x2e80 and 1 or c == 32 and 0.25 or (WIDE[c] and 0.86 or capital and 0.66 or 0.5) + (russian and 0.1 or 0))
  end
  return w
end
-- for the parts that may fail without taking the rest along; every error is written down once
local told = {}
local function try(what, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  local s = what .. ": " .. tostring(a)
  if not told[s] then told[s] = true; log("ERROR %s", s) end
end

---------------------------------------------------------------- the marks

local BUILT_IN, MOST = 4, 9 -- the first four have a name in texts.lua, all others are there once the player gives them one
local names = 0 -- counts the changes of names
local CRUSH = 1 -- the one that is done with once an ore has been through the crusher
local LONGEST = 8 -- the width of a name, in Chinese characters
local MARKS = {}
for i, hex in ipairs({ 0xB8B4AC, 0xFFB13D, 0x6FB8FF, 0xFF8FA3, 0x7FD06A, 0xC39BFF, 0x5FD6C8, 0xE8DC6A, 0xFF7A4D }) do
  local function part(shift) return ((hex >> shift & 255) / 255) ^ 2.2 end
  MARKS[i] = { key = tostring(i), color = { R = part(16), G = part(8), B = part(0), A = 1 } }
end
M.marks = MARKS

local function there(m) return m and (m <= BUILT_IN or MARKS[m].name ~= nil) or false end
local function nameOf(m) return MARKS[m].name or T.marks[m] end
local function builtIn(m, name)
  for _, words in pairs(TEXTS) do if words.marks[m] == name then return true end end
  return false
end
-- a mark that is not in use yet, and a key for it
local function vacant() for m = BUILT_IN + 1, MOST do if not there(m) then return m end end end
local function withKey(key) for m = 1, MOST do if there(m) and MARKS[m].key == key then return m end end end
local function keyFor(m)
  if not withKey(MARKS[m].key) then return MARKS[m].key end
  for d = 1, 10 do if not withKey(tostring(d % 10)) then return tostring(d % 10) end end
end

local DIGITS = { [0] = "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }
local function keyNamed(s) return Key[s:match("^%d$") and DIGITS[tonumber(s)] or s:match("^%u$") or s:match("^F%d%d?$") or ""] end

-- options.txt has one line for each mark: key=name. It is written at the first start and not part of the download, so that an
-- update does not take the player's own names away.
local OPTIONS = ROOT .. "options.txt"
local HELP = [[
# 一行一个标签：按键=名字。第几行就是第几个标签，请不要打乱顺序。改完保存，下次进游戏生效。
# 前四个名字留空，就用自带的：粉碎、精雕、委托、收藏。想多加就往下接着写，比如 5=送礼，最多九个。
# 在游戏里点右键改的名字、加的标签，也存在这里。按键可以是 0 到 9、A 到 Z、F1 到 F12。
# One line for each label: key=name. Keep the order of the lines. Save the file, it counts from the next start of the game.
# Without a name the first four have their built-in ones. Add more below, such as 5=Gift, up to nine labels.
# Names and labels from the game's right click menu are saved here, too. Keys: 0 to 9, A to Z, F1 to F12.]]
local function option(line)
  return line:gsub("^\239\187\191", ""):match("^[ \t]*([0-9A-Za-z]+)[ \t]*=[ \t]*(.-)[ \t\r]*$")
end
-- Writes the line of one mark and leaves all others as they are: the player may have changed them since the game started. The
-- key only changes if it is given.
local function saveOption(m, key)
  local out, i = {}, 0
  local f = io.open(OPTIONS, "r")
  if not f then out[1] = HELP end
  for line in f and f:lines() or function() end do
    local old = option(line)
    if old then i = i + 1 end
    out[#out + 1] = old and i == m and (key or old) .. "=" .. (MARKS[m].name or "") or line:gsub("\r$", "")
  end
  if f then f:close() end
  for k = i + 1, m do out[#out + 1] = MARKS[k].key .. "=" .. (MARKS[k].name or "") end
  f = io.open(OPTIONS .. ".new", "w")
  if f and f:write(table.concat(out, "\n"), "\n") and f:close() then
    os.remove(OPTIONS)
    if os.rename(OPTIONS .. ".new", OPTIONS) then return true end
  end
  log("ERROR options.txt could not be saved")
  return false
end
local function loadOptions()
  local f = io.open(OPTIONS, "r")
  if not f and os.rename(OPTIONS .. ".new", OPTIONS) then f = io.open(OPTIONS, "r") end -- the game was stopped while saving
  if not f then saveOption(BUILT_IN) return end
  local i = 0
  for line in f:lines() do
    local key, name = option(line)
    if key and i < MOST then
      i = i + 1
      key = key:upper()
      if keyNamed(key) then MARKS[i].key = key else log("options.txt: there is no key %s, mark %d stays on %s", key, i, MARKS[i].key) end
      if not utf8.len(name) then log("options.txt: please save it as UTF-8, the name of mark %d cannot be read", i)
      elseif name ~= "" and not builtIn(i, name) then MARKS[i].name = name end
    end
  end
  f:close()
end

---------------------------------------------------------------- which ore has which mark

-- The file has a line for every change: the number of the ore, then its mark, 0 for none. The last line about an ore counts.
-- Changes are only added at the end, so that a crash of the game cannot damage what is there already.
local marks, version = {}, 0 -- by ore number; counts the changes
local PLACES, file = {}, nil
local HEAD = "Ore Marks: ore number, mark (0 = none). The last line about an ore counts. Delete this file to remove all marks.\n"

local function read(path)
  local f = io.open(path, "r")
  if not f then return end
  local at, lines = {}, 0
  for line in f:lines() do
    local id, m = line:match("^(%x+) (%d)")
    m = tonumber(m)
    if id and #id == 32 and (m == 0 or MARKS[m]) then
      lines = lines + 1
      marks[id], at[id] = m > 0 and m or nil, m > 0 and lines or nil
    end
  end
  f:close()
  local ids = {}
  for id in pairs(marks) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return at[a] < at[b] end)
  return ids, lines
end

-- the same content without the lines that no longer count; the old file goes only when the new one is complete
local function tidy(path, ids)
  local out = { HEAD }
  for k = math.max(1, #ids - KEEP + 1), #ids do out[#out + 1] = ids[k] .. " " .. marks[ids[k]] .. "\n" end
  for k = 1, #ids - KEEP do marks[ids[k]] = nil end
  local f = io.open(path .. ".new", "w")
  if f and f:write(table.concat(out)) and f:close() and os.remove(path) then os.rename(path .. ".new", path) end
end

local function load()
  local base = os.getenv("LOCALAPPDATA") -- next to the game's own settings, so that updates of the mod do not touch it
  PLACES = { ROOT .. "OreMarks.txt" }
  if base then table.insert(PLACES, 1, base .. "\\GCMC\\Saved\\OreMarks.txt") end
  marks, file = {}, nil
  for _, path in ipairs(PLACES) do
    local ids, lines = read(path)
    if not ids and os.rename(path .. ".new", path) then ids, lines = read(path) end -- the game was stopped while tidying up
    if ids then
      file = path
      if lines > #ids * 2 + 500 or #ids > KEEP then tidy(path, ids) end
      return #ids
    end
  end
  return 0
end

local function save(ids)
  local out = {}
  for i, id in ipairs(ids) do out[i] = id .. " " .. (marks[id] or 0) .. "\n" end
  for _, path in ipairs(file and { file } or PLACES) do
    local f = io.open(path, "a")
    if f and f:write(file and "" or HEAD, table.concat(out)) and f:close() then file = path return true end
  end
  log("ERROR the marks could not be saved")
  return false
end

local function isOre(o)
  local class = alive(o) and StaticFindObject(ORE_CLASS)
  return alive(class) and o:IsA(class)
end
local function idOf(ore) local id = guid(ore.Guid); if id ~= NO_ID then return id end end

local function card(ore) return { id = idOf(ore), name = ore:GetFullName(), at = ore:GetAddress() } end

-- An ore that was marked before it went into the storage, and a fresh piece of an ore, may still get another number. They are
-- looked at once a second until they lie in the storage, and the mark goes along. By address: the card, and the mark if the
-- ore has no number yet. They are asked for by name; searching through all objects of the game would take milliseconds each time.
local watched = {}
local function watch(c, m)
  watched[c.at] = { id = c.id, name = c.name, mark = not c.id and m or nil, till = os.clock() + 1800 }
end

-- the mark of an ore, by its card; an ore in the storage is known by its number alone
local function markOf(c)
  local w = not c.id and watched[c.at]
  local m = c.id and marks[c.id] or w and w.name == c.name and w.mark or nil
  return there(m) and m or nil
end

local function short(id) return id and id:sub(1, 8) or "(no number yet)" end

local function follow(now)
  local new, all = {}, nil
  for at, w in pairs(watched) do
    local ore = StaticFindObject((w.name:match(" (.*)$")))
    if not alive(ore) or ore:GetAddress() ~= at then -- it is gone, most likely; look everywhere before we give up
      all, ore = all or FindAllOf(ORE) or {}, nil
      for _, o in ipairs(all) do if alive(o) and o:GetAddress() == at and o:GetFullName() == w.name then ore = o end end
    end
    local id = ore and idOf(ore)
    if id and id ~= w.id then
      local m = w.id and marks[w.id] or w.mark
      if m and not marks[id] then
        marks[id] = m
        new[#new + 1] = id
        log("mark %d goes along from %s to %s", m, short(w.id), short(id))
      end
      w.id, w.mark = id, nil
    end
    if not ore or now > w.till then watched[at] = nil end
  end
  if #new > 0 then version = version + 1; save(new) end
end

local function allHave(list, m)
  for _, c in ipairs(list) do if markOf(c) ~= m then return false end end
  return true
end

-- Put a mark on these ores, or take it off if all of them have it. The list has their cards, or only their numbers. Returns
-- whether the mark is on now, and whether it could be saved.
function M.put(list, m)
  local on, ids = not allHave(list, m), {}
  for _, c in ipairs(list) do
    if c.id then marks[c.id] = on and m or nil; ids[#ids + 1] = c.id end
    if c.at then watch(c, on and m or nil) end
  end
  version = version + 1
  return on, #ids == 0 or save(ids)
end

-- a mark is no longer in use: take it off all ores
local function forget(m)
  local ids = {}
  for id, k in pairs(marks) do if k == m then ids[#ids + 1] = id end end
  for _, id in ipairs(ids) do marks[id] = nil end
  for _, w in pairs(watched) do if w.mark == m then w.mark = nil end end
  version = version + 1
  return #ids == 0 or save(ids)
end

-- A piece was cut from an ore: it gets the same mark, once, unless it has one of its own. The game tells this in several ways,
-- some of them before the piece has its number.
local done = {} -- pieces that have got their mark: name by address
local function inherit(piece, ore, how)
  if not isOre(piece) or not isOre(ore) then return end
  local c, from = card(piece), card(ore)
  local m = markOf(from)
  if not m or c.name == from.name or done[c.at] == c.name then return end
  if c.id == from.id then c.id = nil end -- it has only the number of the whole ore so far
  if c.id then
    if marks[c.id] then return end
    marks[c.id], version = m, version + 1
    save({ c.id })
  end
  watch(c, m)
  done[c.at] = c.name
  log("a piece of %s keeps mark %d, its number: %s (%s)", short(from.id), m, short(c.id), how)
end

-- An ore came out of the crusher. With a name of the player's own the mark may mean anything, so then it stays.
local function crushed(ore)
  if not isOre(ore) or MARKS[CRUSH].name then return end
  local c = card(ore)
  if markOf(c) ~= CRUSH then return end
  watched[c.at], version = nil, version + 1
  if c.id then marks[c.id] = nil; save({ c.id }) end
end

---------------------------------------------------------------- widgets

local function rgba(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local WHITE, GOLD, GREY = rgba(0.86, 0.82, 0.74), rgba(1, 0.70, 0.24), rgba(0.50, 0.47, 0.42)
local DARK, BRASS, CLEAR, GLOW = rgba(0.010, 0.008, 0.007, 0.90), rgba(0.30, 0.23, 0.13, 0.95), rgba(0, 0, 0, 0), rgba(1, 0.70, 0.30, 0.12)
local PLATE = rgba(0.02, 0.016, 0.012, 0.94)
local VISIBLE, COLLAPSED, NO_CLICKS, NO_CLICKS_SELF = 0, 1, 3, 4 -- ESlateVisibility
local FILL, LEFT, CENTER, RIGHT = 0, 1, 2, 3 -- alignment
local function pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end

local function construct(class, outer)
  local o = StaticConstructObject(find("/Script/UMG." .. class), outer)
  if not alive(o) then error("could not create " .. class, 0) end
  return o
end

local function paint(brush, fill, line, width, radius)
  local r, o = radius or 0, brush.OutlineSettings
  brush.DrawAs = 4 -- rounded box
  brush.TintColor = { SpecifiedColor = fill, ColorUseRule = 0 }
  o.RoundingType = 0
  o.CornerRadii = { X = r, Y = r, Z = r, W = r }
  o.Color = { SpecifiedColor = line or fill, ColorUseRule = 0 }
  o.Width = line and width or 0
end

local function box(outer, fill, line, width, radius, padding)
  local b = construct("Border", outer)
  paint(b.Background, fill, line, width, radius)
  b:SetPadding(padding or pad(0, 0, 0, 0))
  return b
end

local function button(outer, normal, line)
  local b = construct("Button", outer)
  local s = b.WidgetStyle
  paint(s.Normal, normal or CLEAR, line, 1, 2)
  paint(s.Hovered, normal or GLOW, line or BRASS, 1, 2)
  paint(s.Pressed, normal or GLOW, line or GOLD, 1, 2)
  paint(s.Disabled, CLEAR)
  s.NormalPadding, s.PressedPadding = pad(0, 0, 0, 0), pad(0, 0, 0, 0)
  b.IsFocusable = false -- the keyboard stays with the game
  return b
end

local function letters(font, size, weight) -- font: that part of a widget
  local name = "SourceHanSerifSC-" .. (weight or "SemiBold") .. "_Font"
  local asset = StaticFindObject(FONTS .. (weight or "SemiBold") .. "_Font." .. name)
  if alive(asset) then font.FontObject = asset; font.TypefaceFontName = FName("None") end
  font.Size = size
end

local function text(outer, size, color, weight, s)
  local tb = construct("TextBlock", outer)
  letters(tb.Font, size, weight)
  tb:SetColorAndOpacity({ SpecifiedColor = color, ColorUseRule = 0 })
  if s then tb:SetText(FText(s)) end
  return tb
end

-- A line to write in. Enter and a click elsewhere take the keyboard away from it. For Esc see waitForEsc.
local function field(outer, size, color)
  local e = construct("EditableText", outer)
  local style = e.WidgetStyle
  letters(style.Font, size)
  style.ColorAndOpacity = { SpecifiedColor = color, ColorUseRule = 0 }
  paint(style.BackgroundImageSelected, rgba(1, 0.70, 0.30, 0.35))
  paint(style.CaretImage, color)
  e.SelectAllTextWhenFocused, e.RevertTextOnEscape, e.ClearKeyboardFocusOnCommit = true, true, true
  e.AllowContextMenu = false
  e.MinimumDesiredWidth = 90
  return e
end

-- add child to a box, button or border; o: pad, h and v (alignment)
local function put(parent, child, o)
  local class, slot = className(parent), nil
  if class == "HorizontalBox" then slot = parent:AddChildToHorizontalBox(child)
  elseif class == "VerticalBox" then slot = parent:AddChildToVerticalBox(child)
  elseif class == "Overlay" then slot = parent:AddChildToOverlay(child)
  else slot = parent:SetContent(child) end
  if not alive(slot) then error("could not fill " .. class, 0) end
  if o then
    if o.pad then slot:SetPadding(o.pad) end
    if o.h then slot:SetHorizontalAlignment(o.h) end
    if o.v then slot:SetVerticalAlignment(o.v) end
  end
  return slot
end

-- If this mod stops while a page is open, nobody takes its layers off the screen any more. So the game does it by itself ten
-- seconds after the last call of this, and while the mod is running it is called four times a second.
local timer -- nil: not tried yet, false: the game does not take it
local function expire(host)
  if timer == false then return end
  local lib = find("/Script/Engine.Default__KismetSystemLibrary")
  local ok, err = pcall(function() lib:K2_SetTimer(host, "RemoveFromParent", 10.0, false, false, 0.0, 0.0) end)
  if timer == nil then log("safety timer: %s", ok and "on" or tostring(err)) end
  timer = ok
end

-- an empty full screen layer: one of the game's small widgets with its contents swapped for a canvas
local function layer(pc, order, visibility)
  if not alive(StaticFindObject(FRAME)) then LoadAsset(FRAME) end
  local host = find("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, find(FRAME), pc)
  if not alive(host) or not alive(host.WidgetTree) then error("could not create the layer", 0) end
  local canvas = construct("CanvasPanel", host.WidgetTree)
  host.WidgetTree.RootWidget = canvas
  canvas:SetVisibility(visibility)
  host:SetVisibility(visibility)
  host:AddToViewport(order)
  expire(host)
  return host, canvas
end

-- A widget that is no longer on the screen is thrown away by the game within a minute, and using it after that
-- crashes. Everything of ours hangs on its layer, so look at that before touching anything else.
local function lost(part) return part and not (alive(part.host) and part.host:IsInViewport()) end
local function remove(part) if part and alive(part.host) then part.host:RemoveFromParent() end end

-- only touch a widget when something changed; p: the page part that remembers it; clicks: it is there for the mouse, too
local function set(p, tb, s) if p.shown[tb] ~= s then p.shown[tb] = s; tb:SetText(FText(s)) end end
local function tint(p, tb, c)
  if p.tints[tb] ~= c then p.tints[tb] = c; tb:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end
end
local function show(p, w, on, clicks)
  local how = not on and COLLAPSED or clicks and VISIBLE or NO_CLICKS
  if p.seen[w] ~= how then p.seen[w] = how; w:SetVisibility(how) end
end
local function part(host, canvas) return { host = host, canvas = canvas, shown = {}, tints = {}, seen = {} } end

-- the little plate with the name of a mark
local function plate(outer, m, size)
  local w = box(outer, PLATE, MARKS[m].color, 1, 3, pad(5, 0, 5, 1))
  local tb = text(w, size, MARKS[m].color)
  put(w, tb)
  return w, tb
end

local function layouts() return find("/Script/UMG.Default__WidgetLayoutLibrary") end
local function onScreen(pc, world) -- where a point of the world is on the screen, and whether it is in front of the player at all
  local out = {}
  local ahead = layouts():ProjectWorldLocationToWidgetPosition(pc, world, out, false)
  return out.ScreenPosition or out, ahead ~= false
end

---------------------------------------------------------------- the open storage page

local S -- everything about it

-- where the storage grid is on screen: the middle of its first cell and the steps from cell to cell
local function view(pc)
  local from, to = onScreen(pc, S.from), onScreen(pc, S.to)
  return { x = from.X, y = from.Y, dx = (to.X - from.X) / math.max(1, S.W - 1), dy = (to.Y - from.Y) / math.max(1, S.H - 1) }
end

-- how far two views are apart
local function apart(a, b)
  return math.abs(a.x - b.x) + math.abs(a.y - b.y) + (math.abs(a.dx - b.dx) + math.abs(a.dy - b.dy)) * 20
end
local function camera(pc) -- true when the picture moved
  local v = view(pc)
  if S.view and apart(S.view, v) < 0.1 then return false end
  S.view = v
  return true
end

-- centre and half size of an ore on screen
local function area(id)
  local it, v = S.items[id], S.view
  return v.x + (it.x + it.w / 2 - 0.5) * v.dx, v.y + (it.y + it.h / 2 - 0.5) * v.dy, it.w / 2 * math.abs(v.dx), it.h / 2 * math.abs(v.dy)
end

-- four times a second, and at once in another room: what lies where
local function refresh(pawn, st)
  local items, now, before = st.PlacedItems, {}, S.items
  local function world(x, y)
    local g = pawn:GetWorldPositionByStoragePosition({ X = x, Y = y }, { X = 1, Y = 1 })
    g = st:PositionInOwningRoom({ X = g.X, Y = g.Y, Z = g.Z })
    return { X = g.X, Y = g.Y, Z = g.Z }
  end
  local W, H = st.StorageSize.X, st.StorageSize.Y
  if W ~= S.W or H ~= S.H then S.dirty = true end
  S.roomAt, S.W, S.H = st:GetAddress(), W, H
  S.from, S.to = world(0, 0), world(S.W - 1, S.H - 1)
  for k = 1, #items do
    local it = items[k]
    local id = guid(it.GUID)
    local n, o = { x = it.Position.X, y = it.Position.Y, w = it.Size.X, h = it.Size.Y }, before[id]
    now[id] = n
    if not o or o.x ~= n.x or o.y ~= n.y or o.w ~= n.w or o.h ~= n.h then S.dirty = true end
  end
  for id in pairs(before) do if not now[id] then S.dirty = true end end
  S.items = now
  for at, w in pairs(watched) do if w.id and now[w.id] then watched[at] = nil end end -- it is at home, and its number stays
end

-- The mouse can go down and up again between two looks. So a click also throws a small empty widget out of the button: if that
-- is gone, there was a click. The next one gets a new widget, the game may have thrown the old one away already.
local function listen(b)
  local flag = construct("SizeBox", b.w)
  b.w.OnClicked:Add(flag, "RemoveFromParent")
  put(b.row, flag)
  b.full = b.row:GetChildrenCount()
end
local function clicked(b)
  local was, hit = b.down, false
  b.down = b.w:IsPressed()
  if b.full and b.row:GetChildrenCount() < b.full then hit, b.full = true, nil; try("click", listen, b) end
  return hit or was and not b.down and b.w:IsHovered()
end

-- a button with a word on it, or with nothing; fill: always this colour, also under the mouse
local function word(outer, s, size, color, padding, fill)
  local b = { w = button(outer, fill, fill) }
  b.row = construct("HorizontalBox", b.w)
  if s then put(b.row, text(b.row, size, color, "Medium", s), { v = CENTER }) end
  try("click", listen, b)
  put(b.w, b.row, { pad = padding, v = CENTER })
  return b
end
-- the key of a mark, as a small cap
local function cap(outer, m)
  local w = box(outer, CLEAR, BRASS, 1, 2, pad(4, 0, 4, 0))
  put(w, text(w, 10, WHITE, "Medium", MARKS[m].key))
  put(outer, w, { v = CENTER, pad = pad(0, 0, 5, 0) })
end
-- a button for a mark: its key, its name and, if wanted, how many ores have it
local function chip(outer, m, counted)
  local c = { w = button(outer) }
  local all = construct("Overlay", c.w)
  c.row, c.glow = construct("HorizontalBox", c.w), box(all, GLOW, MARKS[m].color, 1, 2)
  cap(c.row, m)
  c.name = text(c.row, 12, GREY)
  put(c.row, c.name, { v = CENTER })
  if counted then c.count = text(c.row, 11, WHITE, "Medium"); put(c.row, c.count, { v = CENTER, pad = pad(5, 0, 0, 0) }) end
  try("click", listen, c)
  put(all, c.glow, { h = FILL, v = FILL }); put(all, c.row, { pad = pad(9, 1, 9, 2), h = counted and CENTER or LEFT, v = CENTER })
  put(c.w, all, { pad = pad(0, 0, 0, 0), h = FILL, v = FILL })
  return c
end

-- the line at the bottom: every mark with its key, its name and how many ores in here have it
local function buildLegend(pc)
  S.legend = part(layer(pc, 0, NO_CLICKS_SELF))
  local L = S.legend
  local back = button(L.canvas, DARK, BRASS) -- a button, so that clicks beside the marks never reach the storage behind it
  local line = construct("HorizontalBox", back)
  L.back, L.chips, L.names = back, {}, names
  for m = 1, MOST do
    if there(m) then
      L.chips[m] = chip(line, m, true)
      show(L, L.chips[m].glow, false)
      put(line, L.chips[m].w, { pad = pad(1, 0, 1, 0) })
    end
  end
  if vacant() then
    L.plus = word(line, "＋", 12, GREY, pad(7, 1, 7, 2))
    put(line, L.plus.w, { pad = pad(1, 0, 1, 0), v = FILL })
  end
  put(back, line, { pad = pad(4, 3, 4, 3) })
  L.note = box(L.canvas, DARK, nil, 0, 3, pad(10, 1, 10, 2))
  L.noteText = text(L.note, 11, WHITE, "Medium")
  put(L.note, L.noteText)
  show(L, L.note, false)
  for w, y in pairs({ [back] = -10, [L.note] = -48 }) do
    local slot = L.canvas:AddChildToCanvas(w)
    slot:SetAnchors({ Minimum = { X = 0.5, Y = 1 }, Maximum = { X = 0.5, Y = 1 } })
    slot:SetAlignment({ X = 0.5, Y = 1 })
    slot:SetPosition({ X = 0, Y = y })
    slot:SetAutoSize(true)
  end
end

-- a widget on the storage picture; sized: SetSize says how big it is, otherwise it is as big as its text
local function onCanvas(canvas, w, alignX, alignY, sized)
  local slot = canvas:AddChildToCanvas(w)
  slot:SetAutoSize(not sized)
  slot:SetAlignment({ X = alignX, Y = alignY })
  w:SetRenderTransformPivot({ X = alignX, Y = alignY })
  return slot
end

-- which ore gets which plate
local function draw(pc)
  local count, room = {}, 8 -- room: new widgets per frame
  for m = 1, MOST do count[m] = 0 end
  S.dirty, S.more, S.moved, S.version, S.count = false, false, true, version, count
  S.over = S.over or part(layer(pc, -5, NO_CLICKS))
  for id in pairs(S.items) do
    local m = markOf({ id = id })
    if m then
      count[m] = count[m] + 1
      local g = S.plates[m][count[m]]
      if not g and room > 0 then
        room, g = room - 1, {}
        g.w, g.text = plate(S.over.canvas, m, 10)
        g.slot = onCanvas(S.over.canvas, g.w, 1, 0)
        S.plates[m][count[m]] = g
      end
      if g then g.id = id else S.more = true end
    end
  end
  for m = 1, MOST do for k = count[m] + 1, #S.plates[m] do S.plates[m][k].id = nil end end
end

-- To show the ores with one mark only, the storage goes dark around them. All of it, not just the cells of the other ores:
-- mushrooms and the like stick out of the cells of the ore they grow on. That is also why there is some light around the ores
-- that stay bright, wherever no other ore lies. The dark is made of rectangles side by side.
local DIM = 0.62 -- how dark it is; 1 would be black
local SHADES = 8 -- the light fades out over one cell, in so many steps
local MANY = 400 -- if that takes more rectangles than this, half as many steps have to do
local CELL = 400 -- a cell on the canvas of the dark: longer than on any screen, scaled down no gaps show

-- Lists the rectangles, the big ones first. They must not overlap, or it would be twice as dark there.
local function cut(n) -- n: a cell has so many parts across and down
  local full = math.max(1, n // 4) -- the light starts to fade out after a quarter of a cell
  local border, light, edge = n - full, { [0] = 0 }, { [0] = DIM }
  for d = 1, n do light[d] = DIM * math.max(0, d - full - 0.5) / border end
  for d = 1, border do edge[d] = light[n + 1 - d] end -- beyond the storage the dark fades out
  local W, H, dark, others, out = S.W * n + 2 * border, S.H * n + 2 * border, {}, {}, {}
  -- an ore gets shades[0], the parts next to it shades[1] and so on; lighter: but no part gets darker than it was
  local function paint(it, shades, lighter)
    local x, y, w, h, far = it.x * n + border, it.y * n + border, it.w * n, it.h * n, #shades
    for j = math.max(0, y - far), math.min(H, y + h + far) - 1 do
      for i = math.max(0, x - far), math.min(W, x + w + far) - 1 do
        local k, s = j * W + i, shades[math.max(0, y - j, j - y - h + 1, x - i, i - x - w + 1)]
        if not lighter or s < dark[k] then dark[k] = s end
      end
    end
  end
  paint({ x = 0, y = 0, w = S.W, h = S.H }, edge)
  for id, it in pairs(S.items) do
    if markOf({ id = id }) == S.only then paint(it, light, true) else others[#others + 1] = it end
  end
  for _, it in ipairs(others) do paint(it, { [0] = DIM }) end
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local at = y * W + x
      local d, w, h = dark[at], 1, 1
      if d > 0 then -- as far as it goes to the right, then as far down as all of that goes
        while x + w < W and dark[at + w] == d do w = w + 1 end
        local function same(row) for k = row, row + w - 1 do if dark[k] ~= d then return false end end return true end
        while same(at + h * W) do h = h + 1 end
        for j = 0, h - 1 do for k = at + j * W, at + j * W + w - 1 do dark[k] = 0 end end
        out[#out + 1] = { x = (x - border) / n, y = (y - border) / n, w = w / n, h = h / n, dark = d } -- in cells
      end
    end
  end
  if #out > MANY and n > 2 then return cut(n // 2) end
  table.sort(out, function(a, b) return a.w * a.h > b.w * b.h end)
  return out
end

-- after every change
local function darken(now)
  local O, D = S.over, S.dark
  if not D then
    D = { w = construct("CanvasPanel", O.canvas), pieces = {}, strength = 0, at = now }
    D.slot = onCanvas(O.canvas, D.w, 0, 0, true)
    D.slot:SetZOrder(1) -- above the plates
    S.dark = D
  end
  D.slot:SetSize({ X = S.W * CELL, Y = S.H * CELL })
  D.cut, D.placed = cut(SHADES), 0
  for k = #D.cut + 1, #D.pieces do show(O, D.pieces[k].w, false) end
end

-- Every frame: the pieces go to their places, a few new ones at a time, and the dark comes and goes softly. It is lighter while
-- the player carries an ore, so that this ore and the free places can be seen.
local function dusk(now)
  local O, D, room = S.over, S.dark, 8
  if not D then return end
  while S.only and D.placed < #D.cut do
    local k = D.placed + 1
    local r, p = D.cut[k], D.pieces[k]
    if not p then
      if room == 0 then break end
      room, p = room - 1, { w = box(D.w, rgba(0, 0, 0)) }
      p.slot = onCanvas(D.w, p.w, 0, 0, true)
      D.pieces[k] = p
    end
    p.slot:SetPosition({ X = r.x * CELL, Y = r.y * CELL }); p.slot:SetSize({ X = r.w * CELL, Y = r.h * CELL })
    p.w:SetRenderOpacity(r.dark)
    show(O, p.w, true)
    D.placed = k
  end
  local want = not S.only and 0 or S.held and now - S.heldAt > 0.2 and 0.4 or 1
  local step = (now - D.at) / 0.15
  D.at = now
  if D.strength ~= want then
    D.strength = D.strength < want and math.min(want, D.strength + step) or math.max(want, D.strength - step)
    D.w:SetRenderOpacity(D.strength)
    show(O, D.w, D.strength > 0)
  end
end

local function layout()
  S.moved = false
  local O, D, v = S.over, S.dark, S.view
  local scale = math.max(0.8, math.min(1.6, math.abs(v.dx) / 75))
  for m = 1, MOST do
    local name = nameOf(m) or ""
    local wide = (width(name) * 13.4 + 12) * scale
    for _, g in ipairs(S.plates[m]) do
      show(O, g.w, g.id and g.id ~= S.held)
      if g.id then
        local x, y, w, h = area(g.id)
        local fit = math.min(1, w * 2 / wide) -- a long name becomes a little smaller; on a narrow ore there is only the key
        set(O, g.text, fit >= 0.8 and name or MARKS[m].key)
        g.slot:SetPosition({ X = x + w - 3 * scale, Y = y - h + 3 * scale })
        local size = fit >= 0.8 and scale * fit or scale
        if g.scale ~= size then g.scale = size; g.w:SetRenderScale({ X = size, Y = size }) end
      end
    end
  end
  if D then -- from the outer corner of the first cell
    D.slot:SetPosition({ X = v.x - v.dx / 2, Y = v.y - v.dy / 2 })
    D.w:SetRenderScale({ X = v.dx / CELL, Y = v.dy / CELL })
  end
end

local function note(s) S.note = { text = s, till = os.clock() + 3 } end
local function anyWith(m) for id in pairs(S.items) do if marks[id] == m then return true end end return false end

local function legend(now)
  local L, s = S.legend, S.note and now < S.note.till and S.note.text
  if L.back:IsHovered() then S.on = 0 end
  for m, c in pairs(L.chips) do
    local n = S.count[m]
    if clicked(c) then S.only, S.dirty = S.only ~= m and n > 0 and m or nil, true end
    set(L, c.name, nameOf(m)); tint(L, c.name, n > 0 and MARKS[m].color or GREY)
    set(L, c.count, n > 0 and "×" .. n or ""); show(L, c.count, n > 0)
    show(L, c.glow, S.only == m)
    if c.w:IsHovered() then
      S.on = m
      s = s or S.only == m and T.all or T.only:format(MARKS[m].key)
    end
  end
  if L.plus then
    if clicked(L.plus) then S.adding = true end
    if L.plus.w:IsHovered() then s = s or T.add end
  end
  s = s or S.only and S.count[S.only] == 0 and T.empty or next(marks) == nil and T.first
  if s then set(L, L.noteText, s) end
  show(L, L.note, s)
end

-- the ore a key is meant for: the one under the mouse, or that of the open window if the mouse is on the window
local function pointed(pc, pawn)
  local win = pawn[WINDOW]
  local ore = alive(win) and not win.InDestroy and win[WINDOW_ORE]
  local own = isOre(ore) and idOf(ore) or nil
  if own and win:IsHovered() then return own end
  local p = layouts():GetMousePositionOnViewport(pc)
  for id in pairs(S.items) do
    local x, y, w, h = area(id)
    if math.abs(p.X - x) < w and math.abs(p.Y - y) < h then return id end
  end
  return own
end

-- the ores the player has selected, by number
local function selected(pawn)
  local overlay, out, ids = pawn.SelectionOverlay, {}, {}
  if not alive(overlay) or not overlay:GetSelectionActionTargets(nil, out) then return ids end
  for _, ore in ipairs(out.Actors or out) do
    if type(ore) == "userdata" and ore.get then ore = ore:get() end
    local id = isOre(ore) and idOf(ore)
    if id then ids[id] = true end
  end
  return ids
end

local function inStorage(pc, pawn)
  local list, id = {}, pointed(pc, pawn)
  local all = try("selection", selected, pawn) or {}
  if id and not all[id] then return { { id = id } } end
  for other in pairs(all) do list[#list + 1] = { id = other } end
  return list
end

local function mark(list, m, where)
  local on, saved = M.put(list, m)
  log("mark %d %s: %d ore(s), %s (%s)", m, on and "on" or "off", #list, short(list[1].id), where)
  return on, saved
end
local function markStored(list, m)
  local on, saved = mark(list, m, "storage")
  if not saved then note(T.notSaved) end
  if not on and S.only == m and not anyWith(m) then S.only = nil end -- that was the last one: show everything again
end

---------------------------------------------------------------- the menu of the right mouse button

-- a name as the player wrote it, fit for a line of options.txt and for a small plate; nil if it cannot be read
local function clean(s)
  if not utf8.len(s) then return end
  local w, out = 0, {}
  s = s:gsub("\227\128\128", " "):gsub("[\0-\31\127]", " "):gsub("^ +", "") -- the first one is the wide blank of Chinese text
  for _, c in utf8.codes(s) do
    w = w + (c > 0x2e80 and 1 or 0.5)
    if w > LONGEST then break end
    out[#out + 1] = utf8.char(c)
  end
  return (table.concat(out):gsub(" +$", ""))
end

-- Gives a mark this name. With an empty one it gets its built-in name back, and one that the player has added is deleted.
local function rename(m, s, key)
  if builtIn(m, s) then s = "" end
  local new = s ~= "" and s or nil
  if new == MARKS[m].name then return end
  MARKS[m].name, names, S.moved = new, names + 1, true
  log("mark %d: %s, key %s", m, new or T.marks[m] or "deleted", MARKS[m].key)
  local saved = saveOption(m, key)
  if not (there(m) or forget(m)) then note(T.notSaved) elseif not saved then note(T.noFile) end
  if S.only == m and not anyWith(m) then S.only = nil end
end

local function addRow(U, m) -- a line of the menu: a click on the mark, or on the word beside it
  local r = { line = construct("Overlay", U.lines) }
  r.front = construct("HorizontalBox", r.line)
  r.pick, r.edit = chip(r.front, m), word(r.front, T.rename, 10, GREY, pad(8, 1, 8, 2))
  put(r.front, r.pick.w):SetSize({ Value = 1, SizeRule = 1 }) -- as wide as there is room
  put(r.front, r.edit.w, { pad = pad(4, 0, 0, 0), v = FILL })
  put(r.line, r.front, { h = FILL, v = FILL })
  put(U.lines, r.line, { h = FILL, pad = pad(0, 1, 0, 1) })
  U.rows[m] = r
  return r
end

-- Write the name of a mark in its line. fresh: it is a new one. That line starts with a blank, so that something is selected and
-- Esc is used up there even if waitForEsc has failed.
local function startEdit(m, fresh)
  local U = S.menu
  if fresh then MARKS[m].key = keyFor(m) end
  local r = U.rows[m] or addRow(U, m)
  if not r.field then
    r.back = box(r.line, PLATE, MARKS[m].color, 1, 2, pad(9, 1, 9, 2))
    local row = construct("HorizontalBox", r.back)
    cap(row, m)
    r.field = field(U.host.WidgetTree, 12, WHITE)
    put(row, r.field, { v = CENTER }):SetSize({ Value = 1, SizeRule = 1 })
    put(r.back, row)
    put(r.line, r.back, { h = FILL, v = FILL })
  end
  local was = fresh and " " or nameOf(m) or ""
  U.edit = { m = m, field = r.field, fresh = fresh, was = was, since = os.clock() }
  r.field:SetText(FText(was))
  show(U, r.front, false); show(U, r.back, true, true); show(U, r.line, true, true)
  r.field:SetKeyboardFocus()
end

local function toGame() find("/Script/UMG.Default__WidgetBlueprintLibrary"):SetFocusToGameViewport() end

-- A line to write in uses Esc only while something in it is selected or changed. Otherwise the game gets the key: it goes to the
-- topmost window that is registered for it, and if there is none, the storage closes. So the menu is registered. It takes the key
-- without a word and is closed in menu(), where UE4SS tells about the key. A function to call instead of nil would end the game:
-- UE4SS 4.0.0 cannot hand one over.
local ESC = "/Script/GCMC.Default__EscInteractionLibrary"
local function waitForEsc(U, pc)
  try("Esc", function()
    find(ESC):RegisterEscWindow(pc, U.host, nil)
    U.pc = pc
  end)
end
local function dropMenu(U)
  if not U or lost(U) then return end
  if alive(U.pc) then try("Esc", function() find(ESC):UnregisterEscWindow(U.pc, U.host) end) end
  remove(U)
end

local function closeMenu()
  local U = S.menu
  S.menu = nil
  if not U or lost(U) then return end
  if U.edit and U.edit.field:HasKeyboardFocus() then toGame() end
  dropMenu(U)
end

-- Beside the mouse. ores: what gets the mark that is clicked; nil if it is only about the names.
local function openMenu(pc, ores)
  closeMenu()
  local U = part(layer(pc, 6, NO_CLICKS_SELF))
  S.menu = U
  U.rows, U.ores, U.look, U.view = {}, ores, 0, S.view
  U.beside = word(U.canvas, nil, nil, nil, nil, CLEAR) -- all of the screen, so that a click beside the menu only closes it
  U.frame = button(U.canvas, DARK, BRASS)
  local wide, col = construct("SizeBox", U.frame), construct("VerticalBox", U.frame)
  wide:SetMinDesiredWidth(200)
  if ores and #ores > 1 then put(col, text(col, 11, WHITE, "Medium", T.many:format(#ores)), { pad = pad(9, 1, 9, 3) }) end
  U.lines = construct("VerticalBox", col)
  put(col, U.lines, { h = FILL })
  for m = 1, MOST do if there(m) then addRow(U, m) end end
  U.add = word(col, "＋ " .. T.add, 11, WHITE, pad(9, 1, 9, 2))
  put(col, U.add.w, { h = FILL, pad = pad(0, 1, 0, 1) })
  U.hint = text(col, 10, GREY, "Medium")
  put(col, U.hint, { pad = pad(9, 3, 9, 2) })
  put(wide, col)
  put(U.frame, wide, { pad = pad(4, 4, 4, 4) })
  local slot = U.canvas:AddChildToCanvas(U.beside.w)
  slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
  slot:SetOffsets(pad(0, 0, 0, 0))
  local lib = layouts()
  local p, size, scale = lib:GetMousePositionOnViewport(pc), lib:GetViewportSize(pc), lib:GetViewportScale(pc)
  slot = U.canvas:AddChildToCanvas(U.frame)
  slot:SetAutoSize(true)
  slot:SetAlignment({ X = p.X > size.X / scale * 0.8 and 1 or 0, Y = p.Y > size.Y / scale * 0.6 and 1 or 0 }) -- away from the edges
  slot:SetPosition({ X = p.X, Y = p.Y })
  waitForEsc(U, pc)
end

-- The player is writing: E.text is what is in the line. Returns true when that is over, by Enter or by a click elsewhere.
local function written(E, now)
  if E.field:HasKeyboardFocus() then
    E.had, E.text = true, E.field:GetText():ToString()
    return false
  elseif E.had and now - E.since > 0.3 then
    local s = E.field:GetText():ToString()
    if s ~= E.was then E.text = s end -- the last letter may be as new as the Enter
    toGame() -- after an Enter nobody has the keyboard
    return true
  elseif now - E.since < 1 then
    E.field:SetKeyboardFocus()
    return false
  end
  log("ERROR the line to write in does not get the keyboard")
  note(T.noTyping)
  E.text = nil
  return true
end

local escaped = false -- Esc went down since the last frame

local function menu(now)
  local U = S.menu
  if now >= U.look then U.look = now + 0.25; expire(U.host) end
  local E = U.edit
  if escaped then U.quit = now + 0.1 end -- a moment later: by then the game has had its turn with the key
  if U.quit and now >= U.quit then closeMenu() return end
  local done = E and not U.quit and written(E, now)
  if done then
    U.edit = nil
    local s = E.text and clean(E.text)
    if s and not (E.fresh and s == "") then rename(E.m, s, E.fresh and MARKS[E.m].key) end
    if E.fresh and U.ores and there(E.m) then -- it was meant for these ores
      if not allHave(U.ores, E.m) then markStored(U.ores, E.m) end
      closeMenu()
      return
    end
    E = nil
  end
  if clicked(U.beside) then closeMenu() return end
  local down = U.beside.down
  if U.frame:IsHovered() then S.on = 0 end
  for m, r in pairs(U.rows) do
    local typing = E and E.m == m
    if there(m) and not typing then
      local picked = clicked(r.pick)
      if picked and U.ores then markStored(U.ores, m); closeMenu() return end
      if picked or clicked(r.edit) then startEdit(m) return end
      down = down or r.pick.down or r.edit.down
      if r.line:IsHovered() then S.on = m end
      set(U, r.pick.name, nameOf(m)); tint(U, r.pick.name, MARKS[m].color)
      show(U, r.pick.glow, U.ores and allHave(U.ores, m))
    end
    show(U, r.line, there(m) or typing, true); show(U, r.front, not typing, true)
    if r.back then show(U, r.back, typing, true) end
  end
  local free = vacant()
  if free and clicked(U.add) then startEdit(free, true) return end
  show(U, U.add.w, free and not (E and E.fresh), true)
  local s = E and (E.fresh and T.fresh or E.m <= BUILT_IN and T.back:format(T.marks[E.m]) or T.drop)
  if s then set(U, U.hint, s) end
  show(U, U.hint, s)
  if done and not U.ores and not (down or free and U.add.down) then closeMenu() end -- it was only about this name
end

-- A short click with the right button. While it is held down the game moves the picture with the mouse, so both must have
-- stayed where they were. Returns what it was on: a mark of ours, 0 for the rest of what is ours, false for the storage.
local tapped = false -- UE4SS says that the button went down since the last frame
local button, told, clicks = nil, false, 0 -- whether the game tells about the button, so that UE4SS is not needed for it
local function rightClick(pc, now)
  button = button or { KeyName = FName("RightMouseButton") }
  local down = pc:IsInputKeyDown(button)
  local new = down or pc:WasInputKeyJustPressed(button) -- a touchpad may let go of it at once
  told = told or new
  local r = S.right
  if not (r or new or tapped and not told) then return end
  local p = layouts():GetMousePositionOnViewport(pc)
  if not r then r = { x = p.X, y = p.Y, view = S.view, at = now, on = S.on or false }; S.right = r end
  if math.abs(p.X - r.x) + math.abs(p.Y - r.y) > 8 or apart(r.view, S.view) > 6 then r.moved = true end
  if down or not told and now - r.at < 0.2 then return end
  S.right = nil
  if r.moved or now - r.at >= 0.5 then return end
  clicks = clicks + 1
  if clicks == 1 then log("right click, told by %s", told and "the game" or "UE4SS only") end
  return r.on
end

local function close()
  if not S then return end
  local s = S
  S = nil
  dropMenu(s.menu)
  remove(s.legend)
  remove(s.over)
end

local function open(pawn)
  language()
  S = { pawnAt = pawn:GetAddress(), items = {}, plates = {}, count = {}, look = 0, dirty = true }
  for m = 1, MOST do S.plates[m] = {}; S.count[m] = 0 end
end

local function report() -- one line for the log when the page opens
  local n, all, some = 0, 0, {}
  for id in pairs(S.items) do
    all = all + 1
    local m = markOf({ id = id })
    if m then n = n + 1; if n <= 8 then some[n] = id:sub(1, 8) .. "=" .. m end end
  end
  log("storage: %d of %d ores are marked %s", n, all, table.concat(some, " "))
end

---------------------------------------------------------------- where ores are for sale, and on the workbench

local here = {} -- where the player is, if not in the storage: the ore at hand there, and what the tip says for how long
local tip -- the plate beside the mouse
local taught = false -- the line with all keys was shown once by itself

-- Merchants have ores for sale in the bazaar, and customers bring theirs to the counter of the shop. These pages know the ore whose
-- card is open or that is being inspected, and in these variables what the mouse is on: the ore, or something that hangs on it.
-- An open card is one with buttons, after a click. As long as the mouse only points at an ore, its card has none.
local STALLS = {
  BP_BuyOreWorkPawn_C = { "Hit Actor" },
  BP_ReceptionTable_C = { "QuickPurchaseHoveredOre", "TraceTarget" }, -- the first one is empty with a tool in the hand
}
local function opened(pawn) -- the ore, and whether its card is open
  if isOre(pawn.CurrentClickedOre) then return pawn.CurrentClickedOre, true end
  if pawn.OreInspecting == true and isOre(pawn.InspectedOre) then return pawn.InspectedOre, false end
end
local function underMouse(pawn, names)
  for _, name in ipairs(names) do
    local o = pawn[name]
    while alive(o) do
      if isOre(o) then return o end
      o = o:GetAttachParentActor()
    end
  end
end

-- the middle of an ore on the screen; the game puts the card beside it
local function middle(pc, ore)
  local at = ore:K2_GetActorLocation()
  local p, ahead = onScreen(pc, { X = at.X, Y = at.Y, Z = at.Z })
  return ahead and p or nil
end

local function onBench(pawn) -- the ore on the workbench, or wherever else there are tools, and whether its card is open
  local class = StaticFindObject(TOOLS)
  local tools = alive(class) and pawn:GetComponentByClass(class)
  if not alive(tools) then tools = nil end
  local info = tools and tools.OreInfoCard -- the tools know the card for longer than it is there
  local open = alive(info) and info:IsInViewport()
  if isOre(pawn.CurrentVoxelWorldCtl) then return pawn.CurrentVoxelWorldCtl, open end
  local ore = tools and tools:GetTargetOre()
  if isOre(ore) then return ore, open end
end

local function buildTip(pc)
  tip = part(layer(pc, 5, NO_CLICKS))
  local col = construct("VerticalBox", tip.canvas)
  tip.plates, tip.names, tip.slots, tip.look = {}, {}, {}, 0
  for m = 1, MOST do
    if there(m) then
      tip.plates[m], tip.names[m] = plate(col, m, 13)
      tip.slots[#tip.slots + 1] = put(col, tip.plates[m])
    end
  end
  tip.line = box(col, DARK, nil, 0, 3, pad(8, 1, 8, 2))
  tip.words = text(tip.line, 11, WHITE, "Medium")
  put(tip.line, tip.words)
  tip.slots[#tip.slots + 1] = put(col, tip.line, { pad = pad(0, 3, 0, 0) })
  tip.slot = tip.canvas:AddChildToCanvas(col)
  tip.slot:SetAutoSize(true)
end

local function hideTip() remove(tip); tip = nil end

-- Beside the mouse: the mark of the ore, and a line of text. stall: the game's own card about the ore stands there, to the right of
-- the ore or below it. at: the middle of the ore. The mouse is on its way to the buttons of the open card then, so the plate stays
-- there, on the upper left, where the card never is.
local function drawTip(pc, now, m, s, stall, at)
  if lost(tip) then hideTip() end
  if m or s then
    if not tip then buildTip(pc) end
    tip.till = now + 3
  elseif not tip then return
  elseif now > tip.till then hideTip() return end
  if now >= tip.look then tip.look = now + 0.25; expire(tip.host) end
  for i, w in pairs(tip.plates) do
    if i == m then set(tip, tip.names[i], nameOf(i)) end
    show(tip, w, i == m)
  end
  if s then set(tip, tip.words, s) end
  show(tip, tip.line, s)
  local lib = layouts()
  local p, size, scale = at or lib:GetMousePositionOnViewport(pc), lib:GetViewportSize(pc), lib:GetViewportScale(pc)
  local wide, room = size.X / scale, s and width(s) * 14.7 + 40 or 0 -- the line with all keys can be long
  local left, up = p.X > wide * 0.75 or p.X > wide / 2 and p.X + room > wide, p.Y > size.Y / scale * 0.88 -- away from the edges
  if stall or at then left, up = p.X > math.max(room, 180), at or p.Y > 90 end
  if tip.left ~= left then
    tip.left = left
    for _, slot in ipairs(tip.slots) do slot:SetHorizontalAlignment(left and RIGHT or LEFT) end
  end
  tip.slot:SetAlignment({ X = left and 1 or 0, Y = up and 1 or 0 })
  tip.slot:SetPosition({ X = p.X + (left and -14 or 20), Y = up and math.max(p.Y - 14, 60) or p.Y + 20 })
end

local function allKeys()
  local s = {}
  for m = 1, MOST do if there(m) then s[#s + 1] = MARKS[m].key .. " " .. nameOf(m) end end
  return T.keys:format(table.concat(s, " · "))
end

---------------------------------------------------------------- keys

local pressed = {} -- marks whose keys were pressed since the last frame

-- is the player writing something, for example in the search box of the storage's filter?
local function typing()
  for _, class in ipairs({ "EditableTextBox", "EditableText" }) do
    for _, o in ipairs(FindAllOf(class) or {}) do if alive(o) and o:HasKeyboardFocus() then return true end end
  end
  return false
end

local reported = {}
local function nothing(where) -- once for every place
  if not reported[where] then reported[where] = true; log("a key was pressed, but there is no ore to mark (%s)", where) end
end

-- one line for the log: what the game itself does with our keys and with the right mouse button
local checked = false
local function conflicts()
  checked = true
  local ours, found = {}, {}
  for m, d in ipairs(MARKS) do
    local s = d.key:match("^%d$") and DIGITS[tonumber(d.key)] or d.key
    if there(m) then ours[s:sub(1, 1) .. s:sub(2):lower()] = true end
  end
  for _, map in ipairs(FindAllOf("InputMappingContext") or {}) do
    if alive(map) then
      for _, list in ipairs({ map.Mappings, map.DefaultKeyMappings.Mappings }) do
        for k = 1, #list do
          local key, action = list[k].Key.KeyName:ToString(), list[k].Action
          if ours[key] or key == "RightMouseButton" then
            found[#found + 1] = ("%s = %s in %s"):format(key, alive(action) and action:GetFName():ToString() or "?", map:GetFName():ToString())
          end
        end
      end
    end
  end
  log("the game knows these, too: %s", #found > 0 and table.concat(found, ", ") or "none")
end

---------------------------------------------------------------- every frame

local pc_, look, lookFollow = nil, 0, 0 -- the player; when to look again

local function storage(pc, pawn, st, now)
  if S and (S.pawnAt ~= pawn:GetAddress() or lost(S.legend) or lost(S.over) or lost(S.menu)) then close() end
  local new = not S
  if new then open(pawn) end
  local held = st.bIsDragging and guid(st.DraggedItemGUID) or nil
  if held ~= S.held then S.held, S.heldAt, S.moved, S.look = held, now, true, 0 end
  if now >= S.look or S.roomAt ~= st:GetAddress() then
    S.look = now + 0.25
    if language() then S.moved = true end
    refresh(pawn, st)
    if S.legend then expire(S.legend.host) end
    if S.over then expire(S.over.host) end
  end
  if camera(pc) then S.moved = true end
  local U = S.menu
  if U and not U.edit and apart(U.view, S.view) > 20 then closeMenu(); U = nil end
  if #pressed > 0 and not (held or pawn.InDrag or U and U.edit) and not try("typing", typing) then
    local list = U and U.ores or inStorage(pc, pawn)
    if #list == 0 then note(T.point); nothing(STORAGE) end
    for _, m in ipairs(#list > 0 and pressed or {}) do markStored(list, m) end
    closeMenu()
  end
  local on = rightClick(pc, now)
  if on and on > 0 then
    if not S.menu then openMenu(pc) end
    startEdit(on)
  elseif on == false and not (held or pawn.InDrag) then
    local list = inStorage(pc, pawn)
    if #list > 0 then openMenu(pc, list) else closeMenu() end
  end
  if S.adding then S.adding = nil; openMenu(pc); startEdit(vacant(), true) end
  S.on = nil -- what of ours the mouse is on, from now to the next frame
  if S.menu then menu(now) end
  local changed = S.dirty or S.version ~= version
  if changed or S.more then draw(pc) end
  if changed and S.only then darken(now) end
  if S.moved then layout() end
  dusk(now)
  if S.legend and S.legend.names ~= names then remove(S.legend); S.legend = nil end
  if not S.legend then buildLegend(pc) end
  legend(now)
  if new then report() end
  if not checked then try("keys", conflicts) end
end

local function elsewhere(pc, pawn, now)
  local at = pawn:GetAddress()
  if here.at ~= at then here = { at = at, look = 0, where = className(pawn), till = 0, keysTill = 0, sayTill = 0 } end
  local stall, look, open = STALLS[here.where], now >= here.look or #pressed > 0, nil
  if look then here.look = now + 0.25; language() end
  if look or stall or tip then -- in every frame while the plate may be there: it must not go along with the mouse to an open card
    local before, ore = here.ore, nil
    ore, open = try("open card", stall and opened or onBench, pawn)
    open = open and ore
    here.ore = ore and card(ore) or nil
    if ore and not (before and before.name == here.ore.name) then -- the work on it begins, or its card was opened: a reminder
      if markOf(here.ore) then here.till = now + 4 end
      here.keysTill = 0 -- the line with all keys would hide much of the card
    end
  end
  local under = stall and not here.ore and try("mouse", underMouse, pawn, stall)
  under = under and card(under)
  local ore = under or here.ore
  if under and not taught then taught, here.keysTill = true, now + 8 end
  if #pressed > 0 and not ore then nothing(here.where) end
  if #pressed > 0 and ore and not try("typing", typing) then
    for _, m in ipairs(pressed) do
      local on, saved = mark({ ore }, m, here.where .. (under and ", under the mouse" or ""))
      here.till, here.keysTill, here.sayTill = now + 3, now + 5, now + 2
      here.say = not saved and T.notSaved or not on and T.gone or nil
    end
  end
  local m = ore and (under or now < here.till) and markOf(ore) or nil
  local s = ore and (now < here.sayTill and here.say or now < here.keysTill and allKeys()) or nil
  drawTip(pc, now, m, s, stall, open and (m or s) and try("place", middle, pc, open))
end

function M.tick()
  local now = os.clock()
  if now < look then return end
  if not alive(pc_) then
    pc_ = first("BP_GCMCPlayerController_C")
    if not pc_ then look = now + 1 return end
  end
  if now >= lookFollow then lookFollow = now + 1; follow(now) end
  local pawn = pc_.Pawn
  if not alive(pawn) then close(); hideTip() return end
  local st = className(pawn) == STORAGE and alive(pawn.StorageMgr) and pawn.StorageMgr:GetViewedStorage()
  if alive(st) then
    if tip then hideTip() end
    storage(pc_, pawn, st, now)
  else
    close()
    elsewhere(pc_, pawn, now)
  end
end

function M.state() return { page = S, tip = tip, here = here, marks = marks, watched = watched, file = file } end

---------------------------------------------------------------- start

-- Listening to the game's own functions, which its blueprints call. The callbacks get the parameters wrapped, after the
-- object. Only plain functions: those that go on over several frames, or take a delegate, are not safe to hook.
local function hook(name, before)
  local ok, err = pcall(RegisterHook, "/Script/GCMC." .. name, function(...) try(name, before, ...) end, function() end)
  if not ok then log("cannot listen to %s: %s", name, tostring(err)) end
end

local function hooks()
  -- cutting; the first one tells the root of all pieces, too, but only for the save
  hook("StorageMineralComponent:InheritMineralOrigin", function(Piece, Ore)
    local piece, ore = Piece:get(), Ore:get()
    if alive(piece) and alive(ore) then inherit(piece:GetOwner(), ore:GetOwner(), "origin") end
  end)
  hook("StorageDepositButton:BindSplitChild", function(_, Piece, Ore) inherit(Piece:get(), Ore:get(), "split") end)
  hook("StorageDepositButton:InheritDeposit", function(_, Piece, Ore) inherit(Piece:get(), Ore:get(), "deposit") end)
  -- a machine hands over what it has made
  hook("StorageDepositButton:PrepareFacilityDeposit", function(_, From, Ore)
    local from = From:get()
    if not alive(from) or className(from) ~= CRUSHER then return end
    crushed(Ore:get())
    for _, name in ipairs({ "PendingSmallOres", "PendingOres" }) do
      local ores = from[name]
      for k = 1, #ores do crushed(ores[k]) end
    end
  end)
end

loadOptions()
local known = load()
local does = {} -- what the keys do, also those of marks that are not in use yet
local function forMark(name) does[keyNamed(name)] = function() pressed[#pressed + 1] = withKey(name) end end
for d = 0, 9 do forMark(tostring(d)) end
for _, d in ipairs(MARKS) do forMark(d.key) end
does[Key.ESCAPE] = function() escaped = true end -- only for the menu
does[Key.RIGHT_MOUSE_BUTTON] = function() tapped = true end
for key, act in pairs(does) do
  local function press() ExecuteInGameThread(act) end
  RegisterKeyBind(key, press)
  -- also while the player holds a key for selecting ores or for showing their minerals
  for _, held in ipairs({ "SHIFT", "CONTROL", "ALT" }) do RegisterKeyBind(key, { ModifierKey[held] }, press) end
end
hooks()
RegisterLoadMapPreHook(function() -- everything from the old level is gone
  pc_, S, tip, here, watched, done = nil, nil, nil, {}, {}, {}
end)
local failures = 0
LoopInGameThreadWithDelay(1, function()
  if failures >= 3 then return end
  local ok, err = pcall(M.tick)
  pressed, tapped, escaped = {}, false, false
  if ok then return end
  failures = failures + 1
  log("ERROR %s", tostring(err))
  pcall(close)
  pcall(hideTip)
  look = os.clock() + 5
  if failures >= 3 then log("off after 3 errors until the next start of the game; the marks are safe in the file") end
end)
dofile(ROOT .. "Scripts/workshop.lua")("OreMarks", log) -- a small thing that all of our mods do, see there
log("ready, %d marked ores known, file: %s", known, file or PLACES[1])
return M
