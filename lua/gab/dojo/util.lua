-- Small helpers for the exercises: a seeded random generator, key sequences and pickers.
local M = {}

-- The picker shows the results of its prompt: it filters only some ms after the last key, and a key
-- that closes it before then makes the filter fail.
---@param picker snacks.Picker
function M.settled(picker)
  -- The search of the finder, or the pattern of the matcher, takes the prompt only when the filter runs.
  local found = picker.opts.live and (picker.finder.filter or {}).search or picker.matcher.pattern
  return not picker:is_active() and found == vim.trim(picker.input:get())
end

---@class gab.dojo.Rng
---@field int fun(a: integer, b?: integer): integer from a to b, or from 1 to a
---@field pick fun(list: any[]): any
---@field shuffle fun(list: any[]): any[] a shuffled copy
---@field sample fun(list: any[], n: integer): any[] n different items

-- Park-Miller: the products stay below 2^53, so plain Lua numbers are exact.
---@param seed integer
---@return gab.dojo.Rng
function M.rng(seed)
  -- Spread the seed: the first number of a small seed is near 0, so seeds 1 and 2 would pick the same
  -- items. Seed 0 keeps state 1: the default texts come from it.
  local state = (math.floor(seed) % 2147483646 * 48271 % 2147483646) + 1
  local r = {}
  local function next_float()
    state = state * 16807 % 2147483647
    return (state - 1) / 2147483646
  end
  function r.int(a, b)
    if not b then
      a, b = 1, a
    end
    return a + math.floor(next_float() * (b - a + 1))
  end
  function r.pick(list)
    return list[r.int(#list)]
  end
  function r.shuffle(list)
    local out = vim.list_slice(list)
    for i = #out, 2, -1 do
      local j = r.int(i)
      out[i], out[j] = out[j], out[i]
    end
    return out
  end
  function r.sample(list, n)
    return vim.list_slice(r.shuffle(list), 1, n)
  end
  return r
end

---@param keys string keys in Vim notation, like "dw" or "<leader>ff"
---@return string[]
function M.split(keys)
  local out, i = {}, 1
  while i <= #keys do
    local special = keys:match("^<[^<>%s]+>", i)
    local token = special or keys:match("^[%z\1-\127\194-\244][\128-\191]*", i) or keys:sub(i, i)
    out[#out + 1] = token
    i = i + #token
  end
  return out
end

local function leader()
  return vim.fn.keytrans(vim.g.mapleader or "\\")
end

-- One spelling for each key, so that typed keys and solutions compare.
---@param keys string
---@return string[]
function M.tokens(keys)
  local out = {}
  for _, token in ipairs(M.split(keys)) do
    if token:lower() == "<leader>" then
      token = leader()
    elseif token:lower() == "<localleader>" then
      token = vim.fn.keytrans(vim.g.maplocalleader or "\\")
    end
    vim.list_extend(out, M.split(vim.fn.keytrans(vim.keycode(token))))
  end
  return out
end

-- The keys of a solution; a key that a function step computes shows as "…".
---@param steps gab.dojo.Step[]
---@return string[]
function M.solution_tokens(steps)
  local out = {}
  for _, step in ipairs(steps or {}) do
    if type(step) == "string" then
      vim.list_extend(out, M.tokens(step))
    elseif type(step) == "function" then
      out[#out + 1] = "…"
    end
  end
  return out
end

-- Marks the keys of a that are not in the longest common subsequence with b.
---@param a string[]
---@param b string[]
---@return boolean[] extra by index of a
---@return boolean[] missing by index of b
function M.diff(a, b)
  local function same(i, j)
    return a[i] == b[j] or b[j] == "…"
  end
  local len = {}
  for i = 1, #a + 1 do
    len[i] = {}
    for j = 1, #b + 1 do
      len[i][j] = 0
    end
  end
  for i = #a, 1, -1 do
    for j = #b, 1, -1 do
      len[i][j] = same(i, j) and len[i + 1][j + 1] + 1 or math.max(len[i + 1][j], len[i][j + 1])
    end
  end
  local extra, missing, i, j = {}, {}, 1, 1
  while i <= #a and j <= #b do
    if same(i, j) then
      i, j = i + 1, j + 1
    elseif len[i + 1][j] >= len[i][j + 1] then
      extra[i], i = true, i + 1
    else
      missing[j], j = true, j + 1
    end
  end
  for k = i, #a do
    extra[k] = true
  end
  for k = j, #b do
    missing[k] = true
  end
  return extra, missing
end

-- Noon, n calendar days before: a step of 86400 seconds skips or repeats a day at a DST change.
function M.days_ago(time, n)
  local d = os.date("*t", time)
  return os.time({ year = d.year, month = d.month, day = d.day - n, hour = 12 })
end

-- Pads text with spaces to width display cells: string.format counts bytes, and "·" has two.
function M.pad(text, width)
  return text .. (" "):rep(width - vim.fn.strdisplaywidth(text))
end

-- The local date, as the key of a day in the progress.
function M.day(time)
  return os.date("%Y-%m-%d", time or os.time())
end

return M
