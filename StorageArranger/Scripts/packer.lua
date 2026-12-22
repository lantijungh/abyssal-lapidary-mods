-- Rectangle packer for a small grid. Pure Lua 5.4, no game access.
--
-- The grid is seen as U lines of V cells. Line 0 is the side that gets filled first; the caller maps lines and cells to
-- the game's axes. Like the game's own Auto-Sort, the packer takes the items in the wanted order and puts each one at
-- the first place where it fits. It then tries variations of that order and keeps the layout that is closest to the
-- order, has the fewest gaps between the items and ends in a clean edge. No space is set aside: what stays free lies behind the
-- last items.
--
-- solve{ U=, V=, items = { {id=, du=, dv=, key=}, ... }, blocked = { {u=, v=}, ... },
--        turn     = may items be turned by 90 degrees,
--        room     = a compact layout matters more than the order,
--        need     = { du=, dv= } a new item that has to fit in as well, at the end if possible (optional),
--        layouts  = how many layouts to try, up to three times as many while nothing fits,
--        pause    = called after each of them (both optional) }
--   -> { placed = { [id] = {u=, v=, du=, dv=, turned=} }, need = {u=, v=, du=, dv=}, cost=, layouts= }   or nil, reason
-- key: number, low values belong close to line 0. Items with equal keys may trade places over the whole stretch of lines
-- they share; among equal footprints the order of the list decides then.

local M = {}

-- What makes a layout worse, all in the same unit: one cell that lies one line away from where it should be.
local ORDER = 1 -- a cell away from its place in the wanted order
local DEPTH = 1.5 -- a cell farther out than necessary
local GAP = 3 -- a free cell between the items instead of behind them
local LOOSE = 1 -- a small piece without small neighbours
local MIXED = 0.25 -- a cell of a piece that lies crosswise to the others of its size
local JUMP = 2 -- a piece that was taken out of turn; keeps the order when the gain is not worth it
local EDGE = 1 -- a line that is in use, for each of its cells; keeps single pieces from sticking out
local HEAT = 2 -- how much worse a layout may get at first while the search looks around
local SMALL = 2 -- cells; pieces up to this size should lie next to each other

local function low(x) -- place of the lowest set bit
  local n = 0
  if x & 0xffffffff == 0 then x = x >> 32; n = 32 end
  if x & 0xffff == 0 then x = x >> 16; n = n + 16 end
  if x & 0xff == 0 then x = x >> 8; n = n + 8 end
  if x & 0xf == 0 then x = x >> 4; n = n + 4 end
  if x & 0x3 == 0 then x = x >> 2; n = n + 2 end
  if x & 0x1 == 0 then n = n + 1 end
  return n
end
local function ones(x) local n = 0; while x ~= 0 do x = x & (x - 1); n = n + 1 end; return n end

-- A long thin strip has many cells but takes no rock, so blocks count fully only from 4 cells width.
function M.usefulness(du, dv, V)
  local s, l = math.min(du, dv), math.max(du, dv)
  return du * dv * math.min(1, s / 4) * (1 + 0.04 * s / l) * (dv == V and s >= 3 and 1.06 or 1)
end

-- first place, counted from line 0, where du lines have dv free cells next to each other
local function find(rows, U, full, first, du, dv)
  for u = first, U - du do
    local used = rows[u]
    for r = u + 1, u + du - 1 do used = used | rows[r] end
    local f = ~used & full
    for _ = 2, dv do f = f & (f >> 1) end
    if f ~= 0 then return u, low(f) end
  end
end

-- the most useful empty rectangle; rows[u] has a bit set for every used cell of line u
function M.emptyBlock(rows, U, V)
  local full, best, bu, bv = (1 << V) - 1, 0, 0, 0
  for u0 = 0, U - 1 do
    local used = 0
    for u1 = u0, U - 1 do
      used = used | rows[u1]
      local f, run = ~used & full, 0
      if f == 0 then break end
      while f ~= 0 do f = f & (f >> 1); run = run + 1 end
      local s = M.usefulness(u1 - u0 + 1, run, V)
      if s > best then best, bu, bv = s, u1 - u0 + 1, run end
    end
  end
  return best, bu, bv
end

function M.solve(o)
  local U, V = o.U, o.V
  assert(V >= 1 and V <= 62 and U >= 1, "grid size out of range")
  local full, pause = (1 << V) - 1, o.pause or function() end
  local base, room = {}, {} -- room: cells for items in the lines before this one
  for u = 0, U - 1 do base[u] = 0 end
  for _, c in ipairs(o.blocked or {}) do
    if c.u >= 0 and c.u < U and c.v >= 0 and c.v < V then base[c.u] = base[c.u] | 1 << c.v end
  end
  room[0] = 0
  for u = 0, U - 1 do room[u + 1] = room[u] + V - ones(base[u]) end

  local items, area = {}, 0
  for i, it in ipairs(o.items) do items[i] = { it = it, a = it.du, b = it.dv, key = it.key, seq = i, turn = o.turn } end
  if o.need then items[#items + 1] = { a = o.need.du, b = o.need.dv, key = math.huge, seq = #items + 1, turn = true, new = true } end
  local n = #items
  for _, e in ipairs(items) do
    if e.turn and e.a < e.b then e.a, e.b = e.b, e.a end
    e.area = e.a * e.b
    area = area + e.area
  end
  if area > room[U] then return nil, "not enough free cells" end
  table.sort(items, function(x, y) if x.key ~= y.key then return x.key < y.key end return x.seq < y.seq end)

  -- the line, with a fraction, in which that many cells end when everything is filled up from line 0
  local at = 0
  local function line(cells)
    while at < U - 1 and room[at + 1] < cells do at = at + 1 end
    return at + (cells - room[at]) / math.max(1, room[at + 1] - room[at])
  end
  -- Pieces with the same footprint can trade places, so the search only decides where which footprint goes, and the
  -- wanted order is restored among equal footprints. lo..hi: the lines a piece would get in a perfectly sorted storage.
  local kinds, list, C = {}, {}, 0
  local i, before = 1, 0
  while i <= n do
    local j, sum = i, 0
    while j <= n and items[j].key == items[i].key do sum = sum + items[j].area; j = j + 1 end
    local lo, hi = line(before), line(before + sum)
    for k = i, j - 1 do
      local e = items[k]
      local id = e.new and "new" or e.a * 100 + e.b
      local kind = kinds[id]
      if not kind then
        C = C + 1
        kind = { no = C, a = e.a, b = e.b, area = e.area, flips = e.turn and e.a ~= e.b, items = {}, lo = {}, hi = {}, slots = {} }
        kinds[id], list[C] = kind, kind
      end
      e.kind = kind.no
      local s = #kind.items + 1
      kind.items[s], kind.lo[s], kind.hi[s] = e, lo, hi
    end
    before = before + sum
    i = j
  end

  -- Puts the footprints down in the given order; turn: 0 = whichever way ends closer to line 0, 1 = long side across the
  -- lines, 2 = along them. Returns the cost, or nothing and the area left over if they do not all fit.
  local rows, small, count = {}, {}, 0
  local function lay(seq, turn)
    count = count + 1
    for u = 0, U - 1 do rows[u] = base[u]; small[u] = 0 end
    for c = 1, C do local kind = list[c]; kind.used, kind.from1, kind.from2 = 0, 0, 0 end
    local failed, jumps, last = 0, 0, 0
    for k = 1, n do
      local kind, t = list[seq[k]], turn[k]
      local a, b = kind.a, kind.b
      local u, v, du, dv
      -- cells only ever get filled, so the next piece of a kind cannot go before the last one
      if t ~= 2 or not kind.flips then
        u, v = find(rows, U, full, kind.from1, a, b); du, dv = a, b
        kind.from1 = u or U
      end
      if kind.flips and t ~= 1 then
        local u2, v2 = find(rows, U, full, kind.from2, b, a)
        kind.from2 = u2 or U
        if u2 and (not u or u2 + b < u + a or u2 + b == u + a and v2 < v) then u, v, du, dv = u2, v2, b, a end
      end
      if u then
        local m = ((1 << dv) - 1) << v
        for r = u, u + du - 1 do rows[r] = rows[r] | m end
        if kind.area <= SMALL then for r = u, u + du - 1 do small[r] = small[r] | m end end
        local s, q = kind.used, kind.slots
        q[s + 1], q[s + 2], q[s + 3], q[s + 4] = u, v, du, dv
        kind.used = s + 4
        local key = kind.items[s // 4 + 1].key
        if key < last then jumps = jumps + 1 end
        last = key
      else failed = failed + kind.area end
    end
    if failed > 0 then return nil, failed end

    local far, deep, mixed = 0, 0, 0
    for c = 1, C do
      local kind = list[c]
      local q, lo, hi, w, along = kind.slots, kind.lo, kind.hi, kind.area, 0
      local n = #kind.items
      for s = 1, n do -- the middle of the piece, in lines; the place inside the line counts as a fraction
        local u, v, du, dv = q[s * 4 - 3], q[s * 4 - 2], q[s * 4 - 1], q[s * 4]
        local mid = u + du / 2 + (v + dv / 2) / V - 0.5
        if mid < lo[s] then far = far + (lo[s] - mid) * w elseif mid > hi[s] then far = far + (mid - hi[s]) * w end
        deep = deep + (u + du / 2) * w
        if dv > du then along = along + 1 end
      end
      if kind.flips then mixed = mixed + math.min(along, n - along) * w end
    end
    local gaps, lines, beyond, pieces, pairs_ = 0, 0, 0, 0, 0
    for u = U - 1, 0, -1 do
      local own = rows[u] & ~base[u]
      if own ~= 0 and lines == 0 then lines = u + 1 end
      beyond = beyond | own
      local before = own -- all cells with an item farther along in this line
      for s = 0, 5 do before = before | before >> (1 << s) end
      gaps = gaps + ones(~rows[u] & full & (beyond | before))
      local m = small[u]
      if m ~= 0 then
        pieces = pieces + ones(m)
        pairs_ = pairs_ + ones(m & (m >> 1)) + (u + 1 < U and ones(m & small[u + 1]) or 0)
      end
    end
    local loose = pieces < 2 and 0 or math.max(0, 1 - pairs_ / (2 * pieces - 2 * math.sqrt(pieces))) * pieces
    return ORDER * far + (o.room and 2 or 1) * (DEPTH * deep + GAP * gaps + EDGE * V * lines) + LOOSE * loose + MIXED * mixed + JUMP * jumps
  end

  local function sequence(first)
    local t = table.move(items, 1, n, 1, {})
    if first then
      table.sort(t, function(x, y)
        local p, q = first(x), first(y)
        if p ~= q then return p > q end
        if x.key ~= y.key then return x.key < y.key end
        return x.seq < y.seq
      end)
    end
    for k = 1, n do t[k] = t[k].kind end
    return t
  end
  local starts = {
    sequence(),
    sequence(function(e) return e.area end),
    sequence(function(e) return math.max(e.a, e.b) * 100 + math.min(e.a, e.b) end),
    sequence(function(e) return math.min(e.a, e.b) * 100 + math.max(e.a, e.b) end),
  }
  local state = 20261221
  local function rnd(k) state = (state * 1103515245 + 12345) & 0x7fffffff; return (state >> 8) % k + 1 end

  -- the best of the plain orders, each with free, crosswise and lengthwise pieces
  local seq, turn, cost, left
  for t = 0, 2 do
    local same = {}
    for k = 1, n do same[k] = t end
    for _, s in ipairs(starts) do
      local c, f = lay(s, same)
      pause()
      if c and (not cost or c < cost) or not c and not cost and (not left or f < left) then seq, turn, cost, left = s, same, c, f end
    end
  end
  -- then small changes: worse ones are taken now and then in the beginning, less and less towards the end
  local best, bestSeq, bestTurn = cost, seq, turn
  local tries = n > 1 and (o.layouts or 1200) or 0
  for e = 1, tries * 3 do
    if e > tries and best then break end -- look longer only while nothing fits
    local s2, t2 = table.move(seq, 1, n, 1, {}), table.move(turn, 1, n, 1, {})
    for _ = 1, rnd(3) do
      local a, b, what = rnd(n), rnd(n), rnd(6)
      if what == 1 then t2[a] = rnd(3) - 1
      else
        for _ = 1, 4 do if s2[a] ~= s2[b] then break end; b = rnd(n) end -- swapping equal footprints changes nothing
        if what <= 3 then s2[a], s2[b] = s2[b], s2[a]; t2[a], t2[b] = t2[b], t2[a]
        else table.insert(s2, b, table.remove(s2, a)); table.insert(t2, b, table.remove(t2, a)) end
      end
    end
    local c, f = lay(s2, t2)
    pause()
    local take
    if c then take = not cost or c <= cost or rnd(100000) / 100000 < math.exp((cost - c) / (HEAT * math.max(0.01, 1 - e / tries)))
    else take = not cost and f <= left end
    if take then
      seq, turn, cost, left = s2, t2, c, f
      if c and (not best or c < best) then best, bestSeq, bestTurn = c, s2, t2 end
    end
  end
  if not best then return nil, "no layout found" end
  lay(bestSeq, bestTurn)

  local placed, new = {}, nil
  for c = 1, C do
    local kind = list[c]
    local slots = {}
    for s = 1, #kind.items do slots[s] = { u = kind.slots[s * 4 - 3], v = kind.slots[s * 4 - 2], du = kind.slots[s * 4 - 1], dv = kind.slots[s * 4] } end
    table.sort(slots, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.v < b.v end)
    for s, e in ipairs(kind.items) do
      local p = slots[s]
      if e.new then new = p else p.turned = p.du ~= e.it.du; placed[e.it.id] = p end
    end
  end
  return { placed = placed, need = new, cost = best, layouts = count }
end

-- returns nil when the layout is legal, otherwise the reason it is not
function M.verify(o, r)
  local used, n = {}, 0
  for _, c in ipairs(o.blocked or {}) do used[c.u * o.V + c.v] = "blocked" end
  for _, it in ipairs(o.items) do
    local p = r.placed[it.id]
    if not p then return "missing: " .. tostring(it.id) end
    n = n + 1
    local same, turned = p.du == it.du and p.dv == it.dv, p.du == it.dv and p.dv == it.du
    if not (p.turned and turned and o.turn or not p.turned and same) then return "size changed: " .. tostring(it.id) end
    if p.u < 0 or p.v < 0 or p.u + p.du > o.U or p.v + p.dv > o.V then return "out of bounds: " .. tostring(it.id) end
    for u = p.u, p.u + p.du - 1 do for v = p.v, p.v + p.dv - 1 do
      if used[u * o.V + v] then return "overlap at " .. u .. "," .. v end
      used[u * o.V + v] = it.id
    end end
  end
  local p, w = r.need, o.need
  if w then
    if not p or not (p.du == w.du and p.dv == w.dv or p.du == w.dv and p.dv == w.du) then return "no place for the new item" end
    if p.u < 0 or p.v < 0 or p.u + p.du > o.U or p.v + p.dv > o.V then return "out of bounds: new item" end
    for u = p.u, p.u + p.du - 1 do for v = p.v, p.v + p.dv - 1 do if used[u * o.V + v] then return "overlap at " .. u .. "," .. v end end end
  end
  local placed = 0
  for _ in pairs(r.placed) do placed = placed + 1 end
  if placed ~= n then return "item count mismatch" end
end

return M
