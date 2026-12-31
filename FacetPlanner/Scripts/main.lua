-- FacetPlanner for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- On the storage page opened from the faceting table: ranks your ores by what the cut gem will bring in,
-- using only cuts you own and, if one is chosen, only what a request accepts.
--   list on the right   best ores first; point at a row to find the ore, click it to keep the ore marked,
--                       double click it to start faceting; arrows: request (top), page (bottom)
--   on the ores         the price, and the rank of those on the current list page; ores that do not fit are dimmed
--   the ore's window    what each of your cuts would bring in
--   picking an ore      starts with its best cut already chosen
--   F8                  show / hide            Ctrl+F8   next request            (another key: key_prices in options.txt)
-- Prices are the game's own estimate for a 100 point cut, plus your sale bonus. Nothing in the save changes. If another mod has
-- changed that estimate to the score you can expect, they are for that one, and the list says so. The line at the bottom of the
-- list leaves the bonus out, as the game does at the faceting table and at the jewellery bench.
-- An ore that brings in more as it is than with its best cut is red, with an arrow down, and the list has both prices.
-- What takes long is worked out by the game's background threads and kept, see "what a cut leaves of an ore".
-- The words are in texts.lua and follow the game's language.

local CONFIG = {
  Rows = 10,         -- ores per list page
  WindowCuts = 5,    -- cuts listed in the ore's window
  Preselect = true,  -- choose the best cut for you when you pick an ore
  FrameMs = 5,       -- time per frame for working out prices; one step is always done
  AtOnce = 80, Ores = 8, -- the background gets cuts of the next ore while it has fewer than this, and never of more ores at a time
  Width = 196, Top = 140, -- the list: it sits in the empty right margin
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
  local copy = library and io.open(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/FacetPlanner/Scripts/main.lua", "r")
  if copy then
    copy:close()
    print("[FacetPlanner] the copy in the game folder is used, the one from the Workshop stays off\n")
    return
  end
end
local TEXTS = dofile(ROOT .. "Scripts/texts.lua")
local T, spoken = TEXTS.en, nil -- the words in use, and the game language they are for
local M = { CONFIG = CONFIG, texts = TEXTS }

local ORE = "Voxel World Ctl" -- the table's current ore, also the ore an ore window belongs to
local WINDOW = "WBP Storage Click Ore" -- the window the storage shows for the ore under the cursor
local GEM_ITEM, CUT_ITEM = 3, 9 -- EItemType
local REQUEST_GEM, REQUEST_JEWELRY = 1, 2
local CUT_CONDITIONS = { [9] = true, [16] = true, [25] = true, [26] = true } -- exact cut (gem, main stone), tier, shape
local AT_LEAST = { [2] = true, [4] = true, [5] = true, [11] = true, [12] = true, [18] = true, [19] = true, [21] = true, [22] = true,
  [24] = true, [25] = true, [28] = true, [29] = true } -- conditions that name the lowest accepted value
local ITEM_ARRAY = "ItemDatas_3_28F8F1D544E3D5116DBFFAA42FE6A953"
local ITEM_ASSET = "Data_17_B034672D4F65A1A6CEF7DFB95097F2B0"
local ORE_CLASS = "/Game/AGCMC/OreAndGem/BP_VoxelWorldCtl.BP_VoxelWorldCtl_C"
local MINERALS = "/Game/AGCMC/OreAndGem/DT_MineralMaterial.DT_MineralMaterial"
local LIBRARY = "/Game/AGCMC/Misc/FunctionLibraryGCMC.Default__FunctionLibraryGCMC_C"
local WORDS = "/Script/GCMC.Default__RequestConditionLibrary"
local FRAME = "/Game/AGCMC/UIMisc/WBPs/WBP_GCMCBorder.WBP_GCMCBorder_C"
local FONTS = "/Game/AGCMC/UIMisc/Fonts/SourceHanSerifSC-"

-- UE4SS takes only UTF-8 here and stops with an error at anything else, such as a path with a Chinese user name in it
local function log(fmt, ...)
  local s = "[FacetPlanner] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?")))
end

-- The hotkey: any name from UE4SS's table Key, kept in options.txt next to this mod. The Mods Manager reads this line and
-- options.txt too, keep the form of both.
local KEYS = { key_prices = "F8" }
local KEY_NOTE = "# 快捷键，改好后重启游戏。The hotkey, restart the game after a change: F1 - F12, A - Z, NUM_ONE, HOME ..."
local hotkey = KEYS.key_prices -- the one in use
M.bonus = true -- the prices have your sale bonus in them: the switch below the list, sale_bonus in options.txt
local loadOptions
do
  local BONUS_NOTE = "# 价格含售价加成：1 含，0 不含。The prices with your sale bonus: 1 with it, 0 without it"
  local function read()
    local lines, f = {}, io.open(ROOT .. "options.txt", "r")
    if f then
      for line in f:lines() do lines[#lines + 1] = line end
      f:close()
    end
    return lines
  end
  local function write(lines)
    local f = io.open(ROOT .. "options.txt", "w")
    if not f then log("could not save the options") return end
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
  end
  -- what a line says about a setting; some editors put a mark in front of the first line
  local function value(line, name) return line:gsub("^\239\187\191", ""):match("^%s*" .. name .. "%s*=%s*([%w_]*)") end

  function loadOptions()
    local lines, name = read(), nil
    for _, line in ipairs(lines) do
      name = value(line, "key_prices") or name
      local bonus = value(line, "sale_bonus")
      if bonus then M.bonus = bonus ~= "0" end
    end
    if not name then -- the first start: put the setting there, so that the player finds it
      lines[#lines + 1] = KEY_NOTE; lines[#lines + 1] = "key_prices=" .. hotkey
      write(lines)
    elseif Key[name:upper()] then hotkey = name:upper()
    else log("options.txt: there is no key called \"%s\", using %s", name, hotkey) end
  end

  function M.saveBonus()
    local lines, new, there = read(), "sale_bonus=" .. (M.bonus and 1 or 0), false
    for i, line in ipairs(lines) do if value(line, "sale_bonus") then lines[i], there = new, true end end
    if not there then lines[#lines + 1] = BONUS_NOTE; lines[#lines + 1] = new end
    write(lines)
  end
end

-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function find(path) local o = StaticFindObject(path); if alive(o) then return o end error("not loaded: " .. path, 0) end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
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
local function without(s, word)
  local a, b = s:find(word, 1, true)
  return a and s:sub(1, a - 1) .. s:sub(b + 1) or s
end
-- a Russian word that has lost the one in front of it begins with a capital letter, also behind an opening quotation mark
local function capital(s)
  for at, c in utf8.codes(s) do
    local big = c >= 0x430 and c <= 0x44F and c - 0x20 or c == 0x451 and 0x401
    if big then return s:sub(1, at - 1) .. utf8.char(big) .. s:sub(at + 2) end
    if c ~= 0xAB then break end
  end
  return s
end
local function money(n)
  local s = tostring(math.floor(n + 0.5)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""):gsub(",", T.thousands))
end
-- the name of a cut without the words that say no more than "cut", and the short form of that for the list
local function plain(name)
  for _, s in ipairs(T.dropCut) do name = without(name, s) end
  return capital(name)
end
local function brief(name)
  name = plain(name)
  for long, short in pairs(T.shortCut) do name = name:gsub(long, short) end
  return name
end
-- width of a text in the game's font, counted in Chinese characters (rounded up a little)
local WIDE = {}
for w, letters in pairs({ [0.25] = " '", [0.35] = "!|j(),-./:;[\\]il·", [0.45] = '"IJft{}1?`r', [0.5] = "гз", [0.55] = "*sz$_acevxyсэ",
  [0.6] = "#+<=>023456789SZ^gkoq~авеётухья«»", [0.65] = "бдклочГЗ", [0.7] = "EFLPTbdhnpuBCVXYпрцъБВЕЁРСТУЬЭ", [0.75] = "ийнАКХЯ",
  [0.8] = "AGKOQR&DNUДЛОЧ", [0.85] = "HwмфыФЪ", [0.9] = "жюИЙНПЦ", [1] = "%@MmшщМ", [1.05] = "ЖЫ", [1.1] = "W", [1.15] = "Ю", [1.2] = "ШЩ" }) do
  for _, c in utf8.codes(letters) do WIDE[c] = w end
end
local function width(s)
  local w = 0
  for _, c in utf8.codes(s) do w = w + (WIDE[c] or c >= 0x2000 and 1 or 0.6) end
  return w
end
-- what fits into one line of the list in letters of this size, next to things that take up so much
local function lineRoom(size, taken) return (CONFIG.Width + T.wider - 12 - taken) / (size * 4 / 3) end
-- items side by side in lines of that width; a line ends between two items, or inside a long one after a comma. The game
-- writes "、" between two minerals, in English too, but a comma in Russian and Korean.
local function wrap(items, room)
  local out, used = "", 0
  local function add(s, mark, tail) -- mark: what goes between two things, tail: what is left of it at the end of a line
    if used > 0 and used + width(mark) + width(s) > room then out, used = out .. tail .. "\n", 0
    elseif used > 0 then out, used = out .. mark, used + width(mark) end
    out, used = out .. s, used + width(s)
  end
  for _, s in ipairs(items) do
    s = s:gsub(T.comma, "、")
    local whole = s:gsub("、", T.comma)
    if width(whole) <= room then add(whole, " · ", "") else
      local mark, tail = " · ", ""
      for piece in (s .. "、"):gmatch("(.-)、") do add(piece, mark, tail); mark, tail = T.comma, (T.comma:gsub("%s+$", "")) end
    end
  end
  return out
end

-- the words at the bottom of the list; a key with a long name has no room there and is left out
local function withKey(s)
  s = s:format(hotkey)
  return width(s) <= lineRoom(9, 0) and s or s:match("^(.-) · ") or s
end

-- the name of a request, between the two arrows; if it is too long there, what follows the colon goes below
local function heading(s)
  if width(s) <= lineRoom(T.nameSize, 44) then return s end
  for _, colon in ipairs({ ":", "：" }) do s = s:gsub(colon .. "%s*", colon .. "\n", 1) end
  return s
end

---------------------------------------------------------------- game data

local function ownedCuts()
  local cuts, s = {}, first("BP_CharacterSubsystem_C")
  if not s then return cuts end
  s.Items:ForEach(function(k, v)
    if k:get() ~= CUT_ITEM then return end
    local list = v:get()[ITEM_ARRAY]
    for i = 1, #list do
      local m = list[i][ITEM_ASSET]
      if alive(m) and m:GetClass():GetFName():ToString() == "BPPDA_Item_FacetMethod_C" then
        local cut = { asset = m, key = (m:GetFName():ToString():gsub("^FacetMethod_", "")), mesh = m.FacetReferenceMesh, inBox = m.Obsolete_VolumeRatioInBound,
          name = m.Name:ToString(), tier = m.Tier, shape = "", bonus = 0 }
        m.DefaultDetails:ForEach(function(a, b)
          local k = a:get():ToString()
          if k == "FacetShape" then cut.shape = b:get():ToString() elseif k == "SellPriceAddendFactor" then cut.bonus = tonumber(b:get():ToString()) or 0 end
        end)
        cut.short = brief(cut.name)
        if not T.wholeCut then cut.name = plain(cut.name) end
        cuts[#cuts + 1] = cut
      end
    end
  end)
  return cuts
end

-- every ore in this room: as the game lists them, one of that list, and all by id
local function placed(st)
  local out = {}
  st:GetPlacedOreActors(find(ORE_CLASS), out, false)
  return out.OutActors or out
end
local function listed(list, k)
  local ore = list[k]
  if type(ore) == "userdata" and ore.get then ore = ore:get() end
  if alive(ore) then return ore end
end
local function actors(st)
  local list, ores = placed(st), {}
  for k = 1, #list do
    local ore = listed(list, k)
    if ore then ores[guid(ore.Guid)] = ore end
  end
  return ores
end

local function describe(t, ore)
  local name, index, mineral, quality = {}, {}, {}, {}
  ore:GetMajorMineral(name, index, mineral)
  ore:GetMajorMaterialDominantMineralQuality(quality)
  local lib, q = find(LIBRARY), quality.MineralQuality
  local label = mineral.MineralName and mineral.MineralName:ToString() or name.MineralName:ToString()
  local grade = lib:GetText_MineralQuality(q, t):ToString()
  local c = lib:GetMineralQualityColor(q, t)
  c = c.SpecifiedColor or c
  return { mineral = index.MineralIndex, quality = q, name = T.withQuality and grade ~= "" and grade .. " " .. label or label,
    color = { R = c.R, G = c.G, B = c.B, A = 1 }, value = {} }
end

-- runs fn while the table holds these things instead of its own, which it gets back at once; false: nothing
local function with(t, things, fn)
  local own = {}
  for k in pairs(things) do local o = t[k]; own[k] = alive(o) and o end
  local function place(what) for k, o in pairs(what) do if o then t[k] = o else t[k] = nil end end end
  local ok, res = pcall(function() place(things); return fn() end)
  place(own)
  if not ok then error(res, 0) end
  return res
end

-- the game's sort estimate for one cut of an ore; things: what the table needs for that, at least the ore
local function estimate(t, things, cut)
  return with(t, things, function()
    local power, price, valid, weight = {}, {}, {}, 0
    t:ComputeFacetSortEstimate(cut.asset, power, price, valid)
    if valid.Valid and alive(t.EstimateStone) then weight = t:GetEstimateWeight(cut.asset, t.EstimateStone) end
    return { price = valid.Valid and price.Price or 0, weight = weight }
  end)
end

-- what you are really paid per point of estimate: selling, or handing in for a request
local function saleFactor(t, request)
  local final, a, b = {}, {}, {}
  find(LIBRARY):GetFinalPrice({}, GEM_ITEM, false, 1000.0, false, request, false, t, final, a, b)
  return final.FinalPrice1 / 1000
end

-- Another mod can change the game's estimate: with this setting of its own on, a price is for the score that you can expect with your
-- bonuses instead of 100, and it is in the answer of GetVoxelWorldGemSellPriceAndPower already.
function M.expected()
  local lib, name = find("/Script/AutoSettings.Default__ConsoleUtils"), FName("LapidaryAssist.DynamicPrice")
  return lib:IsCVarRegistered(name) and lib:GetBoolCVar(name)
end

-- the game's own check behind its "compare with request" page: 1 met, 0 not met, -1 not about the gem
local function conditions(q, t, request, gem)
  local p, was = q.ProductionPreview, q.bProductionReference
  if was then return nil end -- that page is open right now, leave it alone
  local old = { Type = p.Type, MineralIndex = p.MineralIndex, NetWeight = p.NetWeight, Quality = p.Quality, FacetTier = p.FacetTier }
  local shape, facet, result = p.FacetShape:ToString(), p.Facet, {}
  local hadFacet = alive(facet)
  local ok, err = pcall(function()
    p.Type = REQUEST_GEM
    p.MineralIndex, p.NetWeight, p.Quality = gem.mineral, gem.weight, gem.quality
    p.FacetTier, p.FacetShape, p.Facet = gem.cut.tier, gem.cut.shape, gem.cut.asset
    q.bProductionReference = true
    local minerals, lib = find(MINERALS), find(LIBRARY)
    for k = 1, #request.Conditions do
      local c, kind = request.Conditions[k], {}
      lib:GetRequestMineralTypeAsset(c.MineralType, t, kind)
      result[k] = { type = c.ConditionType, met = q:EvaluateProductionCondition(c, minerals, alive(kind.Material) and kind.Material or nil) }
    end
  end)
  q.bProductionReference = false
  for k, v in pairs(old) do p[k] = v end
  p.FacetShape = shape
  if hadFacet then p.Facet = facet else p.Facet = nil end
  if not ok then error(err, 0) end
  return result
end

function M.requestById(q, id)
  local quests = q.Quests
  for i = 1, #quests do
    local r = quests[i].CustomerRequest
    if guid(r.RequestGUID) == id then return r end
  end
end

-- one requirement in the words of the quest panel: "切法形状 方形类", "净重 ≥ 1.5 g"
local function wish(t, c, kind)
  local lib, k = find(WORDS), c.ConditionType
  local label = lib:RequestConditionLabelForValue(c, FText(""), kind):ToString()
  for _, s in ipairs(T.drop) do label = without(label, s) end
  label = capital(label)
  local value = lib:RequestConditionValueText(c, find(MINERALS), FText("")):ToString()
  if value == "" then
    if k == 9 or k == 16 then
      local cut = find("/Script/Engine.Default__KismetSystemLibrary"):Conv_SoftObjectReferenceToObject(c.DataAssetValue)
      local name = alive(cut) and cut.Name:ToString()
      label, value = T.cut, name and (T.wholeCut and name or plain(name)) or T.someCut
    elseif k == 11 or k == 18 or k == 21 then label, value = T.weight, lib:FormatRequestNetWeight(c.FloatValue, 1.0):ToString()
    elseif k == 12 or k == 19 or k == 22 then label, value = T.quality, find(LIBRARY):GetText_MineralQuality(c.QualityValue, t):ToString()
    elseif k == 25 then label, value = T.grade, tostring(c.QualityValue)
    else return end
  end
  return label .. (AT_LEAST[k] and " ≥ " or T.is) .. value
end

-- accepted requests that say something about the gem, those with a cut requirement first
local function gemRequests(q, t, cuts)
  local list, quests = {}, q.Quests
  if #cuts == 0 then return list end
  for i = 1, #quests do
    local r = quests[i].CustomerRequest
    if (r.RequestType == REQUEST_GEM or r.RequestType == REQUEST_JEWELRY) and #r.Conditions > 0 then
      local e = { id = guid(r.RequestGUID), type = r.RequestType, factor = r.PriceFactor, order = i }
      local onCut, onStone, unchecked = {}, {}, 0
      for k, c in ipairs(conditions(q, t, r, { mineral = 1, weight = 1.0, quality = 1, cut = cuts[1] }) or {}) do
        if c.met ~= -1 then
          local into = CUT_CONDITIONS[c.type] and onCut or onStone
          e.about, into[#into + 1] = true, wish(t, r.Conditions[k], e.type)
        else unchecked = unchecked + 1 end
      end
      if e.about then
        local name = {}
        find(LIBRARY):GetCustomerRequestName(r, t, name)
        e.name = name.Result and without(name.Result:ToString(), T.dropTitle) or T.commission
        if e.type == REQUEST_JEWELRY then table.insert(onStone, 1, T.mainStone) end
        if e.type == REQUEST_GEM and unchecked > 0 then onStone[#onStone + 1] = T.unchecked:format(unchecked) end
        e.cut, e.stone = wrap(onCut, lineRoom(11, 8)), wrap(onStone, lineRoom(10, 8))
        list[#list + 1] = e
      end
    end
  end
  table.sort(list, function(a, b) if (a.cut ~= "") ~= (b.cut ~= "") then return a.cut ~= "" end return a.order < b.order end)
  return list
end

-- What of the gem a condition is about, by its type. The answer is the same for all gems that are alike in that, so the game is
-- asked once for each. The other types up to 30 are not about the gem; one that the game gets later may be about anything.
local ABOUT, TYPES = {}, 30
for what, types in pairs({ cut = { 9, 16 }, tier = { 25 }, shape = { 26 }, weight = { 11, 18, 21 }, quality = { 12, 19, 22 }, mineral = { 10, 17, 20, 23, 24, 27 } }) do
  for _, k in ipairs(types) do ABOUT[k] = what end
end
local function fact(what, e, i, cut)
  if what == "cut" then return i elseif what == "tier" or what == "shape" then return cut[what]
  elseif what == "all" then return table.concat({ e.mineral, e.quality, e.value[i].weight, i }, " ") end
  return what and e[what] or 0
end

-- how many conditions of a request the gem of ore e with cut i does not meet, nil if nobody can say; answers: what the game has
-- said before; list: gets the types of all of them, without it the first one is enough
local function missing(q, t, answers, request, e, i, cut, list)
  local a, weight, n = answers[request.id], e.value[i].weight, 0
  for k = 1, a and #a or 0 do
    local c, met = a[k], nil
    if c.what ~= "weight" then met = c.said[fact(c.what, e, i, cut)]
    elseif weight >= c.enough then met = 1 elseif weight <= c.short then met = 0 end
    if not met then a = nil break end
    if met == 0 then
      n = n + 1
      if not list then return n end
      list[n] = c.type
    end
  end
  if a then return n end
  local r = M.requestById(q, request.id)
  local res = r and conditions(q, t, r, { mineral = e.mineral, weight = weight, quality = e.quality, cut = cut })
  if not res then return nil end
  a, n = answers[request.id] or {}, 0
  answers[request.id] = a
  for k, c in ipairs(res) do
    a[k] = a[k] or { type = c.type, what = c.type > TYPES and "all" or ABOUT[c.type], said = {}, enough = math.huge, short = -math.huge }
    if a[k].what ~= "weight" then a[k].said[fact(a[k].what, e, i, cut)] = c.met
    elseif c.met == 0 then a[k].short = math.max(a[k].short, weight)
    else a[k].enough = math.min(a[k].enough, weight) end
    if c.met == 0 then n = n + 1; if list then list[n] = c.type end end
  end
  return n
end

---------------------------------------------------------------- ranking (no game calls)

-- the cuts that bring in something, the best paying one first
local function order(e)
  local v = e.value
  e.order = {}
  for i, x in pairs(v) do if x.price > 0 then e.order[#e.order + 1] = i end end
  table.sort(e.order, function(a, b)
    if v[a].price ~= v[b].price then return v[a].price > v[b].price end
    if v[a].weight ~= v[b].weight then return v[a].weight > v[b].weight end
    return a < b
  end)
  return e
end

-- one row per ore with its best paying cut among those that ok(entry, i) allows, best first; raw: what the ore brings in as it is
local function rank(entries, cuts, ok)
  local rows = {}
  for id, e in pairs(entries) do
    for _, i in ipairs(e.order) do
      if not ok or ok(e, i) then
        rows[#rows + 1] = { id = id, name = e.name, color = e.color, i = i, cut = cuts[i].short, price = e.value[i].price, weight = e.value[i].weight, raw = e.all and e.raw }
        break
      end
    end
  end
  table.sort(rows, function(a, b)
    if a.price ~= b.price then return a.price > b.price end
    if a.weight ~= b.weight then return a.weight > b.weight end
    return a.id < b.id
  end)
  return rows
end

-- the same but for the last digits, which change when an ore is put somewhere else
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-6) * math.max(math.abs(a), math.abs(b)) end

-- the first n cuts bring in what they did before
local function same(old, new, n)
  for i = 1, n do
    local a, b = old and old.value[i], new.value[i]
    if not a or not near(a.price, b.price) or not near(a.weight, b.weight) then return false end
  end
  return true
end

---------------------------------------------------------------- widgets

local function rgba(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local WHITE, GOLD, GREY, RED = rgba(0.86, 0.82, 0.74), rgba(1, 0.70, 0.24), rgba(0.50, 0.47, 0.42), rgba(0.85, 0.20, 0.13)
local DARK, BRASS, CLEAR, GLOW = rgba(0.010, 0.008, 0.007, 0.90), rgba(0.30, 0.23, 0.13, 0.95), rgba(0, 0, 0, 0), rgba(1, 0.70, 0.30, 0.12)
local VISIBLE, COLLAPSED, NO_CLICKS, NO_CLICKS_SELF = 0, 1, 3, 4 -- ESlateVisibility
local FILL, CENTER, RIGHT = 0, 2, 3 -- alignment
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

local function text(outer, size, color, weight, s)
  local tb = construct("TextBlock", outer)
  local name = "SourceHanSerifSC-" .. (weight or "SemiBold") .. "_Font"
  local font = StaticFindObject(FONTS .. (weight or "SemiBold") .. "_Font." .. name)
  if alive(font) then tb.Font.FontObject = font; tb.Font.TypefaceFontName = FName("None") end
  tb.Font.Size = size
  tb:SetColorAndOpacity({ SpecifiedColor = color, ColorUseRule = 0 })
  if s then tb:SetText(FText(s)) end
  return tb
end

-- add child to a box, button or border; o: pad, h and v (alignment), fill (take the remaining width)
local function put(parent, child, o)
  local class, slot = parent:GetClass():GetFName():ToString(), nil
  if class == "HorizontalBox" then slot = parent:AddChildToHorizontalBox(child)
  elseif class == "VerticalBox" then slot = parent:AddChildToVerticalBox(child)
  else slot = parent:SetContent(child) end
  if not alive(slot) then error("could not fill " .. class, 0) end
  if o then
    if o.pad then slot:SetPadding(o.pad) end
    if o.h then slot:SetHorizontalAlignment(o.h) end
    if o.v then slot:SetVerticalAlignment(o.v) end
    if o.fill then slot:SetSize({ Value = 1, SizeRule = 1 }) end
  end
  return slot
end

local function sized(outer, width, height, child, o)
  local s = construct("SizeBox", outer)
  if width then s:SetWidthOverride(width) end
  if height then s:SetHeightOverride(height) end
  put(s, child, o)
  return s
end

-- If this mod stops while the page is open, nobody takes its layers off the screen any more. So the game does it by itself ten
-- seconds after the last call of this, and while the mod is running it is called four times a second.
local TIMER = { 10.0, false, false, 0.0, 0.0 } -- seconds, repeat, once per frame (older engines do not have it), delay, spread
local timer -- nil: not tried yet, false: the game does not take it
local function expire(host)
  if not host or timer == false then return end
  local function start()
    local lib = find("/Script/Engine.Default__KismetSystemLibrary")
    lib:K2_SetTimer(host, "RemoveFromParent", table.unpack(TIMER))
    return timer or lib:K2_IsTimerActive(host, "RemoveFromParent")
  end
  local ok, on = pcall(start)
  if not ok and timer == nil then table.remove(TIMER, 3); ok, on = pcall(start) end
  if timer == nil then log("safety timer: %s", on == true and "on" or tostring(on)) end
  timer = ok and on == true
end

-- an empty full screen layer: one of the game's small widgets with its contents swapped for a canvas
local function layer(pc, order, visibility)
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

-- layers of an earlier run of this mod: a reload with the page open leaves them on the screen until the game is closed
local swept
local function sweep()
  local n = 0
  swept = true
  for _, w in ipairs(FindAllOf("WBP_GCMCBorder_C") or {}) do
    local tree = alive(w) and w.WidgetTree
    local root = alive(tree) and tree.RootWidget
    if alive(root) and root:GetClass():GetFName():ToString() == "CanvasPanel" and w:IsInViewport() then w:RemoveFromParent(); n = n + 1 end
  end
  if n > 0 then log("removed %d layers of an earlier run", n) end
end

---------------------------------------------------------------- the open page

local table_, pc_, nextLook = nil, nil, 0
local S -- everything about the open page
local choice, hidden, broken -- chosen request id or "any"; hidden with the hotkey; stopped after an error
local undo -- the cut the table remembered before the page opened, put back if you leave without an ore
local cache = {} -- finished prices by ore, kept while the game runs so that the page opens with them

-- only touch a widget when something changed
local function set(tb, s) if S.shown[tb] ~= s then S.shown[tb] = s; tb:SetText(FText(s)) end end
local function tint(tb, c) if S.tints[tb] ~= c then S.tints[tb] = c; tb:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end end
local function show(w, on, how) how = on and (how or NO_CLICKS) or COLLAPSED; if S.seen[w] ~= how then S.seen[w] = how; w:SetVisibility(how) end end

---------------------------------------------------------------- mouse actions

function M.nextRequest(step)
  if not S or not S.mode or #S.modes < 2 then return end
  choice = S.modes[(S.modeAt - 1 + step) % #S.modes + 1].id
  S.page, S.pinned, S.dirty = 1, nil, true
end

function M.turnPage(step)
  if not S or not S.rows then return end
  local pages = math.max(1, math.ceil(#S.rows / CONFIG.Rows))
  S.page, S.dirty = (S.page - 1 + step) % pages + 1, true
end

-- with your sale bonus or without it
function M.switchBonus()
  if not S then return end
  M.bonus, S.dirty = not M.bonus, true
  M.saveBonus()
end

-- one click on a row keeps its ore marked, a second one right after it starts faceting
function M.choose(id)
  local now = os.clock()
  if S.clicked == id and now - S.clickedAt < 0.45 then S.start, S.clicked = id, nil return end
  S.clicked, S.clickedAt = id, now
  if S.pinned == id then S.pinned = nil else S.pinned = id end
end

-- A click can come and go between two looks. So every button throws a small empty widget of its own out of a box where all of them
-- are: one look at that box is enough for all buttons, and no click is missed. The button gets a new widget for the next click,
-- the game may have thrown the old one away already.
local deaf = false -- the buttons cannot tell about clicks, so they are looked at in every frame
local function listen(ui, b)
  local flag = construct("SizeBox", ui.flags)
  b.w.OnClicked:Add(flag, "RemoveFromParent")
  put(ui.flags, flag)
  b.flag = flag:GetAddress()
end

-- the buttons that were clicked since the last frame
local function clicks(ui)
  local hit = {}
  if deaf then
    local over = ui.back:IsHovered()
    for _, b in ipairs(ui.buttons) do
      local was = b.down
      b.down = over and b.w:IsPressed()
      if was and over and not b.down and b.w:IsHovered() then hit[#hit + 1] = b end
    end
    return hit
  end
  local n, there = ui.flags:GetChildrenCount(), {}
  if n == #ui.buttons then return hit end
  for i = 0, n - 1 do there[ui.flags:GetChildAt(i):GetAddress()] = true end
  for _, b in ipairs(ui.buttons) do if not there[b.flag] then hit[#hit + 1] = b; listen(ui, b) end end
  return hit
end

local function point()
  S.onList, S.hover, S.onBonus = S.ui.back:IsHovered(), nil, false
  if not S.onList then return end
  for _, row in ipairs(S.ui.rows) do if row.id and row.w:IsHovered() then S.hover = row.id end end
  S.onBonus = not S.hover and S.ui.bonus.w:IsHovered()
end

---------------------------------------------------------------- the list

local function arrow(outer, sign, run)
  local b = button(outer)
  put(b, sized(b, 22, 22, text(b, 15, GOLD, nil, sign), { h = CENTER, v = CENTER }), { pad = pad(0, 0, 0, 0), h = FILL, v = FILL })
  return { w = b, run = run }
end

-- quality colour | rank | name over cut | price over the sale price. Where cuts have long names (T.cutBelow), the two prices
-- do not share a column: without a sale price the cut has its line to itself.
local function listRow(outer)
  local b = button(outer)
  local glow, line, all = box(b, GLOW, nil, 0, 2), construct("HorizontalBox", b), construct("Overlay", b)
  local kind = T.cutBelow and "HorizontalBox" or "VerticalBox"
  local one, two = construct(kind, line), construct(kind, line) -- lines, or else columns
  local row = { w = b, run = function(r) M.choose(r.id) end, glow = glow, strip = box(line, rgba(1, 1, 1)), rank = text(line, 12, GREY),
    name = text(line, T.nameSize, WHITE), cut = text(line, 10, GREY, "Medium"), price = text(line, T.cutBelow and T.nameSize or 13, WHITE), extra = text(line, 10, GREY, "Medium") }
  for _, tb in ipairs({ row.name, row.cut }) do tb:SetTextOverflowPolicy(1); tb:SetClipping(1) end -- too long: "...", but only if it is clipped
  row.rank:SetJustification(1)
  put(line, sized(line, 3, nil, row.strip), { v = FILL, pad = pad(0, 3, 0, 3) })
  put(line, sized(line, 24, nil, row.rank, { h = FILL, v = CENTER }), { v = CENTER })
  local rest, gap = { fill = true, v = CENTER }, { v = CENTER, pad = pad(4, 0, 4, 0) }
  if T.cutBelow then
    local both = construct("VerticalBox", line)
    put(one, row.name, rest); put(one, row.price, gap)
    put(two, row.cut, rest); put(two, row.extra, gap)
    put(both, one); put(both, two)
    put(line, both, rest)
  else
    put(one, row.name); put(one, row.cut)
    put(two, row.price, { h = RIGHT }); put(two, row.extra, { h = RIGHT })
    put(line, one, rest); put(line, two, gap)
  end
  for _, w in ipairs({ glow, line }) do
    local slot = all:AddChildToOverlay(w)
    slot:SetHorizontalAlignment(FILL); slot:SetVerticalAlignment(FILL)
  end
  put(b, all, { pad = pad(0, 0, 0, 0), h = FILL, v = FILL })
  put(outer, b, { pad = pad(0, 1, 0, 1) })
  return row
end

local function buildList(pc)
  local host, canvas = layer(pc, 0, NO_CLICKS_SELF)
  local back = button(canvas, DARK, BRASS) -- a button, so that clicks on the list never reach the storage behind it
  local col = construct("VerticalBox", back)
  local head, foot = construct("HorizontalBox", col), construct("HorizontalBox", col)
  local ui = { host = host, back = back, rows = {}, title = text(head, T.nameSize, GOLD), cut = text(col, 11, WHITE), note = text(col, 10, GREY, "Medium"), pages = text(foot, 10, WHITE, "Medium"), foot = text(col, 9, GREY, "Medium"),
    prev = arrow(head, "‹", function() M.nextRequest(-1) end), next = arrow(head, "›", function() M.nextRequest(1) end),
    up = arrow(foot, "‹", function() M.turnPage(-1) end), down = arrow(foot, "›", function() M.turnPage(1) end),
    bonus = { w = button(col, nil, BRASS), run = function() M.switchBonus() end } }
  ui.bonus.text = text(ui.bonus.w, 10, WHITE, "Medium")
  put(ui.bonus.w, ui.bonus.text, { pad = pad(4, 0, 4, 1), h = CENTER, v = CENTER })
  for _, tb in ipairs({ ui.title, ui.cut, ui.note }) do tb:SetAutoWrapText(true) end
  for _, tb in ipairs({ ui.title, ui.cut, ui.note, ui.pages, ui.foot }) do tb:SetJustification(1) end
  put(head, ui.prev.w, { v = CENTER }); put(head, ui.title, { fill = true, v = CENTER }); put(head, ui.next.w, { v = CENTER })
  put(foot, ui.up.w, { v = CENTER }); put(foot, ui.pages, { fill = true, v = CENTER }); put(foot, ui.down.w, { v = CENTER })
  put(col, head); put(col, ui.cut, { pad = pad(4, 0, 4, 0) }); put(col, ui.note, { pad = pad(4, 0, 4, 3) })
  for i = 1, CONFIG.Rows do ui.rows[i] = listRow(col) end
  put(col, foot, { pad = pad(0, 2, 0, 0) }); put(col, ui.bonus.w, { pad = pad(22, 2, 22, 3) }); put(col, ui.foot)
  put(back, col, { pad = pad(5, 4, 5, 5), h = FILL, v = FILL })
  ui.buttons = { ui.prev, ui.next, ui.up, ui.down, ui.bonus, table.unpack(ui.rows) }
  ui.flags = construct("VerticalBox", col) -- see listen
  ui.flags:SetVisibility(COLLAPSED)
  put(col, ui.flags)
  local ok, err = pcall(function() for _, b in ipairs(ui.buttons) do listen(ui, b) end end)
  if not ok and not deaf then deaf = true; log("very short clicks may be missed: %s", tostring(err)) end
  local wide = CONFIG.Width + T.wider
  local slot = canvas:AddChildToCanvas(sized(canvas, wide, nil, back))
  slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
  slot:SetAlignment({ X = 1, Y = 0 })
  slot:SetPosition({ X = -4, Y = CONFIG.Top })
  slot:SetAutoSize(true)
  local lib = find("/Script/UMG.Default__WidgetLayoutLibrary")
  ui.left = lib:GetViewportSize(pc).X / lib:GetViewportScale(pc) - wide -- its left edge
  return ui
end

-- What a gem of this price brings in: handed in for the request, or sold. Without the bonus it is the number that the game has for the
-- gem at the faceting table and at the jewellery bench. There it matters what the side stones are worth compared to the main stone:
-- if all of them together go beyond half of it, the piece brings in less than its stones.
local function pay(price, sold)
  local m = S.mode
  if m.type == REQUEST_GEM and not sold then return price * m.factor * (M.bonus and S.deliver or 1) end
  return price * (M.bonus and S.sell or 1)
end

-- What an ore brings in as it is, if that is more than the best cut does, which has this price. What you are paid in the end counts, so
-- this is always with the bonus: ores and gems can have different ones.
function M.lost(raw, price)
  if raw and S.talent and S.mode.id == "any" and raw > math.floor(price * S.sell + 0.5) then return raw end
end
-- that price next to the one of the cut. Without the bonus the two may not fit together, so there it is only an arrow: more
local function uncutPrice(raw) return M.bonus and money(raw) or "↑" end

local function rowsFor(t, m)
  if S.ranked[m.id] then return S.ranked[m.id] end
  local q = m.id ~= "any" and alive(S.quests) and S.quests
  local rows = m.id == "any" and rank(S.entries, S.cuts)
    or q and rank(S.entries, S.cuts, function(e, i) return missing(q, t, S.answers, m, e, i, S.cuts[i]) == 0 end) or {}
  S.ranked[m.id] = rows
  return rows
end

-- the chosen request; by default the first one that something in here fits, else no request
local function decide(t)
  for i, m in ipairs(S.modes) do if m.id == choice then return m, i end end
  for i, m in ipairs(S.modes) do if m.id == "any" or S.ready and #rowsFor(t, m) > 0 then return m, i end end
end

local function drawList(pc)
  S.ui = S.ui or buildList(pc)
  local ui, gem, rows = S.ui, S.mode.type == REQUEST_GEM, S.rows
  local pages = math.max(1, math.ceil(#rows / CONFIG.Rows))
  S.page = math.min(S.page, pages)
  local from = (S.page - 1) * CONFIG.Rows
  local m = S.mode
  set(ui.title, heading(m.name))
  set(ui.cut, m.cut or ""); show(ui.cut, (m.cut or "") ~= "")
  set(ui.note, m.id == "any" and (S.ready and not choice and #S.modes > 1 and T.nothingFits or T.highest) or m.stone)
  show(ui.note, m.id == "any" or m.stone ~= "")
  show(ui.prev.w, #S.modes > 1, VISIBLE); show(ui.next.w, #S.modes > 1, VISIBLE)
  for i, row in ipairs(ui.rows) do
    local r, top = rows[from + i], from + i <= 3
    row.id = r and r.id
    show(row.w, r, VISIBLE)
    if r then
      set(row.rank, tostring(from + i)); tint(row.rank, top and GOLD or GREY)
      set(row.name, r.name); set(row.cut, r.cut)
      local raw = M.lost(r.raw, r.price)
      set(row.price, money(pay(r.price))); tint(row.price, raw and RED or top and GOLD or WHITE)
      show(row.extra, gem or raw); tint(row.extra, raw and RED or GREY)
      if gem then set(row.extra, T.sale:format(money(pay(r.price, true)))) elseif raw then set(row.extra, T.uncut:format(uncutPrice(raw))) end
      if S.tints[row.strip] ~= r.color then S.tints[row.strip] = r.color; row.strip:SetBrushColor(r.color) end
    end
  end
  show(ui.up.w, pages > 1, VISIBLE); show(ui.down.w, pages > 1, VISIBLE)
  set(ui.pages, #rows > 0 and string.format("%d - %d / %d", from + 1, math.min(#rows, from + CONFIG.Rows), #rows)
    or not S.ready and "" or #S.cuts == 0 and T.noCuts or m.id == "any" and T.noOre or T.noMatch)
  set(ui.bonus.text, M.bonus and T.withBonus or T.withoutBonus); tint(ui.bonus.text, M.bonus and WHITE or GOLD)
  -- shown by mark(), which puts the mouse actions there while you point at a row
  S.foot = not S.ready and T.working:format(S.done, S.all) or withKey(T[(gem and "reward" or "price") .. (S.expected and "Expected" or "100")])
end

---------------------------------------------------------------- on the ores

-- a widget on the storage picture; whole: it covers its ore, otherwise it is as big as its text
local function onStorage(canvas, w, alignX, alignY, whole)
  local slot = canvas:AddChildToCanvas(w)
  slot:SetAutoSize(not whole)
  slot:SetAlignment({ X = alignX, Y = alignY })
  w:SetRenderTransformPivot({ X = alignX, Y = alignY })
  return slot
end

local function buildTag(canvas)
  local g = { strip = box(canvas, rgba(0, 0, 0, 0.74), nil, 0, 3, pad(5, 0, 5, 1)), badge = box(canvas, rgba(0.02, 0.016, 0.012, 0.94), BRASS, 1, 3, pad(5, 0, 5, 1)) }
  g.price, g.rank = text(g.strip, 10, WHITE), text(g.badge, 9, WHITE)
  put(g.strip, g.price); put(g.badge, g.rank)
  g.priceSlot, g.rankSlot = onStorage(canvas, g.strip, 0.5, 1), onStorage(canvas, g.badge, 0, 0)
  return g
end

local function drawTags(pc)
  if not S.over then
    local host, canvas = layer(pc, -5, NO_CLICKS)
    S.over = { host = host, canvas = canvas, veils = {} }
  end
  local canvas, wanted, from, room = S.over.canvas, {}, (S.page - 1) * CONFIG.Rows, 8 -- new widgets per frame
  S.more, S.moved = false, true
  for i, r in ipairs(S.rows) do
    local g = S.tags[r.id]
    wanted[r.id] = true
    if not g and room > 0 then room = room - 1; g = buildTag(canvas); S.tags[r.id] = g end
    if g then
      local top, listed = S.ready and i <= 3, S.ready and i > from and i <= from + CONFIG.Rows
      local raw = M.lost(r.raw, r.price)
      set(g.price, (raw and "↓ " or "") .. money(pay(r.price))); tint(g.price, raw and RED or top and GOLD or WHITE)
      show(g.strip, true); show(g.badge, listed)
      if listed then set(g.rank, tostring(i)); tint(g.rank, top and GOLD or WHITE) end
    else S.more = true end
  end
  for id, g in pairs(S.tags) do if not wanted[id] then show(g.strip, false); show(g.badge, false) end end
  for id in pairs(S.items) do
    local v, dim = S.over.veils[id], S.mode.id ~= "any" and S.ready and #S.rows > 0 and not wanted[id]
    if dim and not v then
      if room > 0 then
        room = room - 1
        v = { w = box(canvas, rgba(0, 0, 0, 0.62)) }
        v.slot = onStorage(canvas, v.w, 0.5, 0.5, true)
        S.over.veils[id] = v
      else S.more = true end
    end
    if v then show(v.w, dim) end
  end
  for id, v in pairs(S.over.veils) do if not S.items[id] then show(v.w, false) end end
end

local function draw(t, pc)
  S.ranked, S.dirty, S.fresh, S.drawn = {}, false, false, os.clock()
  S.done, S.all = 0, 0
  for id in pairs(S.known) do
    S.all = S.all + 1
    if S.entries[id] and S.entries[id].all then S.done = S.done + 1 end
  end
  S.ready = S.done == S.all or #S.cuts == 0
  S.mode, S.modeAt = decide(t)
  S.rows, S.best = rowsFor(t, S.mode), {}
  for _, r in ipairs(S.rows) do S.best[r.id] = r end
  drawList(pc)
  drawTags(pc)
end

-- where the storage grid is on screen: the middle of its first cell and the steps from cell to cell
function M.view(pc)
  local lib, p = find("/Script/UMG.Default__WidgetLayoutLibrary"), {}
  for i, world in ipairs({ S.from, S.to }) do
    local out = {}
    lib:ProjectWorldLocationToWidgetPosition(pc, world, out, false)
    out = out.ScreenPosition or out
    p[i] = { x = out.X, y = out.Y }
  end
  return { x = p[1].x, y = p[1].y, dx = (p[2].x - p[1].x) / math.max(1, S.W - 1), dy = (p[2].y - p[1].y) / math.max(1, S.H - 1) }
end

local function camera(pc) -- true when the picture moved
  local v, o = M.view(pc), S.view
  if o and math.abs(o.x - v.x) + math.abs(o.y - v.y) + (math.abs(o.dx - v.dx) + math.abs(o.dy - v.dy)) * 20 < 0.1 then return false end
  S.view = v
  return true
end

-- centre and half size of an ore on screen
local function area(id)
  local it, v = S.items[id], S.view
  if not it then return end
  return v.x + (it.x + it.w / 2 - 0.5) * v.dx, v.y + (it.y + it.h / 2 - 0.5) * v.dy, it.w / 2 * math.abs(v.dx), it.h / 2 * math.abs(v.dy)
end

local function layout()
  S.moved = false
  local scale = math.max(0.8, math.min(1.6, math.abs(S.view.dx) / 75))
  local both = { X = scale, Y = scale }
  for id, g in pairs(S.tags) do
    local x, y, w, h = area(id)
    if x then
      g.priceSlot:SetPosition({ X = x, Y = y + h - 3 * scale })
      g.rankSlot:SetPosition({ X = x - w + 3 * scale, Y = y - h + 3 * scale })
      if g.scale ~= scale then g.scale = scale; g.strip:SetRenderScale(both); g.badge:SetRenderScale(both) end
    end
  end
  for id, v in pairs(S.over.veils) do
    local x, y, w, h = area(id)
    if x then v.slot:SetPosition({ X = x, Y = y }); v.slot:SetSize({ X = w * 2, Y = h * 2 }) end
  end
end

-- a pulsing frame around the ore you point at in the list, or keep marked with a click
local function mark(now)
  local id, f = S.hover or S.pinned, S.over.frame
  local x, y, w, h
  if id then x, y, w, h = area(id) end
  if x and not f then
    f = { w = box(S.over.canvas, CLEAR, GOLD, 3, 4) }
    f.slot = onStorage(S.over.canvas, f.w, 0.5, 0.5, true)
    f.slot:SetZOrder(5)
    S.over.frame = f
  end
  if f then show(f.w, x) end
  if x then
    f.slot:SetPosition({ X = x, Y = y }); f.slot:SetSize({ X = w * 2 + 4, Y = h * 2 + 4 })
    f.w:SetRenderOpacity(0.7 + 0.3 * math.sin(now * 7))
  end
  for _, row in ipairs(S.ui.rows) do show(row.glow, row.id and (row.id == S.focus or row.id == S.pinned)) end
  set(S.ui.foot, S.hover and T.mouse or S.onBonus and T.bonusHint or S.foot)
end

-- the list steps back while the window of an ore lies over it
local function fade()
  local x, _, w = area(S.focus)
  local want, now = x and not S.onList and x + w + 330 > S.ui.left and 0.12 or 1, S.alpha or 1
  if want == now then return end
  now = math.abs(want - now) < 0.03 and want or now + (want - now) * 0.25
  S.alpha = now
  S.ui.host:SetRenderOpacity(now)
end

---------------------------------------------------------------- the ore's own window

-- lines for one ore: { cut, price, colour } from the best down, or what the request finds wrong with it
local function cutLines(t, id)
  local e, list, least = S.entries[id], {}, nil
  local q, top = S.mode.id ~= "any" and alive(S.quests) and S.quests, e.order[1]
  for i, c in ipairs(S.cuts) do
    if e.value[i] then
      local lacks = {}
      if q and not missing(q, t, S.answers, S.mode, e, i, c, lacks) then lacks = { false } end
      if not least or #lacks < #least then least = lacks end
      if #lacks == 0 and e.value[i].price > 0 then list[#list + 1] = { c.name, pay(e.value[i].price) } end
    end
  end
  table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local lines = {}
  for i = 1, math.min(#list, CONFIG.WindowCuts) do lines[i] = { list[i][1], money(list[i][2]), i == 1 and GOLD or WHITE } end
  local raw = top and M.lost(e.all and e.raw, e.value[top].price)
  if raw then table.insert(lines, 1, { T.sellUncut, uncutPrice(raw), RED }) end
  if #list > 0 then return lines, S.mode.type == REQUEST_GEM and T.rewards or T.prices, GREY end
  for i, k in ipairs(least or {}) do lines[i] = { k and find(WORDS):RequestConditionFailureText(k, false):ToString() or T.expired, "", WHITE } end
  if #lines > 0 and top then lines[#lines + 1] = { T.sell .. S.cuts[top].name, money(pay(e.value[top].price, true)), GREY } end
  return lines, #lines > 0 and T.unfit or T.noUsable, RED
end

local function hurry(id) -- work this ore out next
  for k = S.at + 1, #S.queue do
    if S.queue[k] == id then table.remove(S.queue, k); table.insert(S.queue, S.cut == 1 and S.at or S.at + 1, id); return end
  end
end

local function oreWindow(t, pawn)
  local w = pawn[WINDOW]
  local ore = alive(w) and not w.InDestroy and w[ORE]
  if not alive(ore) then S.focus, S.windowKey = nil, nil; return end
  local id = guid(ore.Guid)
  S.focus = id
  local e = S.entries[id]
  if S.known[id] and not (e and e.all) then hurry(id) end
  if not e then return end
  local holder = w.VerticalBox_Details
  if not alive(holder) then return end
  local mine -- our lines in this window; the game throws old windows away, so never look at them through a kept reference
  for i = holder:GetChildrenCount() - 1, 0, -1 do
    local c = holder:GetChildAt(i)
    if alive(c) and c:GetAddress() == S.extraAt then mine = c end
  end
  local key = table.concat({ w:GetAddress(), id, S.mode.id, #e.order, tostring(e.all and e.raw), tostring(M.bonus) }, " ")
  if mine and S.windowKey == key then return end
  if mine then mine:RemoveFromParent() end
  S.windowKey, S.extra = key, construct("VerticalBox", w)
  S.extraAt = S.extra:GetAddress()
  local lines, head, color = cutLines(t, id)
  put(S.extra, text(S.extra, 13, color, "Medium", head), { pad = pad(0, 6, 0, 2) })
  for _, l in ipairs(lines) do
    local line = construct("HorizontalBox", S.extra)
    put(line, text(line, 13, l[3], "Medium", l[1]), { fill = true, v = CENTER, pad = pad(45, 1, 0, 1) }) -- below the names of the lines above
    put(line, text(line, 13, l[3], "SemiBold", l[2]), { v = CENTER, pad = pad(10, 0, 0, 0) })
    put(S.extra, line)
  end
  put(holder, S.extra)
  S.extra = nil
end

local function remember(t, cut)
  if alive(cut) then t.LastSelectedFacetMethod = cut else t.LastSelectedFacetMethod = nil end
end

-- the table starts with the cut it remembers: make that the best one for the ore you are about to pick
local function preselect(t)
  if not CONFIG.Preselect or not S.focus then return end
  local r = S.best[S.focus]
  if S.preset == (r and r.i) then return end
  S.preset = r and r.i
  remember(t, r and S.cuts[r.i].asset or S.lastCut)
end

-- the ore on the table, if there is one
local function onTable(t) local ore = t[ORE]; return alive(ore) and guid(ore.Guid) or nil end

-- nothing was picked if the table still holds what it held when the page opened
local function restore()
  if alive(table_) and onTable(table_) == undo.held then remember(table_, undo.cut) end
  undo = nil
end

-- the same as clicking the ore in the storage and then its button for faceting
local function begin(t, pawn, st)
  local id = S.start
  S.start = nil
  local ore, r = actors(st)[id], S.best[id]
  if not r or not alive(ore) or not ore:IsValidFacetTarget() then return end
  S.preset = r.i
  remember(t, S.cuts[r.i].asset)
  if alive(pawn[WINDOW]) then pawn:ClearClick() end
  pawn.VoxelWorldCtlCLicked = ore
  pawn:TryStartFacet() -- the page is closed when this returns, unless the game refused
  if t.bAwaitingOreSelection then pawn.VoxelWorldCtlCLicked = nil; log("the game did not start faceting") end
end

---------------------------------------------------------------- what a cut leaves of an ore

-- All that takes long is to find out how much of an ore a cut leaves: the game looks for the largest gem of that shape in the
-- ore, about 17 ms each time. That share depends on the two shapes only, and price and weight follow from it. So the game's own
-- function works it out in the background, many cuts at a time, and the shares are written down for the next time.
-- way: 2 in the background, 1 the same one after the other, 0 the game's whole estimate one after the other, without anything of
-- this section.
local way, proved, tried -- the one in use; the one that has worked in this version of the game; the one being tried out right now
local path, version, trial = nil, nil, {} -- the file, its line about the version of the game and its last ones about what was tried out
local kept, unsaved = {}, {} -- what the file says, by ore; ores with something new
local samples, wrong = 0, 0 -- shares from the file that were worked out once more since the game was started; those that came out different
local HEAD = "# FacetPlanner: what each cut leaves of your ores, so that it is worked out only once. You can delete this file.\n"
local GAME = { "GCMC-Win64-Shipping.exe", "../../Content/Paks/GCMC-Windows.utoc", "../../Content/Paks/GCMC-Windows.ucas" }
local ANEW = {} -- an error that only means: open the page again

local function write(mode, ...)
  local f = path and io.open(path, mode)
  if f and f:write(...) and f:close() then return true end
  path = nil
  return false
end
local function newFile(lines) return write("w", HEAD, version, "\n", trial.uncut or "", "\n", trial.way or "", "\n", table.concat(lines, "\n"), "\n") end

-- Before a way is used for the first time there is a line about it in the file, and another one when it has worked. If that
-- one is missing, the game did not survive it, and the next time the way below is used. After an error it is tried again.
-- The same goes for the price of an uncut ore ("uncut try", "uncut ok"): without the second line these prices stay off, and no way is
-- to blame.
local function note(what, how)
  local line = what .. " " .. how
  trial[what:match("%l+")] = line
  return write("a", "\n", line, "\n")
end

-- what an earlier version of the game worked out does not count, and neither what did not work there
local function readFile()
  local base, lines, valid, last, f = os.getenv("LOCALAPPDATA"), {}, false
  way, path, version = 2, ROOT .. "FacetPlanner.txt", "game 2" -- 1 was up to 1.5.0: its crash looked as if a way had failed
  if base then -- better next to the game's own settings, so that updates of the mod do not touch it
    base = base .. "\\GCMC\\Saved\\FacetPlanner.txt"
    f = io.open(base, "a") -- not every user name can be opened from here
    if f then f:close(); path = base end
  end
  for _, name in ipairs(GAME) do -- after an update these have other sizes
    f = io.open(name, "rb")
    version = version .. " " .. tostring(f and f:seek("end"))
    if f then f:close() end
  end
  f = io.open(path, "r")
  if f then
    for line in f:lines() do
      if line == version then valid = true elseif line:find("^way %d %l+$") or line:find("^uncut %l+$") then trial[line:match("%l+")], last = line, line
      elseif line:find("^%x+ [^;]+;$") then lines[#lines + 1] = line end
    end
    f:close()
  end
  if not valid then trial, lines = {}, {} end
  if trial.uncut == "uncut try" then log("the prices of uncut ores are left out: the game stopped when it was asked for the first one") end
  if trial.way then
    way = tonumber(trial.way:match("%d"))
    if trial.way:find("ok") then proved = way
    elseif trial.way:find("try") and last ~= "uncut try" then way = way - 1; log("the game stopped while way %d was tried out, now way %d", way + 1, way) end
  end
  for _, line in ipairs(lines) do kept[line:sub(1, 32)] = line end -- the last line about an ore counts
  if not valid or #lines > 1500 then newFile(table.move(lines, math.max(1, #lines - 999), #lines, 1, {})) end
end

local function save()
  local out = { "" } -- ends a line that was cut short, should the game have been stopped there
  for id in pairs(unsaved) do
    local line = { ("%s %.9g %.9g %.9g %.9g:"):format(id, table.unpack(kept[id].looks)) }
    for cut, share in pairs(kept[id].share) do line[#line + 1] = ("%s=%.12g"):format(cut, share) end
    out[#out + 1] = table.concat(line, " "):gsub(",", ".") .. ";"
  end
  unsaved = {}
  if out[2] then write("a", table.concat(out, "\n"), "\n") end
end

local function putAway() -- the page is left; a way that had no time to work did not fail
  if tried then note("way " .. tried, "left"); tried = nil end
  save()
end

-- what is known about an ore, as long as it still looks the same
local function recall(id, looks)
  local r = kept[id]
  if type(r) == "string" then
    local a, b = r:match("^%x+ ([^:]*):(.*);$")
    r = { looks = {}, share = {}, old = true }
    for n in (a or ""):gmatch("%S+") do r.looks[#r.looks + 1] = tonumber(n) end
    for cut, n in (b or ""):gmatch("(%S+)=(%S+)") do
      n = tonumber(n)
      if n and n >= 0 and n <= 1 then r.share[cut] = n end
    end
  end
  for k, n in ipairs(looks) do if r and not (r.looks[k] and near(r.looks[k], n, 1e-3)) then r = nil end end
  kept[id] = r or { looks = looks, share = {} }
  return kept[id]
end

local function number(x, name) if type(x) ~= "number" then error("no number: " .. name, 0) end return x end
local function has(o, name) -- an update of the game may take a function away
  local f = o[name]
  local ok, there = pcall(function() return f:IsValid() end)
  if f == nil or ok and there == false then error("no function: " .. name, 0) end
end

-- What an ore brings in as it is, the same number as in its window. The game shows it there only with one of the talents and only for
-- an ore in which nothing is left to identify, so without that this mod keeps quiet about it as well. If something is wrong here,
-- the list does without these prices.
do
  local TALENT = "/Game/AGCMC/CharacterAndItem/Ability/DAs_Talent/MineralProcess/Talent_了然于胸.Talent_了然于胸"
  local function talent()
    local s, key, lit = first("BP_CharacterSubsystem_C"), StaticFindObject(TALENT), {}
    if not s then return false end
    if not alive(key) then -- it has moved, or its Chinese name does not get through: the player's list has all talents
      local name = TALENT:match("[^.]+$")
      s.Talents:ForEach(function(k)
        local o = k:get()
        if alive(o) and o:GetFName():ToString() == name then key = o end
      end)
    end
    if not alive(key) then error("not there: " .. TALENT, 0) end
    has(s, "IsTalentLighted")
    s:IsTalentLighted(key, lit)
    return select(2, next(lit)) == true
  end
  -- The game's own answer for its sorting by price. It only gives one while the room is sorted by that, so the room is, for the moment
  -- of the question. Never ask GetOreValue here: it has eleven results, UE4SS 4.0.0 has room for ten, and the game stops (1.5.0 did that).
  local BY_PRICE = 5 -- EStorageAutoArrangeRule
  local function price(ore)
    local data, there, worth = ore["Output Data"], {}, {}
    if not alive(data) or not find("/Script/Voxel.Default__VoxelGCMC"):AreAllContinuousMineralGroupsIdentified(data) then return end
    local _, pawn, st = M.page()
    if not pawn then return end
    has(pawn, "GetArrangeQuote")
    local rule, new = number(st.AutoArrangeRule, "rule"), trial.uncut ~= "uncut ok"
    if new and not note("uncut", "try") then error("the file cannot be written", 0) end
    local ok, err = pcall(function() st.AutoArrangeRule = BY_PRICE; pawn:GetArrangeQuote(ore, 0, there, worth) end)
    st.AutoArrangeRule = rule
    if new then note("uncut", "ok") end
    if not ok then error(err, 0) end
    if select(2, next(there)) ~= true then return end
    worth = number(select(2, next(worth)), "worth")
    if worth > 0 and worth < 1e12 then return math.ceil(worth) end
  end
  local function safe(fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    S.talent = false
    log("the prices of uncut ores are left out: %s", tostring(res))
  end
  function M.learnTalent() S.talent = trial.uncut ~= "uncut try" and safe(talent) end
  -- for an ore that is on the list already, too: your bonus may be another one than at the last visit, but its cuts are the same
  function M.uncut(id, ore)
    local raw, e = S.talent and safe(price, ore) or nil, S.entries[id]
    if e and e.raw ~= raw then e.raw, S.fresh = raw, true end
    return raw
  end
end

-- the numbers in the game's price formula; an error if something is missing that this section needs
local density, growth, full
local function formula(t)
  if full then return end
  local c, curve = first("BP_ConfigSubsystem_C"), t.Curve_ScoreToSellPrice
  if not c or not alive(curve) then error("no BP_ConfigSubsystem_C or no curve", 0) end
  has(t, "PrepareFacetEstimateStone"); has(t, "GetVoxelWorldGemSellPriceAndPower")
  density, growth = number(c.DefaultVoxelDensity, "density"), number(c.GemValueGrowthFactor, "growth")
  full = number(curve:GetFloatValue(100.0), "curve")
end

-- a hidden stone with the shape of this ore, as the game makes one for its own estimates; nothing if the ore has no shape
local function newStone(t, ore)
  if not proved and not tried then
    if not note("way " .. way, "try") then error("the file cannot be written", 0) end
    tried = way
  end
  local stone = with(t, { [ORE] = ore, EstimateStone = false, EstimateOre = false }, function() t:PrepareFacetEstimateStone({}); return t.EstimateStone end)
  return alive(stone) and stone or nil
end
local function discard(stone) if stone and alive(stone) then stone:K2_DestroyActor() end end

-- what the shape of an ore is known by; nothing while the game is still measuring it
local function shape(ore)
  local out, data = {}, ore["Output Data"]
  ore:GetNetWeight(out)
  local net = number(select(2, next(out)), "weight")
  if net > 0 then return { net, number(data.TotalVoxelNum, "size"), number(ore.FacetTarget_AspectRatio, "aspect"), number(ore.FacetTarget_Convexity, "convexity") } end
end

-- What a gem of the whole ore would bring in if its cut added nothing to the price, for every cut. The game says it for a stone that
-- has lost nothing: S.gauge. It is the same for all cuts, but for a score that you can expect (see M.expected) with free faceting:
-- that one goes by your best result with each cut.
local function worth(t, ore)
  local out, each = {}, S.expected and t.FreeFacetEnabled == true
  with(t, { [ORE] = ore }, function()
    for i, c in ipairs(S.cuts) do
      local price = {}
      if i == 1 or each then
        t:GetVoxelWorldGemSellPriceAndPower(true, c.asset, S.gauge, price, {})
        out[i] = number(select(2, next(price)), "price") / (1 + c.bonus) * (S.expected and 1 or full)
      else out[i] = out[1] end
    end
  end)
  return out
end

-- o: an ore that is worked on: id, face (its name and colour), known (about its shape), worth (by cut), stone, need (the cuts to work out),
-- next (the first of them that is not handed over yet), sent (those without an answer), last (the one the stone was asked for last,
-- until it has answered), at (when that was), looks (for its answer since then), done (those with an answer), seen (the frame of
-- the last look at the stone)

-- the entry for the list, from the shares that are known
local function entry(o)
  local e = { value = {}, all = true }
  for k, v in pairs(o.face) do e[k] = e[k] or v end
  for i, c in ipairs(S.cuts) do
    local full = o.worth[i] or 0
    local share = full == 0 and 0 or o.known.share[c.key]
    if share then e.value[i] = { price = math.floor(full * (1 + c.bonus) * share ^ growth + 0.5), weight = o.known.looks[1] * density * share }
    else e.all = false end
  end
  return order(e)
end

local function publish(id, e)
  if e.all and same(S.entries[id], e, #S.cuts) then return end -- it is on the list already
  S.entries[id], S.fresh = e, true
  if e.all then cache[id] = { cuts = S.cutNames, entry = e } end
end

-- the share that the cut leaves for which the stone was asked last; nothing while the background is busy with it
local function answer(o, i)
  local s = o.stone
  local volume, whole = s.FinalReferenceBoundVolume, s.SourceMarchingCubeMeshVolume
  if volume < 0 then return end
  if volume == 0 then return 0 end -- it does not fit
  if whole > 1e-6 and s.bMeshVolumeValid == true then return math.max(0, math.min(1, s.FinalReferenceMeshVolume / whole)) end
  return S.cuts[i].inBox * volume / o.known.looks[1]
end

-- asks the stone for a cut. What the game knows already it says at once, for the rest a thread of the background sets to work. The
-- stone only shows the answer to the last question, so the others are asked once more when that one is there.
local function ask(o, i)
  o.stone.FinalReferenceBoundVolume = -1.0
  o.stone:FindOptimalFitting(S.cuts[i].mesh, way == 2, 1.0, true)
  o.last, o.at, o.looks = i, os.clock(), 0
  return answer(o, i)
end

local function learn(o, i, share)
  local all, key = o.known.share, S.cuts[i].key
  if all[key] and not near(all[key], share) then
    wrong = wrong + 1
    if wrong > 1 then -- one can happen, see near, but not two out of three
      log("the file does not agree with the game and is made anew")
      kept, unsaved, cache, wrong = {}, {}, {}, 0
      newFile({})
      error(ANEW, 0)
    end
  end
  if not (all[key] and near(all[key], share)) then all[key], unsaved[o.id] = share, true end
  o.done[i], o.sent[i], o.last = true, nil, nil
  S.flying, S.count = S.flying - 1, S.count + 1
end

-- the ore with this number; the game's list is new in every frame, but its order hardly ever changes
local function oreOf(ores, id)
  for _ = 1, 2 do
    local ore = S.spot[id] and listed(ores, S.spot[id])
    if ore and guid(ore.Guid) == id then return ore end
    for k = 1, #ores do ore = listed(ores, k); if ore then S.spot[guid(ore.Guid)] = k end end
  end
end
local function lose(id) if S.known[id] then S.known[id], S.waiting, S.dirty = nil, true, true end end -- it is not there yet, refresh looks again

-- what is known about an ore goes to the list at once
local function survey(t, id, ore)
  local looks = shape(ore)
  if not looks then return lose(id) end
  if not S.gauge then
    S.gauge = newStone(t, ore)
    if S.gauge then
      has(S.gauge, "FindOptimalFitting")
      S.gauge.SourceMarchingCubeMeshVolume, S.gauge.FinalReferenceMeshVolume, S.gauge.bMeshVolumeValid = 1.0, 1.0, true
    end
  end
  local face = describe(t, ore)
  face.raw = M.uncut(id, ore)
  local o = { id = id, face = face, known = recall(id, looks), worth = S.gauge and worth(t, ore) or {}, need = {}, next = 1, sent = {}, done = {} }
  local e = entry(o)
  if next(e.value) then publish(id, e) end
  if e.all and o.known.old and samples < 3 and e.order[1] then samples, o.need[1] = samples + 1, e.order[1] end
  if not e.all then for i in ipairs(S.cuts) do if not e.value[i] then o.need[#o.need + 1] = i end end end
  S.job[id] = o
  if o.need[1] then S.open[#S.open + 1] = o end
end

local function start(t, ores, o)
  local ore = oreOf(ores, o.id)
  if not ore then return lose(o.id) end
  o.stone, S.began = newStone(t, ore), S.began or os.clock()
  if o.stone then S.busy[#S.busy + 1] = o else o.worth = {}; publish(o.id, entry(o)) end -- nothing fits into an ore without a shape
end

-- all cuts of an ore have an answer. The game's whole estimate has to say the same for the best one of them.
local function finish(t, ores, o)
  local e, ore = entry(o), oreOf(ores, o.id)
  for _, i in ipairs(ore and e.order or {}) do
    if o.done[i] then
      local mine, game = e.value[i], estimate(t, { [ORE] = ore, EstimateStone = o.stone, EstimateOre = ore }, S.cuts[i])
      if math.abs(game.price - mine.price) > 1 + 1e-6 * mine.price or not near(game.weight, mine.weight) then
        error(("%s: %.0f for %.6g g, but the game says %.0f for %.6g g"):format(S.cuts[i].key, mine.price, mine.weight, game.price, game.weight), 0)
      end
      break
    end
  end
  if tried then note("way " .. way, "ok"); proved, tried = way, nil end
  publish(o.id, e)
end

local function retire(k)
  local o = table.remove(S.busy, k)
  for _ in pairs(o.sent) do S.flying = S.flying - 1 end
  discard(o.stone)
end

local function working() return S.at <= #S.queue or #S.busy + #S.open > 0 end

-- one small piece of work; false: there is nothing to do but to wait. ores(): the game's list; frame: the answers of the
-- background arrive between two frames, so one look at a stone in each is enough
local function step(t, ores, frame)
  local id = S.queue[S.at]
  if id then
    S.at = S.at + 1
    local ore = S.known[id] and oreOf(ores(), id)
    if ore then survey(t, id, ore) else lose(id) end
    if not S.queue[S.at] then S.dirty = true end -- everything that is known is on the list now
    return true
  end
  for k, o in ipairs(S.busy) do
    if not S.known[o.id] or S.job[o.id] ~= o then retire(k) return true end -- the ore has left the room
    if not o.need[o.next] and o.seen ~= frame then -- everything is handed over
      local i, share = o.last or next(o.sent), nil
      if not i then finish(t, ores(), o); retire(k) return true end
      if o.last then share = answer(o, i) else share = ask(o, i) end
      if share then learn(o, i, share) return true end
      o.seen, o.looks = frame, o.looks + 1
      if os.clock() - o.at > 10 and o.looks > 100 then way = way - 1; error("no answer from the background", 0) end
    end
  end
  for _, o in ipairs(S.busy) do
    local i = o.need[o.next]
    if i then
      o.next, o.sent[i], S.flying = o.next + 1, true, S.flying + 1
      local share = ask(o, i)
      if share then learn(o, i, share) end
      return true
    end
  end
  if #S.open == 0 or #S.busy >= CONFIG.Ores or S.flying >= CONFIG.AtOnce then return false end
  local best = 1 -- the ore the player looks at, or else the one that may bring in the most
  for k, o in ipairs(S.open) do
    local b = S.open[best]
    if o.id == S.focus or b.id ~= S.focus and (o.worth[1] or 0) > (b.worth[1] or 0) then best = k end
  end
  local o = table.remove(S.open, best)
  if S.known[o.id] and S.job[o.id] == o then start(t, ores(), o) end
  return true
end

local function quickly(t, st)
  if not working() then return end
  local stop, list = os.clock() + CONFIG.FrameMs / 1000, nil
  local function ores() list = list or placed(st) return list end
  if S.gauge and not alive(S.gauge) then error("a stone is gone", 0) end
  for _, o in ipairs(S.busy) do if not alive(o.stone) then error("a stone is gone", 0) end end
  repeat until not step(t, ores, stop) or os.clock() >= stop
  if working() then return end
  if S.count > 0 then log("%d cuts worked out in %.1f s", S.count, os.clock() - S.began) end
  S.count, S.began = 0, nil
  save()
end

---------------------------------------------------------------- running

-- the faceting table, storage pawn and player, but only while the table waits for you to pick an ore
function M.page()
  if not (table_ and pc_) then
    if os.clock() < nextLook then return end
    nextLook = os.clock() + 2
    table_, pc_ = first("BP_FacetingTable_C"), first("BP_GCMCPlayerController_C")
  end
  if not alive(table_) or not alive(pc_) then table_, pc_ = nil, nil; return end
  if not table_.bAwaitingOreSelection then return end
  local pawn = pc_.Pawn
  if not alive(pawn) or pawn:GetClass():GetFName():ToString() ~= "BP_OreStorage_C" or not alive(pawn.StorageMgr) then return end
  local st = pawn.StorageMgr:GetViewedStorage()
  if not alive(st) then return end
  return table_, pawn, st, pc_
end

local function close()
  if not S then return end
  local s = S
  S = nil
  if s.preset then undo = { cut = s.lastCut, held = s.held, at = os.clock() + 3 } end -- by then the table has the ore, if you picked one
  if s.ui and alive(s.ui.host) then s.ui.host:RemoveFromParent() end
  if s.over and alive(s.over.host) then s.over.host:RemoveFromParent() end
  for _, o in ipairs(s.busy) do discard(o.stone) end
  discard(s.gauge)
  putAway()
  log("list closed")
end

local function open(t, st)
  if undo then restore() end
  if not way then readFile() end
  language()
  S = { room = st:GetFullName(), cuts = ownedCuts(), entries = {}, queue = {}, known = {}, items = {}, tags = {}, ranked = {}, shown = {}, tints = {}, seen = {},
    at = 1, cut = 1, page = 1, slow = 0, dirty = true, sell = saleFactor(t, false), deliver = saleFactor(t, true), lastCut = t.LastSelectedFacetMethod, held = onTable(t),
    quests = first("BP_QuestSubsystem_C"), answers = {}, drawn = 0, spot = {}, job = {}, open = {}, busy = {}, flying = 0, count = 0 }
  local ok, yes = pcall(M.expected)
  S.expected = ok and yes == true
  M.learnTalent()
  if way > 0 then
    local ok, err = pcall(formula, t)
    if not ok then way = 0; log("prices are worked out in way 0: %s", tostring(err)) end
  end
  local names, q = {}, S.quests
  for i, c in ipairs(S.cuts) do names[i] = c.name end
  S.cutNames = ("%s %s:"):format(spoken, S.expected) .. table.concat(names, ",") -- finished prices are kept for these cuts, this language and score
  S.modes = q and gemRequests(q, t, S.cuts) or {}
  S.modes[#S.modes + 1] = { id = "any", name = T.any }
  log("list opened")
end

-- four times a second: what lies where, and ores that came or went
local function refresh(pawn, st)
  local items, now, changed = st.PlacedItems, {}, false
  local function world(x, y)
    local g = pawn:GetWorldPositionByStoragePosition({ X = x, Y = y }, { X = 1, Y = 1 })
    g = st:PositionInOwningRoom({ X = g.X, Y = g.Y, Z = g.Z })
    return { X = g.X, Y = g.Y, Z = g.Z }
  end
  S.W, S.H = st.StorageSize.X, st.StorageSize.Y
  S.from, S.to = world(0, 0), world(S.W - 1, S.H - 1)
  for k = 1, #items do
    local it = items[k]
    local id = guid(it.GUID)
    local n, o = { x = it.Position.X, y = it.Position.Y, w = it.Size.X, h = it.Size.Y }, S.items[id]
    now[id] = n
    if not o then changed = true elseif o.x ~= n.x or o.y ~= n.y or o.w ~= n.w or o.h ~= n.h then S.moved = true end
  end
  for id in pairs(S.items) do if not now[id] then changed = true end end
  S.items = now
  if not changed and not S.waiting then return end
  S.dirty = S.dirty or changed
  for id in pairs(S.known) do if not now[id] then S.known[id] = nil end end
  for id in pairs(S.entries) do if not now[id] then S.entries[id] = nil end end
  local later, ores = {}, actors(st)
  S.waiting = false -- an ore that is still on its way has a place but no actor yet
  for id in pairs(now) do if not ores[id] then S.waiting = true end end
  for id, ore in pairs(ores) do
    if now[id] and not S.known[id] and ore:IsValidFacetTarget() then
      S.known[id], S.dirty = true, true
      local c = cache[id]
      if c and c.cuts == S.cutNames then S.entries[id] = c.entry; later[#later + 1] = id else S.queue[#S.queue + 1] = id end
    end
  end
  for _, id in ipairs(later) do S.queue[#S.queue + 1] = id end -- known prices are shown at once and checked again last
end

-- Way 0: one ore after the other, cut by cut. Of ores whose prices are known, one is worked out again completely; if that changes
-- nothing, the first cut is enough for the others.
local function slowly(t, st)
  if S.at > #S.queue then return end
  local stop, ores = os.clock() + CONFIG.FrameMs / 1000, actors(st)
  repeat
    local id = S.queue[S.at]
    local ore = S.known[id] and ores[id]
    if not ore then
      lose(id)
      S.at, S.cut = S.at + 1, 1
    else
      if S.cut == 1 then S.next = describe(t, ore); S.next.raw = M.uncut(id, ore) end
      S.next.value[S.cut] = estimate(t, { [ORE] = ore }, S.cuts[S.cut])
      local last, kept = S.cut == #S.cuts, same(S.entries[id], S.next, S.cut)
      if last and kept then S.checked = true elseif last then S.next.all = true; publish(id, order(S.next)) end
      if last or kept and S.checked then S.at, S.cut = S.at + 1, 1 else S.cut = S.cut + 1 end
    end
  until S.at > #S.queue or os.clock() >= stop
end

function M.work(t, st)
  if #S.cuts == 0 then return end
  if way == 0 then return slowly(t, st) end
  local before = way
  local ok, err = pcall(quickly, t, st)
  if ok then return end
  if err ~= ANEW then
    if way == before then way = 0 end
    log("prices are worked out in way %d from now on: %s", way, tostring(err))
  end
  close() -- the next frame opens it again
end

-- A widget that is no longer on the screen is thrown away by the game within a minute, and using it after that
-- crashes. Everything of ours hangs on two layers, so look at those before touching anything else.
local function lost(part) return part and not (alive(part.host) and part.host:IsInViewport()) end

function M.tick()
  if not swept then sweep() end
  if S and (lost(S.ui) or lost(S.over)) then close() end
  local t, pawn, st, pc = M.page()
  local now = os.clock()
  if not t then
    close(); broken = nil
    if undo and now > undo.at then restore() end
    return
  end
  if broken then return end
  if hidden or S and (S.room ~= st:GetFullName() or now >= S.slow and language()) then close() end
  if hidden then if undo then restore() end return end
  if not S then open(t, st) end
  if S.ui then for _, b in ipairs(clicks(S.ui)) do b.run(b) end end -- first of all, while the rows are those the player clicked on
  if now >= S.slow then
    S.slow = now + 0.25
    refresh(pawn, st)
    expire(S.ui and S.ui.host); expire(S.over and S.over.host)
  end
  M.work(t, st)
  if not S then return end
  if S.fresh and (now >= S.drawn + 0.2 or not working()) then S.dirty = true end -- not for every single ore
  if S.dirty then draw(t, pc) elseif S.more then drawTags(pc) end
  point()
  if S.start then begin(t, pawn, st) return end
  oreWindow(t, pawn)
  preselect(t)
  if camera(pc) or S.moved then layout() end
  mark(now)
  fade()
end

function M.toggle() if M.page() then hidden = not hidden end end
function M.state() return S end
function M.stop() close(); if undo then restore() end end
for k, v in pairs({ language = language, gemRequests = gemRequests, wish = wish, alive = alive, ownedCuts = ownedCuts, describe = describe, estimate = estimate, saleFactor = saleFactor, missing = missing, rank = rank, money = money, plain = plain, brief = brief, wrap = wrap, width = width, heading = heading, withKey = withKey, lineRoom = lineRoom, same = same, cache = cache }) do M[k] = v end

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

if not FACET_PLANNER_LIBRARY then
  local function safe(fn)
    local ok, err = pcall(fn)
    if not ok then
      log("ERROR %s", tostring(err))
      broken = true
      pcall(close)
    end
  end
  local function onKey(fn) return function() ExecuteInGameThread(function() if not forText(hotkey) then safe(fn) end end) end end
  loadOptions()
  RegisterKeyBind(Key[hotkey], onKey(M.toggle))
  RegisterKeyBind(Key[hotkey], { ModifierKey.CONTROL }, onKey(function() M.nextRequest(1) end))
  RegisterLoadMapPreHook(function() table_, pc_, S, undo = nil, nil, nil, nil; pcall(putAway) end) -- everything from the old level is gone
  LoopInGameThreadWithDelay(1, function() safe(M.tick) end) -- every frame, so that the prices stay on their ores
  dofile(ROOT .. "Scripts/workshop.lua")("FacetPlanner", log) -- a small thing that all of our mods do, see there
  log("ready")
end
return M
