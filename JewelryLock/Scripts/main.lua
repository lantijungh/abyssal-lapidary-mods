-- JewelryLock for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- A lock for jewellery and faceted gems, so that nothing the player wants to keep is given away by accident.
--   presets   every piece that is part of a Jewellery Preset is locked by itself
--   padlock   the button next to the name of the chosen piece locks and unlocks by hand
--   X         the same for the piece the mouse points at in the list, or else for the chosen one (another key: key_lock in options.txt)
--   list      a locked piece has a small padlock at the end of its line
-- While a locked piece is chosen, the game's button that would sell it, register it as a lot, deliver it or place it in a
-- stele is off and says so, and so are Discard and Dismantle, which other mods add to the page. Wearing it, showing it in the
-- cabinet and setting a locked gem work as always.
-- The presets are only read. What was locked or unlocked by hand is kept in a small file of its own; nothing in the save
-- changes. The words are in texts.lua and follow the game's language.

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
  local copy = library and io.open(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/JewelryLock/Scripts/main.lua", "r")
  if copy then
    copy:close()
    print("[JewelryLock] the copy in the game folder is used, the one from the Workshop stays off\n")
    return
  end
end
local TEXTS = dofile(ROOT .. "Scripts/texts.lua")
local T, spoken = TEXTS.en, nil -- the words in use, and the game language they are for
local M = { texts = TEXTS }

local BAG = 1 -- ECharacterWindowField: the page with the player's things
local BUYING = 2 -- ECharacterWindowState: the list shows a merchant's goods
local EXITS = { [9] = "a buyer", [13] = "a commission", [14] = "the auction", [15] = "a stele" } -- in these the chosen piece can go
local LOOKING = 0 -- here the player only looks at the things. The game has no way out then, but other mods add two buttons:
local AWAY = {} -- Discard, by the game's own word in each of its languages, and Dismantle
for word in ("Discard Wegwerfen Descartar Jeter 捨てる 버리기 Выбросить 丢弃 丟棄 Dismantle 拆解"):gmatch("%S+") do AWAY[word] = true end
local GEM, JEWELRY = 3, 4 -- EItemType
local ITEM_ID = "GUID_44_CF0465C64EEA089B43C7A499DA43F817"
local BUTTON = "/Game/AGCMC/UIMisc/WBPs/WBP_GCMCButton.WBP_GCMCButton_C"
local CLOSED, OPEN = "/Game/AGCMC/UIMisc/Texture/T_Icon_PadLock.T_Icon_PadLock", "/Game/AGCMC/UIMisc/Texture/T_Icon_PadLockOpen.T_Icon_PadLockOpen"
local SAVES, SAVE = "/Script/EasyMultiSave.Default__EMSFunctionLibrary", "/Game/AGCMC/SaveSystem/BP_GCMCCustomSave.BP_GCMCCustomSave_C"
local NO_ID = ("0"):rep(32)
local KEEP = 5000 -- so many pieces are remembered; beyond that those that were set first are forgotten

-- UE4SS takes only UTF-8 here and stops with an error at anything else, such as a path with a Chinese user name in it
local function log(fmt, ...)
  local s = "[JewelryLock] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?")))
end
-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always.
-- That check only works for objects fetched in this very frame: the game frees what it no longer uses, such as a closed page,
-- and touching such a leftover crashes, too. So only the player is kept from frame to frame. Everything else is fetched
-- again, from the player down, and remembered by its name; our own widgets are looked for in the page before they are used.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
local function find(path)
  local o = StaticFindObject(path)
  if not alive(o) then o = LoadAsset(path) end
  if alive(o) then return o end
  error("not found: " .. path, 0)
end
-- A part of a widget. In another version of the game it may be missing, and that does not come back as nil but as a null object.
local function part(o, name)
  local p = o[name]
  if alive(p) then return p end
  error("the game has no " .. name, 0)
end
local function guid(g)
  return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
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
-- every error and every message of this kind is written down once
local told = {}
local function once(fmt, ...)
  local s = string.format(fmt, ...)
  if not told[s] then told[s] = true; log("%s", s) end
end
-- for the parts that may fail without taking the rest along
local function try(what, fn, ...)
  local ok, a = pcall(fn, ...)
  if ok then return a end
  once("ERROR %s: %s", what, tostring(a))
end

---------------------------------------------------------------- the hotkey, kept in options.txt next to this mod

-- Any name from UE4SS's table Key. The Mods Manager reads this line and options.txt too, keep the form of both.
local KEYS = { key_lock = "X" }
local KEY_NOTE = "# 快捷键，改好后重启游戏。The hotkey, restart the game after a change: F1 - F12, A - Z, NUM_ONE, HOME ..."
local hotkey = KEYS.key_lock -- the one in use

local function loadOptions()
  local lines, name = {}, nil
  local f = io.open(ROOT .. "options.txt", "r")
  if f then
    for line in f:lines() do
      lines[#lines + 1] = line
      name = line:gsub("^\239\187\191", ""):match("^%s*key_lock%s*=%s*([%w_]*)") or name -- some editors put a mark in front of the first line
    end
    f:close()
  end
  if not name then -- the first start: put the setting there, so that the player finds it
    lines[#lines + 1] = KEY_NOTE; lines[#lines + 1] = "key_lock=" .. hotkey
    f = io.open(ROOT .. "options.txt", "w")
    if not f then log("could not save the options") return end
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
  elseif Key[name:upper()] then hotkey = name:upper()
  else log("options.txt: there is no key called \"%s\", using %s", name, hotkey) end
end

---------------------------------------------------------------- what is locked

-- All of it by item number, the one the game gives every piece and also uses in the presets and in the save.
local hand = {} -- true: locked by hand, false: unlocked by hand although it is part of a preset
local presets = {} -- the name of the preset that the piece is part of

local function locked(id)
  if hand[id] ~= nil then return hand[id] end
  return presets[id] ~= nil
end

-- The file has a line for every change. The last line about a piece counts. Changes are only added at the end, so that a
-- crash of the game cannot damage what is there already.
local PLACES, file, unsaved = {}, nil, false
local STATES = { ["1"] = true, ["0"] = false }
local HEAD = "Jewellery Lock: item number, then 1 = locked by hand, 0 = unlocked by hand although it is in a preset, - = neither."
  .. " The last line about an item counts. Delete this file to forget them all.\n"
local function entry(id) return id .. " " .. (hand[id] and "1" or hand[id] == false and "0" or "-") .. "\n" end

local function read(path)
  local f = io.open(path, "r")
  if not f then return end
  local at, lines = {}, 0
  for line in f:lines() do
    local id, s = line:match("^(%x+) ([01%-])")
    if id and #id == 32 then
      lines = lines + 1
      hand[id] = STATES[s]
      at[id] = hand[id] ~= nil and lines or nil
    end
  end
  f:close()
  local ids = {}
  for id in pairs(hand) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return at[a] < at[b] end)
  return ids, lines
end

-- the same content without the lines that no longer count; the old file goes only when the new one is complete
local function tidy(path, ids)
  local out = { HEAD }
  for k = math.max(1, #ids - KEEP + 1), #ids do out[#out + 1] = entry(ids[k]) end
  for k = 1, #ids - KEEP do hand[ids[k]] = nil end
  local f = io.open(path .. ".new", "w")
  if f and f:write(table.concat(out)) and f:close() and os.remove(path) then os.rename(path .. ".new", path) end
end

local function load()
  local base = os.getenv("LOCALAPPDATA") -- next to the game's own settings, so that updates of the mod do not touch it
  PLACES = { ROOT .. "JewelryLock.txt" }
  if base then table.insert(PLACES, 1, base .. "\\GCMC\\Saved\\JewelryLock.txt") end
  hand, file = {}, nil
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

local function save(id)
  unsaved = true
  for _, path in ipairs(file and { file } or PLACES) do
    local f = io.open(path, "a")
    if f and f:write(file and "" or HEAD, entry(id)) and f:close() then file, unsaved = path, false return end
  end
  log("ERROR what you locked could not be saved")
end

-- lock it, or unlock it if it is locked; by hand only what the presets do not say already
function M.toggle(id)
  local on = not locked(id)
  if on == (presets[id] ~= nil) then hand[id] = nil else hand[id] = on end
  save(id)
  log("%s is %s by hand", id:sub(1, 8), on and "locked" or "unlocked")
end

-- The game keeps the presets in its save object, which lies in memory while a game runs. Asked for the way the game's own
-- blueprints do it; nothing is loaded or written.
local function readPresets(pc)
  local game = find(SAVES):GetCustomSave(pc, find(SAVE), "", "")
  if not alive(game) then error("the game has none yet", 0) end
  local list, now, pieces = game.AdornmentPresets, {}, 0
  for i = 1, #list do
    local name = list[i].Label:ToString():gsub("[\r\n\t]+", " ")
    if name == "" then name = tostring(i) end
    list[i].Items:ForEach(function(_, id)
      id = guid(id:get())
      if id ~= NO_ID and not now[id] then now[id] = name; pieces = pieces + 1 end
    end)
  end
  presets = now
  once("presets: %d with %d pieces", #list, pieces)
  return true
end

---------------------------------------------------------------- widgets

local MARK = 1.4375 -- an odd minimum height that tells our boxes from the game's
local VISIBLE, COLLAPSED, NO_CLICKS = 0, 1, 3 -- ESlateVisibility
local FILL, CENTER, RIGHT = 0, 2, 3 -- alignment
local function rgba(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local LIT, DIM = rgba(0.945, 0.768, 0.616), rgba(0.439, 0.310, 0.200) -- the game's own colours of icons: lit up, and as usual
local function pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end

local function construct(class, outer)
  local o = StaticConstructObject(find("/Script/UMG." .. class), outer)
  if not alive(o) then error("could not create " .. class, 0) end
  return o
end
-- texts have to be set through the engine, a plain assignment would share memory
local function setText(o, property, s)
  find("/Script/Engine.Default__KismetSystemLibrary"):SetTextPropertyByName(o, FName(property), FText(s))
end
-- a box of a fixed size around a widget of ours
local function wrapped(page, child, size)
  local s = construct("SizeBox", page)
  s.MinDesiredHeight = MARK
  s:SetWidthOverride(size); s:SetHeightOverride(size)
  s:SetContent(child)
  return s
end
local function place(slot, padding, h, v)
  slot:SetPadding(padding); slot:SetHorizontalAlignment(h); slot:SetVerticalAlignment(v)
end

-- our box in one of the game's panels, and its place there; the game's own children come first
local function ours(panel)
  local class = find("/Script/UMG.SizeBox")
  for i = panel:GetChildrenCount() - 1, 0, -1 do
    local c = panel:GetChildAt(i)
    if alive(c) and c:IsA(class) and c.MinDesiredHeight == MARK then return c, i end
  end
end
-- boxes left over from an earlier start of this mod
local function clear(panel)
  local _, i = ours(panel)
  while i do panel:RemoveChildAt(i); _, i = ours(panel) end
end

---------------------------------------------------------------- the bag page

local pc_ -- the player
local P -- the page: its name, our button in it, the lines with a padlock, the game's buttons that we have switched off

local function idOf(item) local id = guid(item[ITEM_ID]); if id ~= NO_ID then return id end end

-- the piece that the right side of the page is about
local function chosen(page)
  if part(page, "VerticalBox_ItemInfo"):GetVisibility() ~= COLLAPSED then return idOf(page.CurrentItemData) end
end
-- the lines on screen; the list has only as many as fit and uses them again while it is scrolled
local function linesOf(page) return part(page, "ListView_Inventory_0").EntryWidgetPool.ActiveWidgets end
-- what a line is made of, layer upon layer; the padlock goes on top
local function layersOf(line) return part(part(part(line, "WBP_Button"), "Slot"), "Parent") end
-- the piece whose line the mouse is on
local function pointed(page)
  local list = linesOf(page)
  for i = 1, #list do
    local line = list[i]
    if alive(line) and part(part(line, "WBP_Button"), "Button"):IsHovered() then return idOf(line.ItemData) end
  end
end

-- What draws is left out after an error until the page is opened again, so that no half finished widgets pile up.
local function draw(what, fn, ...)
  if P.off[what] then return end
  local ok, err = pcall(fn, ...)
  if not ok then P.off[what] = true; once("ERROR %s: %s", what, tostring(err)) end
end

-- the padlock at the end of a line
local function padlock(page, line, on)
  local layers = layersOf(line)
  local box = ours(layers)
  if not box then
    if not on then return end
    local image = construct("Image", page)
    image:SetBrushFromTexture(find(CLOSED), false)
    image:SetColorAndOpacity(LIT)
    box = wrapped(page, image, 22)
    place(layers:AddChildToOverlay(box), pad(0, 0, 11, 0), RIGHT, CENTER)
  end
  box:SetVisibility(on and NO_CLICKS or COLLAPSED)
end

local function drawLines(page, mine)
  if not mine and not P.marked then return end
  local list, marked = linesOf(page), 0
  for i = 1, #list do
    local line = list[i]
    if alive(line) then
      local id = mine and idOf(line.ItemData)
      -- unlocked by hand and in no preset any more: from now on it is like any other
      if id and hand[id] == false and P.known and not presets[id] then hand[id] = nil; save(id) end
      local on, name = id and locked(id) or false, line:GetFullName()
      if P.lines[name] == nil then clear(layersOf(line)); P.lines[name] = false end
      if P.lines[name] ~= on then padlock(page, line, on); P.lines[name] = on end
      if on then marked = marked + 1 end
    end
  end
  P.marked = marked > 0
  if P.marked then once("the list shows padlocks") end
end

-- One of the game's own icon buttons. Whether it is down is looked at in every frame. A click that comes and goes between two
-- looks tears a flag off, an empty widget next to it.
local function listen(b)
  local flag = construct("SizeBox", b.game)
  flag:SetVisibility(COLLAPSED)
  part(b.game, "Button").OnClicked:Add(flag, "RemoveFromParent")
  b.stack:AddChildToOverlay(flag)
  b.full = b.stack:GetChildrenCount()
end
local function clicked(b)
  local button, was, hit = part(b.game, "Button"), b.down, false
  b.down = button:IsPressed()
  if b.full and b.stack:GetChildrenCount() < b.full then
    hit, b.full = true, nil
    try("click", listen, b)
  end
  return hit or was and not b.down and button:IsHovered()
end

local function newButton(page)
  local bar = part(page, "HorizontalBox_ItemIconAndName")
  clear(bar)
  local b = { game = find("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc_, find(BUTTON), pc_) }
  if not alive(b.game) then error("could not create the button", 0) end
  b.game.EnableIcon, b.game.EnableFrame, b.game.AutoHoverAnim, b.game.EnableSound, b.game.TextWithButton = true, true, true, true, false
  setText(b.game, "Text", "")
  b.stack = construct("Overlay", page)
  place(b.stack:AddChildToOverlay(b.game), pad(0, 0, 0, 0), FILL, FILL)
  b.box = wrapped(page, b.stack, 35) -- as large as the game's button for a new name, which is its neighbour
  place(bar:AddChildToHorizontalBox(b.box), pad(8, 0, 0, 0), CENTER, CENTER)
  try("click", listen, b)
  return b
end

local function tip(id)
  if unsaved then return T.notSaved end
  local on, preset = locked(id), presets[id]
  if on then return hand[id] == nil and T.auto:format(hotkey, preset) or T.unlock:format(hotkey) end
  return preset and T.open:format(hotkey, preset) or T.lock:format(hotkey)
end

local function drawButton(page, id)
  local box, b = ours(part(page, "HorizontalBox_ItemIconAndName")), P.button
  if not box then b, P.button = nil, nil end -- none yet, or it was taken out of the page
  if not b then
    if not id then return end
    b = newButton(page)
    P.button = b
  end
  if clicked(b) and id then M.toggle(id) end
  local on, s = id and locked(id), id and tip(id)
  if b.id == id and b.on == on and b.tip == s then return end
  b.id, b.on, b.tip = id, on, s
  b.box:SetVisibility(id and VISIBLE or COLLAPSED)
  if not id then return end
  b.game.Texture = find(on and CLOSED or OPEN)
  setText(b.game, "TooltipTextGCMC", s)
  b.game:Refresh_1()
  part(b.game, "Icon"):SetBrushTintColor({ SpecifiedColor = on and LIT or DIM, ColorUseRule = 0 })
  b.game:ResetCachedTooltip()
end

-- The heart of it: with a locked piece chosen, the game's buttons that would give it away are off. The game makes them anew
-- for each choice, so there is nothing to put back but after unlocking.
local function guard(page, state, id)
  local exit = EXITS[state]
  local shut = (exit or state == LOOKING) and id and locked(id)
  if not shut and not next(P.held) then return end
  local column, held = part(page, "VerticalBox_ItemButtons"), {}
  for i = 0, column:GetChildrenCount() - 1 do
    local c = column:GetChildAt(i)
    local b = alive(c) and c.WBP_Button
    if alive(b) then
      local name = b:GetFullName()
      local h = P.held[name]
      if shut and (h or exit or AWAY[b.Text:ToString()]) then
        h = h or { on = false, text = b.Text:ToString() }
        held[name] = h
        if b:GetIsEnabled() then h.on = true; b:SetEnable(false) end
        if h.says ~= T.button then h.says = T.button; setText(b, "Text", T.button); b:Refresh_1() end
        once("kept from %s: the button is off", exit or "being thrown away")
      elseif h then
        setText(b, "Text", h.text); b:Refresh_1()
        b:SetEnable(h.on)
      end
    end
  end
  P.held = held
end

---------------------------------------------------------------- every frame

local look, pressed = 0, false -- when to look for the player again; the hotkey was pressed since the last frame

-- UE4SS looks at the keyboard itself, so a hotkey also fires while the player writes into a text field, such as the new name of
-- a piece of jewellery. F1 to F12 write nothing and always work.
local TEXT_FIELDS = { "EditableTextBox", "EditableText", "MultiLineEditableTextBox", "MultiLineEditableText" }
local function typing()
  if hotkey:find("^F%d+$") then return false end
  for _, class in ipairs(TEXT_FIELDS) do
    for _, o in ipairs(FindAllOf(class) or {}) do if alive(o) and o:HasKeyboardFocus() then return true end end
  end
  return false
end

local function bag(pc)
  local window = pc.WBP_CharacterWindow
  if not alive(window) or window.InDestroy or window.CharacterWindowField ~= BAG then return end
  local page = window.Page_Inventory
  if alive(page) then return page end
end

function M.tick()
  local now = os.clock()
  if now < look then return end
  if not alive(pc_) then
    pc_ = first("BP_GCMCPlayerController_C")
    if not pc_ then look = now + 1 return end
  end
  local page = bag(pc_)
  if not page then return end
  local name = page:GetFullName()
  if not P or P.name ~= name then -- opened anew; the same one again when the player only had a look at another page
    P = { name = name, lines = {}, held = {}, off = {}, look = 0 }
  end
  if now >= P.look then
    P.look = now + 1
    try("language", language)
    P.known = try("presets", readPresets, pc_)
  end
  local state, kind = page.WindowState, page.CurrentItemType
  local mine = state ~= BUYING and (kind == GEM or kind == JEWELRY)
  local id = mine and chosen(page) or nil
  if pressed and mine and not try("typing", typing) then
    local target = try("pointing", pointed, page) or id
    if target then M.toggle(target) end
  end
  draw("button", drawButton, page, id)
  draw("list", drawLines, page, mine)
  try("exits", guard, page, state, id)
end

function M.state() return { page = P, hand = hand, presets = presets, file = file, key = hotkey } end

---------------------------------------------------------------- start

loadOptions()
local known = load()
RegisterKeyBind(Key[hotkey], function() ExecuteInGameThread(function() pressed = true end) end)
RegisterLoadMapPreHook(function() pc_, P, presets = nil, nil, {} end) -- everything from the old level is gone
local failures = 0
LoopInGameThreadWithDelay(1, function()
  if failures >= 3 then return end
  local ok, err = pcall(M.tick)
  pressed = false
  if ok then return end
  failures = failures + 1
  log("ERROR %s", tostring(err))
  P, look = nil, os.clock() + 5
  if failures >= 3 then log("off after 3 errors until the next start of the game; nothing is locked now, the file keeps what you locked") end
end)
dofile(ROOT .. "Scripts/workshop.lua")("JewelryLock", log) -- a small thing that all of our mods do, see there
log("ready, key %s, %d pieces set by hand, file: %s", hotkey, known, file or PLACES[1])
return M
