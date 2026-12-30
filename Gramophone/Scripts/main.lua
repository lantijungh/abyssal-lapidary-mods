-- Gramophone for Abyssal Lapidary (GCMC, UE 5.7), needs UE4SS v4.
-- Plays what the player likes in the workshop, and the game's own music keeps quiet meanwhile.
--   M                the shelf with all records, everywhere in the workshop. Another key: key_music in options.txt
--   the gramophone   on a cabinet in the workshop: a click opens the same shelf, and its record turns while there is music
--   records          the ones that come with this mod, the game's own, and every song in the folder MyMusic
--   music app        what the player's own music app plays, with pause, next and previous; the workshop only keeps quiet. On
--                    this page the buttons always work for the app, on the others for what the gramophone plays
-- At an auction and in the story the game's own music comes back by itself. Nothing in the save changes: what was played last
-- is kept in a small file of its own. All words are in texts.lua, the records of the mod in music/records.lua.

local ROOT = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[\\/])[Ss]cripts[\\/]")
-- where the Steam library is, if this runs from the Workshop folder: another mod such as WorkshopLoader starts what the player
-- has subscribed to
local library = ROOT:match("^(.*[\\/])workshop[\\/]content[\\/]3797790[\\/]")
-- The engine finds files from the folder of the game's exe. That way the names of the folders above, which may be written in
-- any language, do not matter.
local FILES = (library and "../../../../../" .. ROOT:sub(#library + 1) or ROOT:match("[\\/]([Uu][Ee]4[Ss][Ss][\\/].*)$") or ROOT):gsub("\\", "/")
-- For Lua they do: it takes names in the letters of the player's Windows, and UE4SS gives ROOT in UTF-8. With the game in a
-- folder such as D:\游戏 nothing is found there, but the game runs in the folder of its exe, so the short way does.
local function found(dir) local f = io.open(dir .. "Scripts/main.lua", "r"); if f then f:close() return true end return false end
local DIR = found(ROOT) and ROOT or FILES
-- A copy in the game folder comes first, also one that is switched off or of an older version: twice at a time is no good.
if library and (found(library .. "common/Abyssal Lapidary/GCMC/Binaries/Win64/ue4ss/Mods/Gramophone/") or found("ue4ss/Mods/Gramophone/")) then
  print("[Gramophone] the copy in the game folder is used, the one from the Workshop stays off\n")
  return
end

local TEXTS = dofile(DIR .. "Scripts/texts.lua")
local T, spoken = TEXTS.en, nil -- the words in use, and the game language they are for
local M = { texts = TEXTS }

local MANAGER = "BP_MusicMgr_C" -- plays the game's own music in the workshop
local FRAME = "/Game/AGCMC/UIMisc/WBPs/WBP_GCMCBorder.WBP_GCMCBorder_C"
local FONTS = "/Game/AGCMC/UIMisc/Fonts/SourceHanSerifSC-"
local MUSIC_CLASS = "/Game/AGCMC/Audio/SoundClass/SC_Music.SC_Music" -- what the music slider in the game's settings is for
local GAME_MUSIC = "/Game/AGCMC/Audio/SoundWave/Music/"
local THING = "/Game/AGCMC/THESHOP/MiscInteractives/BP_GCMCInteractive.BP_GCMCInteractive_C" -- what can be clicked, as the radio
local CASE = "Gramophone" -- the game counts by name who needs the mouse pointer

local function log(fmt, ...)
  local s = "[Gramophone] " .. string.format(fmt, ...) .. "\n"
  print(utf8.len(s) and s or (s:gsub("[\x80-\xff]", "?"))) -- UE4SS stops with an error at anything but UTF-8
end
-- Calling a method on a null object crashes the whole game, pcall does not help. Check first, always. That check only works
-- for objects that still exist or were fetched in this very frame. What is kept here from frame to frame are the player, the
-- game's music manager and our own things: all of these last until the next level is loaded.
local function alive(o) return type(o) == "userdata" and o:IsValid() end
local function find(path) local o = StaticFindObject(path); if alive(o) then return o end error("not loaded: " .. path, 0) end
local function fetch(path) -- also from the disk
  local o = StaticFindObject(path)
  if not alive(o) then LoadAsset(path); o = StaticFindObject(path) end
  if alive(o) then return o end
  error("not in the game: " .. path, 0)
end
local function first(class) local o = FindFirstOf(class); if alive(o) then return o end end
local function className(o) return o:GetClass():GetFName():ToString() end
-- One member of a struct that the game returns. It keeps every word only once, in the letters in which it met it first, so the
-- member called Max can arrive as MAX.
local function member(struct, name)
  local there = {}
  for k, v in pairs(struct) do
    if k:lower() == name then return v end
    there[#there + 1] = k
  end
  error(("no %s, only %s"):format(name, table.concat(there, ", ")), 0)
end
-- for the parts that may fail without taking the rest along; every error is written down once
local told = {}
local function try(what, fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  local s = what .. ": " .. tostring(a)
  if not told[s] then told[s] = true; log("ERROR %s", s) end
end
-- true when the player has changed the game's language since the last look
local function language()
  local code = find("/Script/Engine.Default__KismetInternationalizationLibrary"):GetCurrentLanguage():ToString()
  if code == spoken then return false end
  spoken, T = code, TEXTS[code] or TEXTS[code:match("^%a+") or ""] or TEXTS.en
  return true
end

---------------------------------------------------------------- the key, in options.txt

-- Any name from UE4SS's table Key. The Mods Manager reads this line and options.txt too, keep the form of both.
local KEYS = { key_music = "M" }
local hotkey = KEYS.key_music -- the one in use
local HELP = [[
# 打开留声机的快捷键，改好后重启游戏。可以写 A 到 Z、F1 到 F12、HOME 这些。
# The key that opens the gramophone. Restart the game after a change: A - Z, F1 - F12, HOME ...
]]
-- It is written at the first start and not part of the download, so that an update does not take the player's own key away.
local function loadOptions()
  local f, name = io.open(DIR .. "options.txt", "r"), nil
  if f then
    for line in f:lines() do name = line:match("^%s*key_music%s*=%s*([%w_]+)") or name end
    f:close()
  end
  if name and Key[name:upper()] then hotkey = name:upper() return end
  if name then log("options.txt: there is no key called \"%s\", using %s", name, hotkey) return end
  f = io.open(DIR .. "options.txt", f and "a" or "w")
  if not f then log("could not save options.txt") return end
  f:write(HELP, "key_music=", hotkey, "\n")
  f:close()
end

---------------------------------------------------------------- what is remembered from one evening to the next

-- volume: 0 to 1. mode: all, shuffle or one. shelf and track: the last record. on: it was playing. used: the page has been
-- opened before, so nobody needs to be told about it any more. The file has three more lines, see trial below.
local MODES, SHELVES = { "all", "shuffle", "one" }, { "light", "game", "mine", "app" }
local kept = { volume = 0.5, mode = "all", shelf = "light", track = "", on = false, used = false }
M.kept = kept
local keepFile, unsaved -- where that is; since when there is something new
local VERSION do
  local f = io.open(DIR .. "mod.json", "r")
  VERSION = f and f:read("a"):match('"version"%s*:%s*"([^"]*)"') or "?"
  if f then f:close() end
end
-- What is new to a game can end it, at once or a moment later, without an error that could be caught here. So each of these parts
-- is written down when it is tried, until the game has lived with it for two seconds. Is it still written there at the next start?
-- Then it was perhaps too much for the game. Or something else was, or the player closed the game just then: so nothing is left
-- out for good after one time. The file has a number for each part:
--   none  never tried with this version of the mod
--   0     it works
--   1     it did, but then the game ended: it is tried again
--   2     left out this time. After a minute in the shop without it that becomes 3
--   3     the last try
--   4     left out until there is another version of the mod
-- The player can ask for a part that is left out, then it is tried at once. Everything else works without it.
local trial = { parts = {}, out = {}, met = {}, on = {} } -- out: left out. met: tried since the start. on: until when it is watched
M.trial = trial
local function loadKept()
  local base = os.getenv("LOCALAPPDATA") -- next to the game's own settings, so that updates of the mod do not touch it
  for _, path in ipairs({ base and base .. "\\GCMC\\Saved\\Gramophone.txt" or DIR .. "Gramophone.txt", DIR .. "Gramophone.txt" }) do
    local f = io.open(path, "r")
    keepFile = keepFile or path
    if f then
      keepFile = path
      local version, trying = nil, ""
      for line in f:lines() do
        local k, v = line:gsub("\r$", ""):match("^(%a+)=(.*)$")
        if k == "volume" then kept.volume = math.max(0, math.min(1, tonumber(v) or kept.volume))
        elseif k == "on" or k == "used" then kept[k] = v == "1"
        elseif k == "mode" then for _, m in ipairs(MODES) do if v == m then kept.mode = m end end
        elseif k == "shelf" or k == "track" then kept[k] = v
        elseif k == "parts" then for what, n in v:gmatch("(%w+):(%d)") do trial.parts[what] = tonumber(n) end
        elseif k == "trying" then trying = v
        elseif k == "version" then version = v end
      end
      f:close()
      if not table.concat(SHELVES, " "):find(kept.shelf, 1, true) then kept.shelf = "light" end
      if version ~= VERSION then trying, trial.parts = "", {} end -- what did not work before may work now
      for what in trying:gmatch("%w+") do
        local n = (trial.parts[what] or 1) + 1
        trial.parts[what], unsaved = n, 0
        log("last time the game ended while this was new to it: %s. %s", what, n == 1 and "It has worked before, so it is tried again"
          or n < 4 and "It is left out this time" or "It is left out from now on")
      end
      for what, n in pairs(trial.parts) do
        if n == 2 or n > 3 then trial.out[what] = true end
        trial.rest = trial.rest or n == 2
      end
      return
    end
  end
end
local function saveKept()
  unsaved = nil
  local on, parts = {}, {}
  for what in pairs(trial.on) do on[#on + 1] = what end
  for what, n in pairs(trial.parts) do parts[#parts + 1] = what .. ":" .. n end
  table.sort(on); table.sort(parts)
  local out = ("volume=%.2f\nmode=%s\nshelf=%s\ntrack=%s\non=%d\nused=%d\ntrying=%s\nparts=%s\nversion=%s\n"):format(kept.volume,
    kept.mode, kept.shelf, kept.track, kept.on and 1 or 0, kept.used and 1 or 0, table.concat(on, " "), table.concat(parts, " "), VERSION)
  for _, path in ipairs({ keepFile, DIR .. "Gramophone.txt" }) do
    local f = io.open(path, "w")
    if f and f:write(out) and f:close() then keepFile = path return end
  end
  if not told.save then told.save = true; log("ERROR what was played last could not be saved") end
end
local function keep(k, v)
  if kept[k] == v then return end
  kept[k], unsaved = v, unsaved or os.clock()
end
function trial.begin(what, seconds)
  trial.met[what], trial.on[what] = true, os.clock() + (seconds or 2)
  saveKept()
end
function trial.over(now) -- in every frame: what has the game lived with for long enough?
  local any = false
  for what, till in pairs(trial.on) do if now > till then trial.on[what], trial.parts[what], any = nil, 0, true end end
  if any then saveKept() end
end
function trial.again(what) -- the player asks for it
  if trial.out[what] then trial.out[what], trial.parts[what] = nil, 3 end
end
local function careful(what, fn, ...) -- the way to try something new
  if trial.out[what] then return end
  if not trial.met[what] then trial.begin(what) end
  return try(what, fn, ...)
end

---------------------------------------------------------------- the records

-- The game's own pieces, by the names of its files: those it plays in the workshop, in the evening, at the jeweller's bench,
-- at the auctions and in the main menu. Their names are in texts.lua, in the same order.
local OWN = { "SW_朱红馆氛围一", "SW_朱红馆氛围二", "SW_朱红馆氛围三", "SW_朱红馆钢琴", "SW_朱红馆手风琴与吉他", "SW_朱红馆氛围低音大提琴",
  "SW_朱红馆氛围低音大提琴与钢琴", "SW_朱红馆氛围低音大提琴暗潮涌动", "SW_朱红馆异象钢琴", "SW_神秘钢琴与鼓点", "SW_回荡大提琴",
  "SW_Music_AdornmentAmbient", "SW_Music_AdornmentAmbient1", "SW_Music_AdornmentAmbient2", "SW_巴松拍卖会一", "SW_巴松拍卖会二", "SW_巴松拍卖会三",
  "SW_WeepingSequence_TheDisquietingMuses" }
-- What Windows can play by itself, and which of its players the engine has to be told to take. By itself it goes by the end of
-- the name and has a list of them, without mp3 and flac.
local PLAYABLE = { m4a = "None", aac = "None", wma = "None", wav = "None", mp3 = "WmfMedia", flac = "WmfMedia" }

-- a record: id (what is remembered), name, by, and where it is: file for the engine, or sound for a piece of the game
local shelves = { light = {}, game = {}, mine = {}, app = {} }
M.shelves = shelves

local function loadLight()
  local ok, list = pcall(dofile, DIR .. "music/records.lua")
  shelves.light = {}
  for _, r in ipairs(ok and type(list) == "table" and list or {}) do
    local words = r[spoken] or r[(spoken or ""):match("^%a+") or ""] or r.en
    table.insert(shelves.light, { id = r.file, name = words[1], by = words[2] or "", file = FILES .. "music/" .. r.file, length = r.length })
  end
  if not ok then log("music/records.lua: %s", tostring(list)) end
end
local function loadGame()
  shelves.game = {}
  for i, id in ipairs(OWN) do
    table.insert(shelves.game, { id = id, name = T.own[i] or id, by = "", sound = GAME_MUSIC .. id .. "." .. id })
  end
end
local function loadApp() shelves.app = { { id = "app", name = T.app, by = "", app = true } } end

-- The songs of the player. Lua cannot look into a folder, but UE4SS knows all folders of the game: MyMusic lies in its main
-- folder, where no update of this mod and no mod manager touches it. One in the folder of this mod counts as well.
local function child(dir, name)
  if type(dir) ~= "table" then return end
  if dir[name] then return dir[name] end
  for k, d in pairs(dir) do if type(k) == "string" and k:lower() == name:lower() and type(d) == "table" then return d end end
end
local function collect(dir, album, out, depth)
  for _, f in pairs(dir.__files or {}) do
    local name, kind = tostring(f.__name):match("^(.*)%.(%w+)$")
    if name and PLAYABLE[kind:lower()] then out[#out + 1] = { id = album .. "/" .. name, name = name, by = album, file = f.__absolute_path } end
  end
  for k, d in pairs(dir) do
    if type(k) == "string" and not k:find("^__") and type(d) == "table" and depth < 4 then collect(d, k, out, depth + 1) end
  end
end
local mineAt = 0 -- when that was
local MAIN = library and library .. "common/Abyssal Lapidary/" or ROOT:match("^(.*[\\/])[Gg][Cc][Mm][Cc][\\/][Bb]inaries[\\/]") or ROOT
local mineThere = false -- is there a folder MyMusic in it?
local function loadMine()
  local start, out = os.clock(), {}
  mineAt = start
  local top = IterateGameDirectories()
  local dir = top and top.Game
  for part in ("Binaries/Win64/" .. (FILES:match("^[Uu][Ee]4.*") or "-")):gmatch("[^/]+") do dir = child(dir, part) end
  local home = child(top, "MyMusic")
  mineThere = home ~= nil
  for _, d in ipairs({ child(dir, "MyMusic") or false, home or false }) do if d then collect(d, "", out, 0) end end
  table.sort(out, function(a, b)
    if a.by ~= b.by then return a.by:lower() < b.by:lower() end
    return a.name:lower() < b.name:lower()
  end)
  local before = #shelves.mine
  shelves.mine = out
  if before ~= #out then log("MyMusic: %d songs, looked through the folders in %.0f ms", #out, (os.clock() - start) * 1000) end
  return before ~= #out
end

local function fill() -- the ones that have a name in every language
  loadLight(); loadGame(); loadApp()
  if kept.shelf == "light" and #shelves.light == 0 then kept.shelf = "game" end
end
local function record(shelf, id)
  for i, r in ipairs(shelves[shelf] or {}) do if r.id == id then return r, i end end
end

---------------------------------------------------------------- the game's own music

local pc -- the player
local mgr -- the game's music manager
local scene -- what it plays for, as the game told it last
-- 1 the workshop, 2 the workshop when things get out of hand, 4 the reception, 5 the jeweller's bench. The others are 0 none,
-- 3 an auction, 6 the main menu and 7 the dream room: there the gramophone is silent and the game plays its own music.
local OURS = { [1] = true, [2] = true, [4] = true, [5] = true }
local HUSH = 0.03 -- The manager multiplies this twice, so nothing can be heard. With 0 the engine would end every piece at once.
local loud -- the manager's own value
local hushed = false

local function hush(dt, m) -- in every frame while the gramophone is in use; the first second fades
  m = m or mgr
  local g = m.GlobalVolumeMultiplier
  if g > HUSH * 1.01 then loud, m.GlobalVolumeMultiplier = g, HUSH end
  if not hushed then hushed = true; log("the game's own music goes quiet (it was at %.2f)", loud or 0) end
  for _, name in ipairs({ "AudioCompA", "AudioCompB" }) do
    local c = m[name]
    local v = alive(c) and c.VolumeMultiplier or 0
    if v > HUSH * 1.01 then
      v = v - (loud or 0.3) * dt
      c:SetVolumeMultiplier(v > HUSH * 1.01 and v or HUSH / 10)
    end
  end
end
-- soon: the game is about to start another piece itself
local function unhush(soon, m)
  m = m or mgr
  if not hushed or not alive(m) then return end
  hushed = false
  m.GlobalVolumeMultiplier = loud or 0.3
  if not soon then m:NextMusic() end
  log("the game's own music is back")
end

---------------------------------------------------------------- the deck: one record at a time

-- on: a record lies on it, and the game's own music is quiet. paused: by the player. now: that record. level: how loud it is
-- at this moment, which follows what is wanted. started: the engine has begun to play it. heard: for how many seconds.
-- length: how long it is, for the page. limit: the same if that is certain, then the record is taken off at the end.
local D = { on = false, paused = false, halted = false, started = false, level = 0, fails = 0 }
M.deck = D
local FLOOR = 0.002 -- never quite silent, see HUSH
local player, voice, wave -- the engine's player for files, what makes it heard, and the same for the game's pieces
local arrived = 0 -- since when this level is there

local function ours(now) return OURS[scene or now - arrived > 10 and 1 or 0] or false end
local function wanted() return kept.volume ^ 2 end

local P -- everything about the open page
local toast -- a line at the edge of the screen: text, and when it goes away
local function say(s, t) toast = { text = s, till = os.clock() + (t or 5) } end
local announce = function() end -- tells what is on now, see below

---------------------------------------------------------------- the player's own music app

-- Windows knows what is on in the music apps and passes play, pause, next and previous on to them: its own media controls
-- live on that. Lua cannot ask Windows, so link/link.dll does; its source lies beside it. Each of its functions is called
-- with 255 values, and the answer is how many of them come back. An app that Windows knows nothing about cannot be seen, but
-- link.dll reaches many of them with the media keys of a keyboard. Without that file the shop still goes quiet.
-- status: 0 nothing there, 1 paused, 2 playing. apps: how many there are. seen: the last one that was there
local A = { status = 0, name = "", by = "", id = "", far = 0, length = 0, at = 0, apps = 0 }
M.app = A
local PAD = {}
for i = 1, 255 do PAD[i] = true end
local link -- its functions; nil: not tried yet, false: it does not work here
-- what the apps are called by their makers, by a part of the name that Windows has for them. More are in texts.lua
local APPS = { spotify = "Spotify", applemusic = "Apple Music", foobar2000 = "foobar2000", chrome = "Chrome", msedge = "Edge", ["308046b0af4a39cb"] = "Firefox" }

local function connect()
  local out = {}
  for _, name in ipairs({ "look", "read", "play", "pause", "next", "previous", "toggle", "other", "folder" }) do
    local fn, why
    for _, dir in ipairs({ FILES, ROOT }) do
      fn, why = package.loadlib(dir:gsub("/", "\\") .. "link\\link.dll", "gramophone_" .. name)
      if fn then break end
    end
    if not fn then error(tostring(why):gsub("[^ -~]+", " "), 0) end -- Windows writes its errors in letters of its own
    out[name] = function() return select("#", fn(table.unpack(PAD))) end
  end
  link = out
  log("the link to the music app is there")
end
local function linked()
  if link == nil then
    link = false
    careful("link", connect)
  end
  return link
end
local function appName()
  local id = A.id:lower()
  for _, names in ipairs({ T.apps, APPS }) do for k, v in pairs(names) do if id:find(k, 1, true) then return v end end end
  return A.id:match("([^\\/!]+)%.[Ee][Xx][Ee]$") or T.app
end
local function played(now) -- for how long the song has been going on
  local far = A.far + (A.status == 2 and now - A.at or 0)
  return A.length > 0 and math.min(far, A.length) or far
end
local function tell(what) -- play or pause, only to an app that is there. toggle, next or previous, also without knowing any
  if not link then return end
  local now = os.clock()
  link[what]()
  if A.want ~= what then A.want = nil end
  log("music app: %s, %s", what, A.status > 0 and A.id or "by media key")
  A.again = now + 2 -- then we look whether the app has done it. Until then it is as if it had
  if what == "play" or what == "pause" then A.far, A.at, A.status = played(now), now, what == "play" and 2 or 1 end
end
local function resume() A.wish = os.clock() + 3 end -- play, as soon as it is known that the app is there and silent
local function another() -- the player means another app than the one that is shown. Without a link: try again to get one
  if link then link.other() else trial.again("link"); link, A.since = nil, os.clock() end
  A.seen, A.want = nil, nil
end
local function hear(now) -- the news: nine lines, byte by byte
  local out = {}
  repeat
    local b = link.read()
    out[#out + 1] = b > 0 and string.char(b) or nil
  until b == 0 or #out > 4000
  local status, far, length, name, by, id, step, said, apps = table.concat(out):match("^(%d)\n(%d+)\n(%d+)\n(.-)\n(.-)\n(.-)\n(%d)\n(%d+)\n(%d+)\n")
  if not status then return end
  if step ~= A.step then -- 3: Windows answers. 1: it is too old for this, or a part of it is missing. 2: it has it, but says nothing
    A.step = step
    if step == "3" then log("music app: Windows answers%s", status == "0" and ", no app shows up so far" or "")
    else log("music app: Windows gives no answer, step %s, error %08X", step, tonumber(said)) end
  end
  local new = name ~= A.name or by ~= A.by
  A.status, A.far, A.length, A.at, A.name, A.by, A.id, A.apps = tonumber(status), tonumber(far), tonumber(length), now, name, by, id, tonumber(apps)
  if A.status > 0 and A.seen ~= id then A.seen = id; log("music app: %s, one of %s", id, apps) end
  -- some apps write the words of the song where its name should be: not one after the other, please
  if new and name ~= "" and A.status == 2 and D.on and D.now and D.now.app and now - (A.told or -99) > 20 then A.told = now; announce(A) end
end
local function ask(now) -- a few times a second, while the page or the record wants to know
  if not linked() or now < (A.look or 0) then return end
  if not A.tried then A.tried = true; trial.begin("link", 12) end -- the whole of it has worked once when there is news
  if now - (A.look or -99) > 3 then A.since, A.counter, A.status = now, nil, 0 end
  A.look = now + 0.2
  local news = link.look()
  if news > 0 and not A.news then A.news = true; if trial.on.link then trial.on.link = now + 2 end end
  if now - A.since < 0.8 then return end -- it has slept until now and may only have old news
  if A.again and now > A.again then A.again, A.counter = nil, nil end
  if news > 0 and news ~= A.counter then A.counter = news; hear(now) end
  if A.wish then
    if A.status == 1 then tell("play") end
    if A.status > 0 or now > A.wish then A.wish = nil end
  end
  if A.want and now > A.due then -- play or pause, by the player's hand, and there was time enough for it
    if A.status == (A.want == "play" and 1 or 2) then log("music app: %s does not do it", A.id); say(T.appDeaf:format(appName()), 8) end
    A.want = nil
  end
end

-- Opens the folder for the player's songs. Lua cannot make it, link.dll can. Without that the main folder of the game opens,
-- and the page tells the player to make one there.
local byHand = false
local function openMine()
  if not mineThere and linked() then careful("folder", function() mineThere = link.folder() == 1 end) end
  byHand = not mineThere
  local where = (MAIN .. (mineThere and "MyMusic" or "")):gsub("\\", "/")
  log("opens the folder %s", where)
  find("/Script/Engine.Default__KismetSystemLibrary"):LaunchURL("file:///" .. where)
end

---------------------------------------------------------------- what makes the sound

local HERE = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 } }

-- a new component; setup is called before it begins to work
local function component(actor, class, setup)
  local c = actor:AddComponentByClass(find(class), false, HERE, true)
  if not alive(c) then error("could not create " .. class, 0) end
  if setup then setup(c) end
  actor:FinishAddComponent(c, false, HERE)
  return c
end
local function buildPlayer() -- for files
  local class = fetch(MUSIC_CLASS)
  local p = StaticConstructObject(find("/Script/MediaAssets.MediaPlayer"), mgr)
  if not alive(p) then error("could not create the player", 0) end
  p.PlayOnOpen, p.Loop = true, false
  voice = component(mgr, "/Script/MediaAssets.MediaSoundComponent", function(c)
    c.MediaPlayer, c.SoundClass, c.bIsUISound, c.bAllowSpatialization = p, class, true, false
  end)
  voice:SetMediaPlayer(p)
  voice:SetVolumeMultiplier(FLOOR)
  player = p
end
local function buildWave() -- for the game's pieces
  local class = fetch(MUSIC_CLASS)
  wave = component(mgr, "/Script/Engine.AudioComponent", function(c)
    c.bAutoActivate, c.bIsUISound, c.bAllowSpatialization, c.SoundClassOverride = false, true, false, class
  end)
end

local function sounding() -- does the engine play at the moment?
  if D.now.file then return player:IsPlaying() elseif D.now.sound then return wave:IsPlaying() end
  return true
end
local function volume(v)
  D.level = v
  if D.now.file then voice:SetVolumeMultiplier(math.max(v, FLOOR)) elseif D.now.sound then wave:SetVolumeMultiplier(math.max(v, FLOOR)) end
end
local function halt(on, now) -- stop the record where it is, or let it go on
  if D.halted == on then return end
  D.halted, D.look = on, now + 1 -- the engine needs a moment for it
  if D.now.file then if on then player:Pause() else player:Play() end
  elseif D.now.sound then wave:SetPaused(on)
  elseif not on then if A.held then A.held = false; resume() end
  elseif A.status == 2 then A.held = true; tell("pause") end
end
local function lift() -- take the record off
  if not D.now then return end
  if D.now.file and player then player:Close()
  elseif D.now.sound and wave then wave:SetPaused(false); wave:Stop()
  elseif D.now.app then A.held = false; if A.status == 2 then tell("pause") end end
  D.now, D.halted, D.started, D.level = nil, false, false, 0
end
local function openFile(file, by)
  player:SetDesiredPlayerName(FName(by))
  return player:OpenFile(file)
end
local LEFT = "the part for it is left out this time"
local function need(what, fn, ...) -- something without which the record cannot be played
  if trial.out[what] then
    if not D.chosen then error(LEFT, 0) end -- it is only the one from last time, or the next one
    trial.again(what)
  end
  return careful(what, fn, ...)
end
local function lower(r, now) -- and put another one on
  lift()
  D.now, D.began, D.heard, D.length, D.limit, D.quiet, D.reported, D.ask = r, now, 0, r.length, r.length, nil, false, 0
  local ok = true
  if r.file then
    if not player then need("player", buildPlayer) end
    if not player then error("there is no player for files", 0) end
    if not voice:IsPlaying() then voice:Start() end
    local by = PLAYABLE[r.file:match("%w*$"):lower()] or "None"
    if by == "None" then ok = openFile(r.file, by) else ok = need("mp3", openFile, r.file, by) end
  elseif r.sound then
    if not wave then need("wave", buildWave) end
    if not wave then error("there is no player for the game's pieces", 0) end
    local sound = fetch(r.sound)
    D.length, D.limit = sound.Duration, sound.Duration
    wave:SetSound(sound)
    wave:SetVolumeMultiplier(FLOOR)
    wave:Play(0.0)
  elseif D.chosen or A.held then A.held = false; resume() end -- but one from last time does not start the app by itself
  D.chosen = false
  log("record: %s (%s)%s", r.id, r.file or r.sound or "from another program", ok and "" or ", the engine does not take it")
  return ok
end

function M.play(shelf, r, byItself) -- otherwise the player has chosen the record
  D.on, D.paused, D.next, D.shelf, D.chosen = true, false, r, shelf, not byItself
  keep("shelf", shelf); keep("track", r.id); keep("on", true)
end
function M.stop() -- the game's own music comes back
  D.on, D.next = false, nil
  keep("on", false)
end
local function going() -- is there music from the gramophone, as far as we can know?
  if not D.on or D.paused then return false end
  local r = D.next or D.now
  return not (r and r.app and (A.status == 1 or A.status == 0 and A.seen))
end
-- Whose are the buttons, the app's or the records'? The app's while its own page is open, whatever the gramophone plays.
local function theirs() return P and P.shelf == "app" or D.on and D.shelf == "app" or false end
function M.toggle() -- the big button
  if theirs() then
    if A.status == 0 then tell("toggle") return end -- nobody knows if it plays
    A.want, A.due = A.status == 2 and "pause" or "play", os.clock() + 4
    if A.status == 2 or D.on and D.shelf == "app" then tell(A.want) else M.play("app", shelves.app[1]) end
    return
  end
  if D.on then D.paused = not D.paused return end
  if kept.shelf == "mine" and #shelves.mine == 0 then loadMine() end
  local shelf = #shelves[kept.shelf] > 0 and kept.shelf or #shelves.light > 0 and "light" or "game"
  local r = record(shelf, kept.track) or shelves[shelf][1]
  if r then M.play(shelf, r) end
end
-- the next record on the shelf, or with step = -1 the one before
local function skip(step, byItself)
  local shelf = D.shelf or kept.shelf
  local list = shelves[shelf]
  if #list == 0 then return M.stop() end
  local _, i = record(shelf, kept.track)
  if kept.mode == "shuffle" and step > 0 and #list > 1 then
    local n = math.random(i and #list - 1 or #list)
    i = i and n >= i and n + 1 or n
  else i = ((i or (step > 0 and 0 or 1)) + step - 1) % #list + 1 end
  M.play(shelf, list[i], byItself)
end
function M.skip(step) -- the two buttons beside it
  if not theirs() then return skip(step) end
  tell(step > 0 and "next" or "previous")
  if A.status > 0 and not (D.on and D.shelf == "app") then M.play("app", shelves.app[1]) end
end

local function failed(why)
  if why == LEFT then -- nothing is wrong with the record. Next time it goes on
    log("%s is not played: %s", D.now.id, why)
    D.on, D.next = false, nil
    lift()
    say(T.left:format(hotkey), 12)
    return
  end
  log("ERROR %s cannot be played: %s", D.now and D.now.id or "?", why)
  if D.now then D.now.bad = true end
  D.fails = D.fails + 1
  lift()
  if D.fails >= math.min(3, #shelves[D.shelf]) then
    D.fails = 0
    M.stop()
    say(T.broken, 10)
  else
    skip(1, true)
    say(T.skipped, 6)
  end
end

local function over(now) -- the engine has stopped
  if D.now.sound and D.limit and D.heard < D.limit - 3 then -- too early: it does so when nobody can hear anything
    D.look, D.began, D.quiet = now + 3, now, nil
    wave:Play(D.heard)
  elseif D.now.file and D.heard < 1 then failed("it ends at once")
  elseif kept.mode == "one" then D.next = D.now else skip(1, true) end
end
-- The engine knows how long one of the player's own songs is once it has opened it, but for some files that is only a guess.
local function measure(now)
  D.ask = now + 1
  careful("length", function()
    local far = member(player:GetPlaybackTimeRange(0), "max")
    if far > 0 and far < 36000 then D.length = far end
  end)
end
local function spin(now, dt, real)
  local here = ours(now)
  if not D.on then -- the record fades, then the game's own music comes back
    if D.now then
      volume(math.max(0, D.level - dt * 1.2 * math.max(wanted(), 0.05)))
      if D.level <= FLOOR then lift() end
    end
    if hushed and not D.now then unhush() end
    return
  end
  if here then hush(dt) end
  local go = here and not D.paused and not D.next
  local goal = go and not (D.now and D.now.app) and wanted() or 0
  if D.now and D.level ~= goal then
    local step = dt * math.max(wanted(), 0.05) / (D.next and 0.35 or 0.9)
    volume(D.level < goal and math.min(goal, D.level + step) or math.max(goal, D.level - step))
  end
  if D.next then
    if D.now and (D.level > FLOOR and not D.halted or now - D.began < 0.4) or not here or D.paused then return end -- not too many in a row
    local r = D.next
    D.next = nil
    local ok, took = pcall(lower, r, now)
    if not ok then failed(took) elseif not took then failed("the engine does not take it") elseif not r.app then announce(r) end
    return
  end
  if not D.now then
    if not here or D.paused then return end
    D.shelf = D.shelf or kept.shelf
    D.next = record(D.shelf, kept.track) or shelves[D.shelf][1]
    if not D.next then M.stop() end
    return
  end
  if go then halt(false, now) elseif D.level <= FLOOR then halt(true, now) return end
  if D.halted then return end
  if D.started then D.heard = D.heard + real end
  if D.now.app then D.started = true return end
  if now < (D.look or 0) then return end
  D.look = now + 0.1
  if sounding() then
    if not D.started then D.started, D.since = true, now end
    D.quiet = nil
    if D.limit and D.limit > 0 and D.heard > D.limit + 1 then over(now) return end -- a piece that would go round and round
    if D.now.file and not D.length and not next(trial.on) and now > D.ask and now - D.since < 30 then measure(now) end
    if not D.reported and now - D.since > 2 then
      D.reported, D.fails = true, 0
      if D.now.file then log("it plays: ready %s, heard %s", tostring(player:IsReady()), tostring(voice:IsPlaying())) end
    end
  elseif D.started then
    D.quiet = D.quiet or now
    if now - D.quiet > 0.3 then over(now) end
  elseif D.now.file and player:HasError() then failed("the engine reports an error")
  elseif now - D.began > 12 then failed("nothing happens") end
end

---------------------------------------------------------------- widgets

local function rgba(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local WHITE, GOLD, GREY = rgba(0.86, 0.82, 0.74), rgba(1, 0.70, 0.24), rgba(0.50, 0.47, 0.42)
local DARK, BRASS, CLEAR, GLOW = rgba(0.010, 0.008, 0.007, 0.95), rgba(0.30, 0.23, 0.13, 0.95), rgba(0, 0, 0, 0), rgba(1, 0.70, 0.30, 0.12)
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

-- add child to a box, button, border or scroll box; o: pad, h and v (alignment)
local function put(parent, child, o)
  local class, slot = className(parent), nil
  if class == "HorizontalBox" then slot = parent:AddChildToHorizontalBox(child)
  elseif class == "VerticalBox" then slot = parent:AddChildToVerticalBox(child)
  elseif class == "Overlay" then slot = parent:AddChildToOverlay(child)
  elseif class == "ScrollBox" then slot = parent:AddChild(child)
  else slot = parent:SetContent(child) end
  if not alive(slot) then error("could not fill " .. class, 0) end
  if o then
    if o.pad then slot:SetPadding(o.pad) end
    if o.h then slot:SetHorizontalAlignment(o.h) end
    if o.v then slot:SetVerticalAlignment(o.v) end
  end
  return slot
end

-- on a canvas: x, y, and the size, if it is not to be as big as what is in it
local function place(canvas, w, x, y, wide, high)
  local slot = canvas:AddChildToCanvas(w)
  if wide then slot:SetSize({ X = wide, Y = high }) else slot:SetAutoSize(true) end
  slot:SetPosition({ X = x, Y = y })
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
local function layer(order, visibility)
  if not alive(StaticFindObject(FRAME)) then LoadAsset(FRAME) end
  local host = find("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, find(FRAME), pc)
  if not alive(host) or not alive(host.WidgetTree) then error("could not create the layer", 0) end
  local canvas = construct("CanvasPanel", host.WidgetTree)
  host.WidgetTree.RootWidget = canvas
  canvas:SetVisibility(visibility)
  host:SetVisibility(visibility)
  host:AddToViewport(order)
  expire(host)
  return { host = host, canvas = canvas, look = 0, shown = {}, tints = {}, seen = {} }
end

-- A widget that is no longer on the screen is thrown away by the game within a minute, and using it after that
-- crashes. Everything of ours hangs on its layer, so look at that before touching anything else.
local function lost(U) return U and not (alive(U.host) and U.host:IsInViewport()) end
local function remove(U) if U and alive(U.host) then U.host:RemoveFromParent() end end

-- only touch a widget when something changed; U: the layer that remembers it; clicks: it is there for the mouse, too
local function set(U, tb, s) if U.shown[tb] ~= s then U.shown[tb] = s; tb:SetText(FText(s)) end end
local function tint(U, tb, c)
  if U.tints[tb] ~= c then U.tints[tb] = c; tb:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end
end
local function show(U, w, on, clicks)
  local how = not on and COLLAPSED or clicks and VISIBLE or NO_CLICKS
  if U.seen[w] ~= how then U.seen[w] = how; w:SetVisibility(how) end
end

-- When a button is clicked, it throws a small empty widget of its own out of a box where all of them are. So one look at that
-- box is enough for all buttons, and no click is missed, however short it was. The button gets a new widget for the next
-- click, the game may have thrown the old one away already.
local function listen(U, b)
  local flag = construct("SizeBox", U.flags)
  b.w.OnClicked:Add(flag, "RemoveFromParent")
  put(U.flags, flag)
  b.flag = flag:GetAddress()
  U.buttons[b.flag] = b
  U.count = U.flags:GetChildrenCount()
end
local function clicks(U)
  local n, there, hit = U.flags:GetChildrenCount(), {}, {}
  if n == U.count then return hit end
  for i = 0, n - 1 do there[U.flags:GetChildAt(i):GetAddress()] = true end
  for flag, b in pairs(U.buttons) do if not there[flag] then hit[#hit + 1] = b end end
  for _, b in ipairs(hit) do U.buttons[b.flag] = nil; listen(U, b) end
  U.count = U.flags:GetChildrenCount()
  return hit
end

-- a button; look: fill, line, over (the fill under the mouse), radius; act: what it does
local function button(U, outer, look, act)
  local b = { w = construct("Button", outer), act = act }
  local s = b.w.WidgetStyle
  local over, r = look.over or look.fill or GLOW, look.radius or 2
  paint(s.Normal, look.fill or CLEAR, look.line, 1, r)
  paint(s.Hovered, over, look.line or look.edge, 1, r)
  paint(s.Pressed, over, look.line and GOLD or look.edge, 1, r)
  paint(s.Disabled, CLEAR)
  s.NormalPadding, s.PressedPadding = pad(0, 0, 0, 0), pad(0, 0, 0, 0)
  b.w.IsFocusable = false -- the keyboard stays with the game
  if act then listen(U, b) end
  return b
end
-- with a word on it
local function word(U, outer, s, size, color, look, act, padding)
  local b = button(U, outer, look, act)
  b.text = text(b.w, size, color, "Medium", s)
  put(b.w, b.text, { pad = padding or pad(10, 3, 10, 4), h = CENTER, v = CENTER })
  return b
end

-- a picture of this mod; nothing if the engine cannot read it
local function picture(outer, file)
  return careful("picture", function()
    local t = find("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(pc, FILES .. "pictures/" .. file)
    if not alive(t) then error(file .. " cannot be read", 0) end
    local w = construct("Image", outer)
    w:SetBrushFromTexture(t, false)
    w:SetVisibility(NO_CLICKS)
    return w
  end)
end

---------------------------------------------------------------- the page: the turntable on the left, the records on the right

local W, H = 920, 560
local LIST = { x = 376, y = 78, w = 516, h = 416, row = 32, rows = 15 } -- rows: how many lines there are at a time
-- the turntable: where it is, the middle of the record, the size of its label, and what the arm turns around
local BOARD = { x = 28, y = 62, w = 320, h = 300, cx = 142, cy = 150, r = 122, label = 44, px = 286, py = 44 }
local ARM = { w = 60, h = 250, x = 30, y = 40, rest = 5, from = 15, to = 35 } -- the picture, its pivot, and the angles
local SPEED = 200 -- 33 1/3 turns a minute, in degrees per second
local LABELS = { rgba(0.42, 0.04, 0.03), rgba(0.03, 0.13, 0.22), rgba(0.05, 0.17, 0.09), rgba(0.25, 0.11, 0.02), rgba(0.16, 0.05, 0.20), rgba(0.30, 0.20, 0.06) }
local turn = 0 -- how fast the record turns at the moment
local function turning() -- the record
  if theirs() and A.status > 0 then return A.status == 2 end
  return D.now and not D.halted and going()
end

local function bar(outer, w, h, color) -- a filled rectangle
  local i = construct("Image", outer)
  paint(i.Brush, color, nil, 0, 1)
  i.Brush.ImageSize = { X = w, Y = h }
  i:SetVisibility(NO_CLICKS)
  return i
end
-- text that has to fit: what is too long ends with dots; align: 0 left, 1 middle, 2 right
local function line(U, x, y, wide, size, color, align, weight)
  local tb = text(U.sheet, size, color, weight)
  tb:SetTextOverflowPolicy(1)
  tb:SetJustification(align or 0)
  return tb, place(U.sheet, tb, x, y, wide, size * 2)
end

local function buildTurntable(U)
  local x, y = BOARD.x, BOARD.y
  local w = picture(U.sheet, "turntable.jpg")
  local function disc(r, color, edge) -- if there are no pictures
    place(U.sheet, box(U.sheet, color, edge, 1, r), x + BOARD.cx - r, y + BOARD.cy - r, r * 2, r * 2)
  end
  if w then place(U.sheet, w, x, y, BOARD.w, BOARD.h)
  else
    place(U.sheet, box(U.sheet, rgba(0.06, 0.03, 0.015), BRASS, 1, 6), x, y, BOARD.w, BOARD.h)
    for k = 0, 4 do disc(BOARD.r - k * 17, rgba(0.006, 0.006, 0.007), rgba(0.03, 0.03, 0.032)) end
  end
  local r = BOARD.label
  U.label, U.lines = picture(U.sheet, "label.png"), picture(U.sheet, "lines.png")
  for _, i in ipairs({ U.label or false, U.lines or false }) do if i then place(U.sheet, i, x + BOARD.cx - r, y + BOARD.cy - r, r * 2, r * 2) end end
  U.arm = picture(U.sheet, "arm.png")
  if U.arm then
    U.arm:SetRenderTransformPivot({ X = ARM.x / ARM.w, Y = ARM.y / ARM.h })
    place(U.sheet, U.arm, x + BOARD.px - ARM.x, y + BOARD.py - ARM.y, ARM.w, ARM.h)
  end
  U.angle, U.swing, U.labelOf = 0, ARM.rest, false
end

-- the buttons below the turntable: ◀ and ▶ with a bar are the record before and the next one
local function buildButtons(U)
  local S = U.sheet
  U.round = {}
  local function round(x, y, size, act, line)
    local b = button(U, S, { over = GLOW, line = line, edge = BRASS, radius = size / 2 }, act)
    place(S, b.w, x, y, size, size)
    local all = construct("Overlay", b.w)
    put(b.w, all, { h = CENTER, v = CENTER })
    table.insert(U.round, b.w)
    return all
  end
  local mid = BOARD.x + BOARD.w / 2
  for _, step in ipairs({ -1, 1 }) do
    local row = construct("HorizontalBox", S)
    local sign, stop = text(row, 13, WHITE, nil, step < 0 and "◀" or "▶"), bar(row, 2, 11, WHITE)
    put(row, step < 0 and stop or sign, { v = CENTER }); put(row, step < 0 and sign or stop, { v = CENTER })
    put(round(mid + step * 52 - 18, 456, 36, function() M.skip(step) end), row, { h = CENTER, v = CENTER })
  end
  local all = round(mid - 23, 451, 46, M.toggle, BRASS)
  local function bars(row, w, h) for k = 1, 2 do put(row, bar(row, w, h, GOLD), { v = CENTER, pad = pad(0, 0, k == 1 and w * 1.5 or 0, 0) }) end end
  -- both: play or pause, as on a keyboard, for an app that cannot be seen
  U.play, U.wait, U.both = text(all, 17, GOLD, nil, "▶"), construct("HorizontalBox", all), construct("HorizontalBox", all)
  bars(U.wait, 4, 16)
  put(U.both, text(U.both, 11, GOLD, nil, "▶"), { v = CENTER, pad = pad(0, 0, 3, 0) }); bars(U.both, 2, 11)
  for _, w in ipairs({ U.play, U.wait, U.both }) do put(all, w, { h = CENTER, v = CENTER }) end
  U.mode = word(U, S, T.modes[kept.mode], 11, GREY, { edge = BRASS }, function()
    for i, m in ipairs(MODES) do if m == kept.mode then keep("mode", MODES[i % #MODES + 1]) break end end
  end, pad(8, 3, 8, 4))
  place(S, U.mode.w, BOARD.x - 8, 461)
  U.stop = word(U, S, T.stop, 11, GREY, { edge = BRASS }, M.stop, pad(8, 3, 8, 4))
  place(S, U.stop.w, BOARD.x + BOARD.w + 8, 461):SetAlignment({ X = 1, Y = 0 })
end

local function buildVolume(U)
  local x, y = BOARD.x, 520
  U.loud, U.loudSlot = line(U, x, y - 9, 60, 11, GREY, 0, "Medium")
  U.percent = line(U, x + BOARD.w - 50, y - 9, 50, 11, GREY, 2, "Medium")
  U.fill = construct("ProgressBar", U.sheet)
  paint(U.fill.WidgetStyle.BackgroundImage, rgba(1, 1, 1, 0.10), nil, 0, 2)
  paint(U.fill.WidgetStyle.FillImage, BRASS, nil, 0, 2)
  U.fill:SetFillColorAndOpacity(rgba(1, 1, 1, 1))
  U.fill:SetVisibility(NO_CLICKS)
  place(U.sheet, U.fill, x + 70, y - 2, 196, 4)
  local s = construct("Slider", U.sheet)
  local style = s.WidgetStyle
  for _, n in ipairs({ "Normal", "Hovered", "Disabled" }) do
    paint(style[n .. "BarImage"], CLEAR)
    local thumb = style[n .. "ThumbImage"]
    paint(thumb, GOLD, DARK, 1, 6)
    thumb.ImageSize = { X = 12, Y = 12 }
  end
  s.IsFocusable = false
  s:SetValue(kept.volume)
  place(U.sheet, s, x + 64, y - 10, 208, 20)
  U.slider = s
end

local function choose(U, k) -- a click on line k
  local r = shelves[U.shelf][U.rows[k].i]
  if not r then return end
  if D.on and D.shelf == U.shelf and D.now and D.now.id == r.id and not D.next then M.toggle() return end
  r.bad = nil
  M.play(U.shelf, r)
end

local function buildList(U)
  local s = construct("ScrollBox", U.sheet)
  local b = s.WidgetBarStyle
  for _, n in ipairs({ "NormalThumbImage", "HoveredThumbImage", "DraggedThumbImage" }) do paint(b[n], BRASS, nil, 0, 3) end
  for _, n in ipairs({ "BackgroundImage", "TopSlotImage", "BottomSlotImage" }) do paint(b["Vertical" .. n], CLEAR) end
  for _, n in ipairs({ "TopShadowBrush", "BottomShadowBrush" }) do paint(s.WidgetStyle[n], CLEAR) end
  s.ScrollbarThickness = { X = 6, Y = 6 }
  s.bIsFocusable, s.AllowOverscroll, s.ConsumeMouseWheel = false, false, 1 -- the wheel never turns anything behind the page
  U.scroll, U.high = s, construct("SizeBox", s)
  U.paper = construct("CanvasPanel", U.high)
  put(U.high, U.paper); put(s, U.high)
  place(U.sheet, s, LIST.x, LIST.y, LIST.w, LIST.h)
  U.rows = {}
  for k = 1, LIST.rows do
    local r = button(U, U.paper, { radius = 3 }, function() choose(U, k) end)
    local row, first = construct("HorizontalBox", r.w), nil
    first = construct("SizeBox", row)
    first:SetWidthOverride(34)
    r.mark, r.name, r.by = text(first, 10, GREY, "Medium"), text(row, 13, WHITE), text(row, 10, GREY, "Medium")
    put(first, r.mark, { h = CENTER, v = CENTER })
    r.name:SetTextOverflowPolicy(1)
    put(row, first, { v = CENTER })
    put(row, r.name, { v = CENTER }):SetSize({ Value = 1, SizeRule = 1 }) -- as wide as there is room
    put(row, r.by, { v = CENTER, pad = pad(12, 0, 12, 0) })
    put(r.w, row, { h = FILL, v = FILL })
    r.slot = place(U.paper, r.w, 0, 0, LIST.w - 12, LIST.row)
    U.rows[k] = r
  end
end

-- instead of the list: some words, and for the music app two buttons
local function buildWords(U)
  local col = construct("VerticalBox", U.sheet)
  U.words, U.head, U.more = col, text(col, 15, WHITE), text(col, 11, GREY, "Medium")
  U.head:SetAutoWrapText(true); U.more:SetAutoWrapText(true)
  local row = construct("HorizontalBox", col)
  U.quiet = word(U, row, T.quiet, 13, GOLD, { line = BRASS, over = GLOW, radius = 3 }, function()
    if D.on and D.shelf == "app" then M.stop() else M.play("app", shelves.app[1]) end
  end, pad(18, 6, 18, 8))
  U.other = word(U, row, T.appOther, 11, GREY, { edge = BRASS }, another, pad(8, 3, 8, 4))
  put(col, U.head, { pad = pad(0, 0, 0, 8) }); put(col, U.more, { pad = pad(0, 0, 0, 22) }); put(col, row)
  put(row, U.quiet.w, { pad = pad(0, 0, 10, 0) }); put(row, U.other.w, { v = CENTER })
  place(U.sheet, col, LIST.x + 12, LIST.y + 26, LIST.w - 40, 300)
end

local function closePage()
  local U = P
  P = nil
  if not U then return end
  if U.cursor and alive(pc) then pc:SetCursorCase(false, FName(CASE)) end
  if lost(U) then return end
  if U.esc then try("Esc", function() find("/Script/GCMC.Default__EscInteractionLibrary"):UnregisterEscWindow(pc, U.host) end) end
  remove(U)
end

local function openPage()
  if P then return end
  keep("used", true)
  toast = nil
  local U = layer(40, NO_CLICKS_SELF)
  P = U
  U.shelf, U.buttons, U.count, U.opened = D.on and D.shelf or kept.shelf, {}, 0, os.clock()
  U.flags = construct("VerticalBox", U.canvas) -- see listen
  U.flags:SetVisibility(COLLAPSED)
  place(U.canvas, U.flags, 0, 0)
  local beside = button(U, U.canvas, { fill = rgba(0, 0, 0, 0.35) }, closePage) -- all of the screen: a click beside the page closes it
  local slot = U.canvas:AddChildToCanvas(beside.w)
  slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
  slot:SetOffsets(pad(0, 0, 0, 0))
  local frame = button(U, U.canvas, { fill = DARK, line = BRASS, radius = 6 }) -- a button, so that no click goes through it
  local size = construct("SizeBox", frame.w)
  U.sheet = construct("CanvasPanel", size)
  size:SetWidthOverride(W); size:SetHeightOverride(H)
  put(size, U.sheet); put(frame.w, size)
  slot = U.canvas:AddChildToCanvas(frame.w)
  slot:SetAnchors({ Minimum = { X = 0.5, Y = 0.5 }, Maximum = { X = 0.5, Y = 0.5 } })
  slot:SetAlignment({ X = 0.5, Y = 0.5 })
  slot:SetAutoSize(true)
  slot:SetPosition({ X = 0, Y = 0 })
  local S = U.sheet
  local inner = box(S, CLEAR, rgba(0.30, 0.23, 0.13, 0.35), 1, 4)
  inner:SetVisibility(NO_CLICKS)
  place(S, inner, 7, 7, W - 14, H - 14)
  place(S, text(S, 19, GOLD, nil, T.name), BOARD.x, 17)
  buildTurntable(U)
  U.name, U.by = line(U, BOARD.x, 374, BOARD.w, 15, WHITE, 1), line(U, BOARD.x, 400, BOARD.w, 11, GREY, 1, "Medium")
  U.bar = construct("ProgressBar", S)
  paint(U.bar.WidgetStyle.BackgroundImage, rgba(1, 1, 1, 0.08), nil, 0, 1)
  paint(U.bar.WidgetStyle.FillImage, GOLD, nil, 0, 1)
  U.bar:SetFillColorAndOpacity(rgba(1, 1, 1, 1))
  place(S, U.bar, BOARD.x, 428, BOARD.w, 3)
  U.at, U.all = line(U, BOARD.x, 433, 80, 10, GREY, 0, "Medium"), line(U, BOARD.x + BOARD.w - 80, 433, 80, 10, GREY, 2, "Medium")
  buildButtons(U)
  buildVolume(U)
  U.tabs = {}
  for i, id in ipairs(SHELVES) do
    local t = word(U, S, T.shelves[id], 13, GREY, { radius = 3 }, function() U.shelf = id end, pad(4, 2, 4, 4))
    place(S, t.w, LIST.x + (i - 1) * 114, 26, 110, 34)
    U.tabs[id] = t
  end
  U.under = place(S, bar(S, 110, 2, GOLD), LIST.x, 62, 110, 2)
  place(S, bar(S, LIST.w, 1, rgba(0.30, 0.23, 0.13, 0.6)), LIST.x, 64, LIST.w, 1)
  local x = word(U, S, "×", 17, GREY, { radius = 3 }, closePage, pad(0, 0, 0, 3))
  place(S, x.w, W - 58, 26, 30, 30)
  buildList(U)
  buildWords(U)
  U.foot, U.footSlot = line(U, LIST.x + 4, 511, LIST.w, 10, GREY, 0, "Medium")
  U.tools = construct("HorizontalBox", S)
  local again = word(U, U.tools, T.again, 11, GREY, { edge = BRASS }, function() loadMine() end)
  local folder = word(U, U.tools, T.folder, 11, WHITE, { line = BRASS, over = GLOW }, openMine)
  put(U.tools, again.w, { pad = pad(0, 0, 6, 0) }); put(U.tools, folder.w)
  place(S, U.tools, LIST.x + LIST.w, 504):SetAlignment({ X = 1, Y = 0 })
  pc:SetCursorCase(true, FName(CASE))
  U.cursor = true
  -- The game gives the Esc key to its topmost window. This page takes it without a word, so the pause menu stays away; it is
  -- closed below, where the key is heard. A function to call instead of nil would end the game: UE4SS 4.0.0 cannot hand one over.
  careful("Esc", function()
    find("/Script/GCMC.Default__EscInteractionLibrary"):RegisterEscWindow(pc, U.host, nil)
    U.esc = true
  end)
end

local function drawList(U, list)
  if U.drawn ~= list then
    U.drawn = list
    U.high:SetHeightOverride(math.max(1, #list) * LIST.row)
    U.scroll:ScrollToStart()
    for _, r in ipairs(U.rows) do r.i = nil end
  end
  local top = math.floor(U.scroll:GetScrollOffset() / LIST.row)
  local on = D.on and D.shelf == U.shelf and (D.next or D.now)
  for k = 1, #U.rows do
    local i = top + k
    local r, it = U.rows[(i - 1) % #U.rows + 1], list[i]
    show(U, r.w, it, true)
    if it then
      if r.i ~= i then r.i = i; r.slot:SetPosition({ X = 0, Y = (i - 1) * LIST.row }) end
      local this = on and on.id == it.id
      set(U, r.mark, this and "♪" or tostring(i)); tint(U, r.mark, this and GOLD or GREY)
      set(U, r.name, it.name); tint(U, r.name, this and GOLD or it.bad and GREY or WHITE)
      set(U, r.by, it.bad and T.bad or it.by)
    end
  end
end

-- the page of the music app as long as none shows up: why, and what the player can do
local function advice(on)
  if link and A.apps == 0 and (A.step or "3") == "3" then
    return on and T.appOnMore .. "\n" .. T.appSwitch or T.appNone .. "\n" .. T.appSwitch .. "\n" .. T.appWithout
  end
  local why = not link and (trial.out.link and T.appLeft or T.appBlocked) or A.apps > 0 and T.appChosen or T.appSilent
  return why .. (on and "\n" .. T.appOnMore or not link and "\n" .. T.appMore or why == T.appSilent and "\n" .. T.appWithout or "")
end

local function title(r) return r.name ~= "" and r.name .. (r.by ~= "" and " · " .. r.by or "") or appName() end
local function clock(s) return ("%d:%02d"):format(s // 60, math.floor(s % 60)) end

local function drawTurntable(U, now, dt, app)
  local on = turning()
  U.angle = (U.angle + turn * dt) % 360
  if turn > 0 then for _, w in ipairs({ U.label or false, U.lines or false }) do if w then w:SetRenderTransformAngle(U.angle) end end end
  local what = app and A.name or D.now
  if U.label and U.labelOf ~= what then
    U.labelOf = what
    local _, i = record(D.shelf or kept.shelf, D.now and D.now.id or kept.track)
    U.label:SetColorAndOpacity(LABELS[((app and #A.name or i or 1) - 1) % #LABELS + 1])
  end
  if U.arm then
    local far, all = app and played(now) or D.now and D.heard or 0, app and A.length or D.length or 0
    far = math.min(1, far / (all > 0 and all or 300))
    local goal = on and ARM.from + (ARM.to - ARM.from) * far or ARM.rest
    if math.abs(goal - U.swing) > 0.02 then
      local step = 40 * dt
      U.swing = U.swing + math.max(-step, math.min(step, goal - U.swing))
      U.arm:SetRenderTransformAngle(U.swing)
    end
  end
end

local function page(now, dt)
  local U = P
  if not U then return end
  if lost(U) then closePage() return end -- the game took it off
  if now >= U.look then U.look = now + 0.25; expire(U.host) end
  for _, b in ipairs(clicks(U)) do
    if b.act then try("click", b.act) end
    if P ~= U then return end
  end
  local v = U.slider:GetValue()
  if math.abs(v - (U.v or -1)) > 0.001 then
    U.v = v
    keep("volume", v)
    U.fill:SetPercent(v)
    set(U, U.percent, ("%d%%"):format(math.floor(v * 100 + 0.5)))
    if D.on and D.now and not (D.next or D.paused or D.halted) and D.level > FLOOR then volume(wanted()) end
  end
  if U.open ~= U.shelf then -- another shelf
    U.open = U.shelf
    if U.shelf == "mine" and now - mineAt > 5 then loadMine() end
    for i, id in ipairs(SHELVES) do
      tint(U, U.tabs[id].text, id == U.shelf and GOLD or GREY)
      if id == U.shelf then U.under:SetPosition({ X = LIST.x + (i - 1) * 114, Y = 62 }) end
    end
    U.footSlot:SetSize({ X = U.shelf == "mine" and 300 or LIST.w - 8, Y = 20 }) -- there it has two buttons beside it
  end
  local list, app, there = shelves[U.shelf], U.shelf == "app", A.status > 0
  local waits = not there and now - (A.since or link == false and -99 or now) < 1.5
  local empty = #list == 0
  show(U, U.scroll, not (app or empty), true)
  show(U, U.words, app or empty, true)
  show(U, U.quiet.w, app, true)
  show(U, U.tools, U.shelf == "mine", true)
  show(U, U.other.w, app and (link == false or A.apps > 0), true)
  if app then
    local on = D.on and D.shelf == "app"
    set(U, U.head, there and (on and T.appHere:format(appName()) or "♪ " .. title(A)) or on and T.appOn or T.appTitle)
    set(U, U.more, there and (on and T.appHereMore or T.appThere):format(appName()) or waits and T.appWait or advice(on))
    set(U, U.quiet.text, on and T.stop or there and T.appPlay or T.quiet)
    set(U, U.other.text, link == false and T.appAgain or T.appOther)
  elseif empty then set(U, U.head, T.empty[U.shelf]); set(U, U.more, U.shelf == "mine" and (not mineThere and (byHand or link == false) and T.howThere or T.how) or "")
  else drawList(U, list) end
  local s = toast and now < toast.till and toast.text
  set(U, U.foot, s or not (app or empty) and T.foot[U.shelf]:format(#list) or ""); tint(U, U.foot, s and GOLD or GREY)
  local r = D.on and (D.next or D.now)
  local other = theirs() -- the buttons are for the app, and so is all that is written above them
  local it, heard, length = r, D.heard, D.length or 0
  if other then
    it = { name = there and A.name ~= "" and A.name or appName(), by = there and A.by or link and not waits and T.appKeys or "" }
    heard, length = played(now), A.length
  end
  set(U, U.name, it and it.name or T.off); set(U, U.by, it and it.by or not it and T.offMore or "")
  set(U, U.mode.text, T.modes[kept.mode]); show(U, U.mode.w, not other, true)
  show(U, U.stop.w, D.on, true)
  for _, b in ipairs(U.round) do show(U, b, not other or link ~= false, true) end
  local sign = other and (A.status == 0 and U.both or A.status == 2 and U.wait) or not other and going() and U.wait or U.play
  for _, w in ipairs({ U.play, U.wait, U.both }) do show(U, w, w == sign) end
  if U.theirs ~= other then
    U.theirs = other
    set(U, U.loud, other and T.appVolume or T.volume); U.loudSlot:SetSize({ X = other and BOARD.w or 60, Y = 22 })
    for _, w in ipairs({ U.percent, U.fill }) do show(U, w, not other) end
    show(U, U.slider, not other, true)
  end
  local timed = other and there and length > 0 or not other and r and D.now == r
  set(U, U.at, timed and clock(heard) or ""); set(U, U.all, timed and length > 0 and clock(length) or "")
  local far = timed and length > 0 and math.floor(math.min(1, heard / length) * 320) or 0
  if U.far ~= far then U.far = far; U.bar:SetPercent(far / 320) end
  drawTurntable(U, now, dt, other)
end

-- the line at the edge of the screen, while the page is closed
local B
local function drawToast(now)
  if lost(B) then B = nil end
  local s = not P and toast and now < toast.till and toast.text
  if not s then
    if B then remove(B); B = nil end
    return
  end
  if not B then
    B = layer(5, NO_CLICKS)
    local w = box(B.canvas, DARK, BRASS, 1, 3, pad(14, 5, 14, 7))
    B.text = text(w, 13, GOLD)
    put(w, B.text)
    local slot = B.canvas:AddChildToCanvas(w)
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
    slot:SetAlignment({ X = 1, Y = 0 })
    slot:SetAutoSize(true)
    slot:SetPosition({ X = -26, Y = 92 })
  end
  if now >= B.look then B.look = now + 0.25; expire(B.host) end
  set(B, B.text, s)
end
announce = function(r) if not P then say("♪ " .. title(r)) end end

---------------------------------------------------------------- the gramophone in the workshop

-- The house has one, but it stands in the guests' hall, where the player cannot go. So another one of that make is put on the
-- empty cabinet by the wall, between the Ore Workbench and the Gem Faceting Table. It is a thing of the kind that can be
-- clicked, with the gramophone for its body, and the game itself shows the name and the frame around it. The record belongs to
-- that body and cannot turn, so a second one lies on it.
local CABINET = "/Game/AGCMC/Maps/Map_SL_1f.Map_SL_1f:PersistentLevel.StaticMeshActor_260"
local CABINET_MESH, BODY = "SM_ConsoleTable_Large", "/Game/AbandonedBar/Meshes/SM_Prop_Recordplayer.SM_Prop_Recordplayer"
local SPOT = { x = -41.1, y = -21.8, z = 95.5, yaw = 3, size = 0.82 } -- on it, measured from the cabinet's own place
local DISC = { x = 0, y = 5.10, z = 22.22, r = 14.42, corners = 48 } -- the second record, in the units of the body
local C -- what we have put there
local cabinetLook = 0 -- when to look for the cabinet again
local asked = false -- the player has clicked it

local function buildDisc(actor, material)
  -- first the question if the engine gets lists of points from here as they are
  local mean = find("/Script/Engine.Default__KismetMathLibrary"):GetVectorArrayAverage({ { X = 1, Y = 2, Z = 3 }, { X = 3, Y = 4, Z = 9 } })
  if mean.X ~= 2 or mean.Y ~= 3 or mean.Z ~= 6 then error("lists of points do not arrive", 0) end
  local points, faces, normals, places, sides = {}, {}, {}, {}, {}
  for k = 0, DISC.corners do -- 0: the middle
    local a = k * 2 * math.pi / DISC.corners
    local x, y = k > 0 and DISC.r * math.cos(a) or 0, k > 0 and DISC.r * math.sin(a) or 0
    points[k + 1], normals[k + 1] = { X = x, Y = y, Z = 0 }, { X = 0, Y = 0, Z = 1 }
    places[k + 1] = { X = 0.399647 - 0.006867 * y, Y = 0.683952 + 0.006865 * x } -- where that is in the picture of the gramophone
    sides[k + 1] = { TangentX = { X = 0, Y = -1, Z = 0 }, bFlipTangentY = false }
    if k > 0 then for _, p in ipairs({ 0, k % DISC.corners + 1, k }) do faces[#faces + 1] = p end end
  end
  local disc = component(actor, "/Script/ProceduralMeshComponent.ProceduralMeshComponent")
  disc:CreateMeshSection(0, points, faces, normals, places, {}, sides, false)
  disc:SetMaterial(0, material)
  disc:SetCollisionEnabled(0)
  disc:SetCastShadow(false)
  disc:K2_SetRelativeLocation({ X = DISC.x, Y = DISC.y, Z = DISC.z }, false, {}, true)
  local motor = component(actor, "/Script/Engine.RotatingMovementComponent", function(m) m.RotationRate = { Pitch = 0, Yaw = 0, Roll = 0 } end)
  motor:SetUpdatedComponent(disc)
  C.motor, C.turn = motor, 0
end

local listening = false -- for clicks
local function furnish(cabinet)
  local lib, class, shape = find("/Script/Engine.Default__GameplayStatics"), fetch(THING), fetch(BODY)
  find(THING .. ":Interact") -- without it nobody would hear of a click
  -- Not with RegisterHook: once that listens to a single blueprint function, UE4SS 4.0.0 gathers the names of every one that the
  -- game calls, and that happens all the time. This way it only looks whether the function is called "Interact".
  if not listening then
    RegisterCustomEvent("Interact", function(Self) if C and Self:get():GetAddress() == C.at then asked = true end end)
    listening = true
  end
  local at, yaw = cabinet:K2_GetActorLocation(), cabinet:K2_GetActorRotation().Yaw
  local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
  local place = { X = at.X + SPOT.x * cos - SPOT.y * sin, Y = at.Y + SPOT.x * sin + SPOT.y * cos, Z = at.Z + SPOT.z }
  local where = { Rotation = HERE.Rotation, Translation = place, Scale3D = { X = SPOT.size, Y = SPOT.size, Z = SPOT.size } }
  local a = lib:BeginDeferredActorSpawnFromClass(pc, class, where, 1, nil, 0)
  if not alive(a) then error("nothing can be put there", 0) end
  a["Interact Text"] = FText(T.name)
  a["Interact Text Relative Location"] = { X = 0, Y = 0, Z = 40 }
  lib:FinishSpawningActor(a, where, 0)
  C.actor, C.at = a, a:GetAddress()
  a:K2_SetActorLocationAndRotation(place, { Pitch = 0, Yaw = yaw + SPOT.yaw, Roll = 0 }, false, {}, true)
  local body, material = a["Button base"], shape:GetMaterial(0) -- so far that is a cube which nobody sees
  body:SetStaticMesh(shape)
  body:SetMaterial(0, material)
  body:SetCastShadow(true)
  body:SetVisibility(true, false)
  body:SetHiddenInGame(false, false)
  a:SetActorHiddenInGame(false)
  local is = a:K2_GetActorLocation()
  log("a gramophone stands in the workshop and can be clicked: at %.0f %.0f %.0f, turned %.0f, size %.2f, visible %s",
    is.X, is.Y, is.Z, a:K2_GetActorRotation().Yaw, a:GetActorScale3D().X, tostring(body:IsVisible()))
  return material
end

local function workshop(now)
  if not C and now >= cabinetLook then
    cabinetLook = now + 0.5
    local cabinet = StaticFindObject(CABINET) -- comes and goes with that part of the house
    local at = alive(cabinet) and cabinet:K2_GetActorLocation()
    if at and (at.X ~= 0 or at.Y ~= 0) then -- as long as that part is only being loaded, everything in it is at 0, 0, 0
      C = {} -- one try is enough
      local body = className(cabinet) == "StaticMeshActor" and cabinet.StaticMeshComponent
      local mesh = alive(body) and body.StaticMesh
      if alive(mesh) and mesh:GetFName():ToString() == CABINET_MESH then
        local material = careful("stand", furnish, cabinet)
        if material then careful("disc", buildDisc, C.actor, material) end
      else log("no gramophone in the workshop: this version of the game has something else where its cabinet was") end
    end
  end
  if C and C.motor and C.turn ~= turn then
    C.turn = turn
    C.motor.RotationRate = { Pitch = 0, Yaw = turn, Roll = 0 }
  end
end

---------------------------------------------------------------- every frame

-- is the player writing something, for example in the search box of the storage's filter?
local function typing()
  for _, class in ipairs({ "EditableTextBox", "EditableText" }) do
    for _, o in ipairs(FindAllOf(class) or {}) do if alive(o) and o:HasKeyboardFocus() then return true end end
  end
  return false
end

local pressed, escaped = false, nil -- the key of the gramophone; when Esc went down
local look, wordsLook, last = 0, 0, nil -- when to look for the player again, and for the language; the last frame
local hinted = false -- how to open the page has been said

local function arrive(now) -- in a level where the game plays music
  arrived = now
  if language() then fill() end
  D.on, D.paused, D.shelf = kept.on, false, kept.shelf
  if D.on and D.shelf == "mine" then loadMine() end
end

function M.tick()
  local now = os.clock()
  local real = now - (last or now)
  local dt = math.min(real, 0.1)
  last = now
  if A.tried and trial.on.link then ask(now) end
  trial.over(now)
  if now < look then return end
  if not alive(pc) then pc = first("BP_GCMCPlayerController_C") end
  if pc and not alive(mgr) then
    mgr = first(MANAGER)
    if mgr then arrive(now) end
  end
  if not pc or not mgr then look = now + 1 return end
  if now >= wordsLook then
    wordsLook = now + 1
    if language() then
      fill()
      D.now = D.now and record(D.shelf, D.now.id) or D.now
      closePage()
      if C and C.actor then C.actor["Interact Text"] = FText(T.name) end
    end
    if not kept.used and not hinted and now - arrived > 8 and ours(now) then hinted = true; say(T.hint:format(hotkey), 12) end
  end
  spin(now, dt, real)
  if D.on and D.shelf == "app" or P and P.shelf == "app" then ask(now) end
  local goal = turning() and SPEED or 0
  if turn ~= goal then turn = goal > turn and math.min(goal, turn + 220 * dt) or math.max(goal, turn - 160 * dt) end
  workshop(now)
  local here = ours(now)
  if trial.rest and here and now - arrived > 60 then -- it goes well without them, so they get one more try next time
    trial.rest = false
    for what, n in pairs(trial.parts) do if n == 2 then trial.parts[what], unsaved = 3, unsaved or now end end
  end
  if asked then log("the gramophone in the workshop was clicked") end
  if pressed or asked then
    if P then if pressed then closePage() end
    elseif here and alive(pc.Pawn) and (asked or not try("typing", typing)) then openPage() end
    pressed, asked = false, false
  end
  if escaped and now - escaped > 0.1 then escaped = nil; closePage() end -- by now the game has had its turn with the key
  if P and not here then closePage() end
  page(now, dt)
  drawToast(now)
  if unsaved and now - unsaved > 1 then saveKept() end
end

function M.state() return { page = P, toast = B, stand = C, scene = scene, hushed = hushed, turn = turn } end

---------------------------------------------------------------- start

loadOptions()
loadKept()
math.randomseed(os.time())
D.on = kept.on
do
  local function press() ExecuteInGameThread(function() pressed = true end) end
  RegisterKeyBind(Key[hotkey], press)
  for _, held in ipairs({ "SHIFT", "CONTROL", "ALT" }) do RegisterKeyBind(Key[hotkey], { ModifierKey[held] }, press) end
  RegisterKeyBind(Key.ESCAPE, function() ExecuteInGameThread(function() escaped = P and os.clock() or nil end) end)
end
-- The game's blueprints call this whenever other music is due. It is told before the game begins with it.
do
  local ok, err = pcall(RegisterHook, "/Script/GCMC.MusicMgr:SwitchScenario", function(...)
    try("scene", function(Self, Scenario)
      local m = Self:get()
      scene = Scenario:get()
      if not alive(m) or className(m) ~= MANAGER then return end
      log("the game wants music for %s", tostring(scene))
      if D.on and OURS[scene] then hush(0, m) else unhush(true, m) end
    end, ...)
  end, function() end)
  if not ok then log("cannot hear what the game plays for: %s", tostring(err)) end
end
RegisterLoadMapPreHook(function() -- everything from the old level is gone
  if D.now and D.now.app then pcall(halt, true, 0) end
  pc, mgr, scene, player, voice, wave, P, B, C, toast = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  hushed, turn, cabinetLook, asked, pressed, escaped = false, 0, 0, false, false, nil
  D.now, D.next, D.halted, D.started, D.level, D.fails, D.on = nil, nil, false, false, 0, 0, kept.on
end)
local failures = 0
LoopInGameThreadWithDelay(1, function()
  if failures >= 3 then return end
  local ok, err = pcall(M.tick)
  if ok then return end
  failures = failures + 1
  log("ERROR %s", tostring(err))
  pressed, asked = false, false
  pcall(closePage)
  look = os.clock() + 5
  if failures < 3 then return end
  toast = nil
  pcall(drawToast, 0)
  pcall(lift)
  pcall(unhush)
  pcall(trial.over, math.huge)
  log("off after 3 errors until the next start of the game")
end)
dofile(DIR .. "Scripts/workshop.lua")("Gramophone", log) -- a small thing that all of our mods do, see there
log("ready, version %s, the key is %s, last time: %s %s, %s", VERSION, hotkey, kept.shelf, kept.track, kept.on and "on" or "off")
return M
