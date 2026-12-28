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
--        need     = { {du=, dv=}, ... } new items that have to fit in as well, at the end if possible (optional),
--        layouts  = how many layouts to try, up to three times as many while nothing fits,
--        seed     = another number gives other layouts,
--        pause    = called after each of them, with the cost of the best one so far, nil while nothing fits; when it returns
--                   true, that is the result (all three optional) }
--   -> { placed = { [id] = {u=, v=, du=, dv=, turned=} }, need = { {u=, v=, du=, dv=}, ... }, cost=, layouts= }
--      or nil, reason
-- key: number, low values belong close to line 0. Items with equal keys may trade places over the whole stretch of lines
-- they share; among equal footprints the order of the list decides then.

local M = { BITS = 62 } -- cells that go into one number

-- What makes a layout worse, all in the same unit: one cell that lies one line away from where it should be.
local ORDER = 1 -- a cell away from its place in the wanted order
local DEPTH = 1.5 -- a cell farther out than necessary
local GAP = 3 -- a free cell between the items instead of behind them
local LOOSE = 1 -- a small piece without small neighbours
local MIXED = 0.25 -- a cell of a piece that lies crosswise to the others of its size
local JUMP = 1 -- a cell of a piece that was taken out of turn; keeps the order when the gain is not worth it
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

-- The same for lines that are too long for one number, as in the rooms of 80 x 55 cells that another mod makes: such a line
-- is several numbers, rows[k][u] is the k-th of line u.
local function findWide(rows, U, full, first, du, dv)
  local K, last = #full, M.BITS - 1
  for u = first, U - du do
    local after = 0 -- free cells of the next number: a piece may lie across
    for k = 0, K do
      local f, g = after, 0
      if k < K then
        local row = rows[k + 1]
        local used = row[u]
        for r = u + 1, u + du - 1 do used = used | row[r] end
        g = ~used & full[k + 1]
        after = g
      end
      for _ = 2, dv do f, g = f & (f >> 1 | g << last), g & g >> 1 end
      if f ~= 0 then return u, (k - 1) * M.BITS + low(f) end
    end
  end
end
local function fillWide(rows, u, v, du, dv)
  for k = v // M.BITS, (v + dv - 1) // M.BITS do
    local from, to = math.max(v - k * M.BITS, 0), math.min(v + dv - k * M.BITS, M.BITS)
    local row, m = rows[k + 1], ((1 << to - from) - 1) << from
    for r = u, u + du - 1 do row[r] = row[r] | m end
  end
end

function M.solve(o)
  local U, V = o.U, o.V
  assert(V >= 1 and U >= 1, "grid size out of range")
  local K, pause = (V - 1) // M.BITS + 1, o.pause or function() end -- K: numbers for one line, 1 in every room of the game
  local wide = K > 1
  local full, base, room = {}, {}, {} -- room: cells for items in the lines before this one
  for k = 1, K do
    full[k], base[k] = (1 << math.min(V - (k - 1) * M.BITS, M.BITS)) - 1, {}
    for u = 0, U - 1 do base[k][u] = 0 end
  end
  for _, c in ipairs(o.blocked or {}) do
    if c.u >= 0 and c.u < U and c.v >= 0 and c.v < V then
      local b = base[c.v // M.BITS + 1]
      b[c.u] = b[c.u] | 1 << c.v % M.BITS
    end
  end
  room[0] = 0
  for u = 0, U - 1 do
    room[u + 1] = room[u] + V
    for k = 1, K do room[u + 1] = room[u + 1] - ones(base[k][u]) end
  end

  local items, area = {}, 0
  for i, it in ipairs(o.items) do items[i] = { it = it, a = it.du, b = it.dv, key = it.key, seq = i, turn = o.turn } end
  for k, w in ipairs(o.need or {}) do items[#items + 1] = { a = w.du, b = w.dv, key = math.huge, seq = #items + 1, turn = true, new = k } end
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
      local id = (e.new and "new " or "") .. e.a .. "x" .. e.b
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
  local rows, small, beyond, count = {}, {}, {}, 0
  for k = 1, K do rows[k], small[k] = {}, {} end
  local rows1, small1 = rows[1], small[1]
  local look, grid, mask = find, rows1, full[1]
  if wide then look, grid, mask = findWide, rows, full end
  local function lay(seq, turn)
    count = count + 1
    for k = 1, K do
      local r, s, b = rows[k], small[k], base[k]
      for u = 0, U - 1 do r[u] = b[u]; s[u] = 0 end
    end
    for c = 1, C do local kind = list[c]; kind.used, kind.from1, kind.from2 = 0, 0, 0 end
    local failed, jumps, last, size = 0, 0, 0, 0 -- last, size: key and cells of the piece before
    for k = 1, n do
      local kind, t = list[seq[k]], turn[k]
      local a, b = kind.a, kind.b
      local u, v, du, dv
      -- cells only ever get filled, so the next piece of a kind cannot go before the last one
      if t ~= 2 or not kind.flips then
        u, v = look(grid, U, mask, kind.from1, a, b); du, dv = a, b
        kind.from1 = u or U
      end
      if kind.flips and t ~= 1 then
        local u2, v2 = look(grid, U, mask, kind.from2, b, a)
        kind.from2 = u2 or U
        if u2 and (not u or u2 + b < u + a or u2 + b == u + a and v2 < v) then u, v, du, dv = u2, v2, b, a end
      end
      if u then
        if wide then
          fillWide(rows, u, v, du, dv)
          if kind.area <= SMALL then fillWide(small, u, v, du, dv) end
        else
          local m = ((1 << dv) - 1) << v
          for r = u, u + du - 1 do rows1[r] = rows1[r] | m end
          if kind.area <= SMALL then for r = u, u + du - 1 do small1[r] = small1[r] | m end end
        end
        local s, q = kind.used, kind.slots
        q[s + 1], q[s + 2], q[s + 3], q[s + 4] = u, v, du, dv
        kind.used = s + 4
        local key = kind.items[s // 4 + 1].key
        if key < last then jumps = jumps + math.max(size, kind.area) end
        last, size = key, kind.area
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
    local gaps, lines, pieces, pairs_ = 0, 0, 0, 0
    for k = 1, K do beyond[k] = 0 end
    for u = U - 1, 0, -1 do
      local before = 0 -- all cells with an item farther along in this line
      for k = K, 1, -1 do
        local row, all = rows[k][u], full[k]
        local own = row & ~base[k][u]
        if own ~= 0 and lines == 0 then lines = u + 1 end
        beyond[k] = beyond[k] | own
        if before ~= 0 then before = all
        else before = own; for s = 0, 5 do before = before | before >> (1 << s) end end
        gaps = gaps + ones(~row & all & (beyond[k] | before))
        local m = small[k][u]
        if m ~= 0 then
          pieces = pieces + ones(m)
          local beside = k < K and small[k + 1][u] or 0 -- the first of its cells is the neighbour of the last one here
          pairs_ = pairs_ + ones(m & (m >> 1 | beside << M.BITS - 1)) + (u + 1 < U and ones(m & small[k][u + 1]) or 0)
        end
      end
    end
    local loose = pieces < 2 and 0 or math.max(0, 1 - pairs_ / (2 * pieces - 2 * math.sqrt(pieces))) * pieces
    return ORDER * far + DEPTH * deep + GAP * gaps + EDGE * V * lines + LOOSE * loose + MIXED * mixed + JUMP * jumps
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
  local state = 20261221 + (o.seed or 0)
  local function rnd(k) state = (state * 1103515245 + 12345) & 0x7fffffff; return (state >> 8) % k + 1 end

  -- the best of the plain orders, each with free, crosswise and lengthwise pieces
  local seq, turn, cost, left, enough
  for t = 0, 2 do
    local same = {}
    for k = 1, n do same[k] = t end
    for _, s in ipairs(starts) do
      if enough then break end
      local c, f = lay(s, same)
      if c and (not cost or c < cost) or not c and not cost and (not left or f < left) then seq, turn, cost, left = s, same, c, f end
      enough = pause(cost)
    end
  end
  -- then small changes: worse ones are taken now and then in the beginning, less and less towards the end
  local best, bestSeq, bestTurn = cost, seq, turn
  local tries = n > 1 and (o.layouts or 1200) or 0
  for e = 1, tries * 3 do
    if enough or e > tries and best then break end -- look longer only while nothing fits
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
    local take
    if c then take = not cost or c <= cost or rnd(100000) / 100000 < math.exp((cost - c) / (HEAT * math.max(0.01, 1 - e / tries)))
    else take = not cost and f <= left end
    if take then
      seq, turn, cost, left = s2, t2, c, f
      if c and (not best or c < best) then best, bestSeq, bestTurn = c, s2, t2 end
    end
    enough = pause(best)
  end
  if not best then return nil, "no layout found" end
  lay(bestSeq, bestTurn)

  local placed, new = {}, {}
  for c = 1, C do
    local kind = list[c]
    local slots = {}
    for s = 1, #kind.items do slots[s] = { u = kind.slots[s * 4 - 3], v = kind.slots[s * 4 - 2], du = kind.slots[s * 4 - 1], dv = kind.slots[s * 4] } end
    table.sort(slots, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.v < b.v end)
    for s, e in ipairs(kind.items) do
      local p = slots[s]
      if e.new then new[e.new] = p else p.turned = p.du ~= e.it.du; placed[e.it.id] = p end
    end
  end
  return { placed = placed, need = new, cost = best, layouts = count }
end

-- returns nil when the layout is legal, otherwise the reason it is not
function M.verify(o, r)
  local used, n = {}, 0
  for _, c in ipairs(o.blocked or {}) do used[c.u * o.V + c.v] = "blocked" end
  local function put(p, id)
    if p.u < 0 or p.v < 0 or p.u + p.du > o.U or p.v + p.dv > o.V then return "out of bounds: " .. id end
    for u = p.u, p.u + p.du - 1 do for v = p.v, p.v + p.dv - 1 do
      if used[u * o.V + v] then return "overlap at " .. u .. "," .. v end
      used[u * o.V + v] = id
    end end
  end
  for _, it in ipairs(o.items) do
    local p = r.placed[it.id]
    if not p then return "missing: " .. tostring(it.id) end
    n = n + 1
    local same, turned = p.du == it.du and p.dv == it.dv, p.du == it.dv and p.dv == it.du
    if not (p.turned and turned and o.turn or not p.turned and same) then return "size changed: " .. tostring(it.id) end
    local bad = put(p, tostring(it.id))
    if bad then return bad end
  end
  for k, w in ipairs(o.need or {}) do
    local p = r.need[k]
    if not p or not (p.du == w.du and p.dv == w.dv or p.du == w.dv and p.dv == w.du) then return "no place for new item " .. k end
    local bad = put(p, "new item " .. k)
    if bad then return bad end
  end
  local placed = 0
  for _ in pairs(r.placed) do placed = placed + 1 end
  if placed ~= n then return "item count mismatch" end
end

return M
