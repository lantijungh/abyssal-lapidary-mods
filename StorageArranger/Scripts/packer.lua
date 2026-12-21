-- Rectangle packer for a small grid. Pure Lua 5.4, no game access.
--
-- The grid is seen as U lines of V cells. Line 0 is the side that gets filled first; the caller maps lines and cells to
-- the game's axes. The packer first reserves the most useful empty block at the far end, then places everything else
-- around it, close to the order the caller asked for.
--
-- solve{ U=, V=, items = { {id=, du=, dv=, key=}, ... }, blocked = { {u=, v=}, ... },
--        turn     = may items be turned by 90 degrees,
--        room     = the empty block matters more than the order,
--        need     = { du=, dv= } a new item that has to fit into the empty block (optional),
--        layouts  = how many layouts to try, pause = called after each of them (optional) }
--   -> { placed = { [id] = {u=, v=, du=, dv=, turned=} }, freeU=, freeV=, cost=, layouts= }   or nil, reason
-- key: number, low values belong close to line 0. Items with equal keys may trade places over the whole stretch of lines
-- they share; among equal footprints the order of the list decides then.

local M = {}

local ORDER, TOGETHER = 6, 0.5 -- how much sorting and keeping small pieces together count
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
  local U, V, n = o.U, o.V, #o.items
  assert(V >= 1 and V <= 62 and U >= 1, "grid size out of range")
  local full, pause = (1 << V) - 1, o.pause or function() end
  local base, free = {}, U * V
  for u = 0, U - 1 do base[u] = 0 end
  for _, c in ipairs(o.blocked or {}) do
    if c.u >= 0 and c.u < U and c.v >= 0 and c.v < V and base[c.u] >> c.v & 1 == 0 then base[c.u] = base[c.u] | 1 << c.v; free = free - 1 end
  end
  local area = 0
  for i, it in ipairs(o.items) do it.seq = i; area = area + it.du * it.dv end
  free = free - area
  if free < 0 or o.need and o.need.du * o.need.dv > free then return nil, "not enough free cells" end

  -- Pieces with the same footprint can trade places, so the search only decides where which footprint goes, and the
  -- wanted order is restored among equal footprints. lo..hi: the lines a piece would get in a perfectly sorted storage.
  local sorted = table.move(o.items, 1, n, 1, {})
  table.sort(sorted, function(a, b) if a.key ~= b.key then return a.key < b.key end return a.seq < b.seq end)
  local kinds, kindOf, C = {}, {}, 0
  local i, before = 1, 0
  while i <= n do
    local j, sum = i, 0
    while j <= n and sorted[j].key == sorted[i].key do sum = sum + sorted[j].du * sorted[j].dv; j = j + 1 end
    for k = i, j - 1 do
      local it = sorted[k]
      local a, b = it.du, it.dv
      if o.turn and a < b then a, b = b, a end
      local id = a * 100 + b
      local kind = kinds[id]
      if not kind then C = C + 1; kind = { no = C, a = a, b = b, area = a * b, flips = o.turn and a ~= b, items = {}, lo = {}, hi = {}, slots = {}, used = 0 }; kinds[id] = kind; kinds[C] = kind end
      kindOf[it] = C and kind.no
      local s = #kind.items + 1
      kind.items[s], kind.lo[s], kind.hi[s] = it, before / V, (before + sum) / V
    end
    before = before + sum
    i = j
  end
  local list = {}
  for c = 1, C do list[c] = kinds[c] end

  local function sequence(first)
    local t = table.move(o.items, 1, n, 1, {})
    table.sort(t, function(a, b)
      if first then local x, y = first(a), first(b); if x ~= y then return x > y end end
      if a.key ~= b.key then return a.key < b.key end
      return a.seq < b.seq
    end)
    for k = 1, n do t[k] = kindOf[t[k]] end
    return t
  end
  local starts = {
    sequence(function(a) return a.du * a.dv end),
    sequence(),
    sequence(function(a) return math.max(a.du, a.dv) * 100 + math.min(a.du, a.dv) end),
    sequence(function(a) return math.min(a.du, a.dv) * 100 + math.max(a.du, a.dv) end),
  }

  -- lays the footprints out in the given order; returns the cost, or nothing (and the area left over) if they do not fit
  local rows, small, count = {}, {}, 0
  local function lay(ground, seq, turn, strict)
    count = count + 1
    for u = 0, U - 1 do rows[u] = ground[u]; small[u] = 0 end
    for c = 1, C do list[c].used = 0 end
    local first, failed = 0, 0
    for k = 1, n do
      local kind, t = list[seq[k]], turn[k]
      local a, b = kind.a, kind.b
      while first < U and rows[first] == full do first = first + 1 end
      local u, v, du, dv
      if t ~= 2 or not kind.flips then u, v = find(rows, U, full, first, a, b); du, dv = a, b end
      if kind.flips and t ~= 1 then
        local u2, v2 = find(rows, U, full, first, b, a)
        if u2 and (not u or u2 + b < u + a or u2 + b == u + a and v2 < v) then u, v, du, dv = u2, v2, b, a end
      end
      if u then
        local m = ((1 << dv) - 1) << v
        for r = u, u + du - 1 do rows[r] = rows[r] | m end
        if kind.area <= SMALL then for r = u, u + du - 1 do small[r] = small[r] | m end end
        local s, q = kind.used, kind.slots
        q[s + 1], q[s + 2], q[s + 3], q[s + 4] = u, v, du, dv
        kind.used = s + 4
      else
        failed = failed + kind.area
        if strict then return nil, failed end
      end
    end
    if failed > 0 then return nil, failed end
    local far = 0
    for c = 1, C do
      local kind = list[c]
      local q, lo, hi, w = kind.slots, kind.lo, kind.hi, kind.area
      for s = 1, #kind.items do -- the middle of the piece, in lines; the place inside the line counts as a fraction
        local mid = q[s * 4 - 3] + q[s * 4 - 1] / 2 + (q[s * 4 - 2] + q[s * 4] / 2) / V - 0.5
        if mid < lo[s] then far = far + (lo[s] - mid) * w elseif mid > hi[s] then far = far + (mid - hi[s]) * w end
      end
    end
    local pieces, pairs_ = 0, 0
    for u = 0, U - 1 do
      local m = small[u]
      if m ~= 0 then
        pieces = pieces + ones(m)
        pairs_ = pairs_ + ones(m & (m >> 1)) + (u + 1 < U and ones(m & small[u + 1]) or 0)
      end
    end
    local scatter = pieces < 2 and 0 or 1 - math.min(1, pairs_ / math.max(1, 2 * pieces - 2 * math.sqrt(pieces)))
    return ORDER * far / math.max(1, area) / U + TOGETHER * scatter
  end

  -- what the empty block could look like, best first
  local shapes = {}
  for du = 1, U do
    for dv = 1, V do
      if du * dv <= free then
        local w = o.need
        local fits = not w or du >= w.du and dv >= w.dv or du >= w.dv and dv >= w.du
        if fits then shapes[#shapes + 1] = { du = du, dv = dv, use = M.usefulness(du, dv, V) } end
      end
    end
  end
  if not o.need then shapes[#shapes + 1] = { du = 0, dv = 0, use = 0 } end
  table.sort(shapes, function(a, b) if a.use ~= b.use then return a.use > b.use end return a.du < b.du end)

  -- where a block can be reserved: at the far end, in one of the two corners, or as far out as locked cells allow
  local function grounds(s)
    if s.du == 0 then return { base } end
    local out, m = {}, (1 << s.dv) - 1
    for u = U - s.du, 0, -1 do
      for k = 1, 2 do
        local v = k == 1 and V - s.dv or 0
        local clear = k == 1 or V > s.dv
        for r = u, u + s.du - 1 do if base[r] & (m << v) ~= 0 then clear = false end end
        if clear then
          local g = {}
          for r = 0, U - 1 do g[r] = r >= u and r < u + s.du and base[r] | (m << v) or base[r] end
          out[#out + 1] = g
        end
      end
      if #out > 0 then return out end
    end
    return out
  end

  local state = 20261221
  local function rnd(k) state = (state * 1103515245 + 12345) & 0x7fffffff; return (state >> 8) % k + 1 end
  local limit = o.layouts or 900
  local value = o.room and 2 or 0.6 -- what a bigger empty block is worth against a better order
  local enough = o.room and 0.98 or 0.88 -- blocks at least this useful, compared with the best one, are considered
  local none = {}
  for k = 1, n do none[k] = 0 end
  local best -- { total=, shape=, seq=, turn=, ground= }

  local function search(ground, shape, tries, from)
    local seq, turn, cost, left
    for _, s in ipairs(from and { from } or starts) do
      local t = from and from.turn or none
      if from then s = from.seq end
      local c, f = lay(ground, s, t, false)
      pause()
      if c and (not cost or c < cost) or not c and not cost and (not left or f < left) then seq, turn, cost, left = s, t, c, f end
      if n == 0 then break end
    end
    local top, topSeq, topTurn = cost, seq, turn
    for e = 1, n > 1 and tries or 0 do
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
      local c, f = lay(ground, s2, t2, cost ~= nil)
      pause()
      local take
      if c then take = not cost or c <= cost or rnd(100000) / 100000 < math.exp((cost - c) / math.max(1e-6, 0.012 * (1 - e / tries)))
      else take = not cost and f <= left end
      if take then
        seq, turn, cost, left = s2, t2, c, f
        if c and (not top or c < top) then top, topSeq, topTurn = c, s2, t2 end
      end
      if not top and e > 60 and left > 2 then break end -- hopeless, try the next block
    end
    if top then
      local total = top - value * shape.use / math.max(1, free)
      if not best or total < best.total then best = { total = total, cost = top, shape = shape, seq = topSeq, turn = topTurn, ground = ground } end
    end
    return top ~= nil
  end

  local found
  local function try(stop, tries)
    for _, s in ipairs(shapes) do
      if found and s.use < found * enough or count > limit * 0.75 and best or count > stop then break end
      for _, g in ipairs(grounds(s)) do
        if search(g, s, best and limit // 10 or tries) then found = found or s.use end
      end
    end
  end
  try(limit * 2, limit // 8)
  if not best and o.need then -- it only has to work: look longer at the smallest blocks
    table.sort(shapes, function(a, b) if a.du * a.dv ~= b.du * b.dv then return a.du * a.dv < b.du * b.dv end return a.du < b.du end)
    try(count + limit * 2, limit // 2)
  end
  if not best then return nil, "no layout found" end
  -- polish the winner with what is left of the budget
  search(best.ground, best.shape, math.max(limit // 5, limit - count), best)
  if not lay(best.ground, best.seq, best.turn, true) then return nil, "no layout found" end

  local placed, taken = {}, {}
  for u = 0, U - 1 do taken[u] = base[u] end
  for c = 1, C do
    local kind = list[c]
    local slots = {}
    for s = 1, #kind.items do slots[s] = { u = kind.slots[s * 4 - 3], v = kind.slots[s * 4 - 2], du = kind.slots[s * 4 - 1], dv = kind.slots[s * 4] } end
    table.sort(slots, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.v < b.v end)
    for s, it in ipairs(kind.items) do
      local p = slots[s]
      p.turned = p.du ~= it.du
      placed[it.id] = p
      for r = p.u, p.u + p.du - 1 do taken[r] = taken[r] | ((1 << p.dv) - 1) << p.v end
    end
  end
  local use, fu, fv = M.emptyBlock(taken, U, V)
  return { placed = placed, freeU = fu, freeV = fv, use = use, cost = best.cost, layouts = count }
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
  local placed = 0
  for _ in pairs(r.placed) do placed = placed + 1 end
  if placed ~= n then return "item count mismatch" end
end

return M
