-- Results per exercise, exams, practice days and ghosts, kept in the state directory between sessions.
local M = {}

-- Days until a done exercise comes back in the review, by box. A good run moves it one box up.
M.intervals = { 1, 3, 7, 14, 30, 60 }
M.history = 10

local data
local stamp

local function path()
  return vim.fn.stdpath("state") .. "/dojo.json"
end

local function file_stamp()
  local stat = vim.uv.fs_stat(path())
  return stat and ("%d.%d.%d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size) or ""
end

local function empty()
  return { exercises = {}, exams = {}, days = {}, daily = {}, ghosts = {}, total = { runs = 0, time = 0 } }
end

-- Reads the file again when another Neovim saved it, so a save does not drop the runs of the other.
function M.load()
  if data and stamp == file_stamp() then
    return data
  end
  stamp = file_stamp()
  data = empty()
  local file = io.open(path(), "r")
  if file then
    local ok, decoded = pcall(vim.json.decode, file:read("*a"))
    file:close()
    if ok and type(decoded) == "table" then
      for key, value in pairs(data) do
        if type(decoded[key]) ~= "table" then
          decoded[key] = value
        end
      end
      data = decoded
    end
  end
  return data
end

function M.save()
  vim.fn.mkdir(vim.fn.fnamemodify(path(), ":h"), "p")
  -- One temporary file per process: two Neovim instances can save at the same time.
  local tmp = ("%s.%d.tmp"):format(path(), vim.uv.os_getpid())
  local file = assert(io.open(tmp, "w"))
  file:write(vim.json.encode(data or M.load()))
  file:close()
  assert(vim.uv.fs_rename(tmp, path()))
  stamp = file_stamp()
end

---@return table?
function M.get(id)
  return M.load().exercises[id]
end

function M.done(id)
  local entry = M.get(id)
  return entry ~= nil and entry.done == true
end

---@class gab.dojo.Result
---@field stars integer
---@field keys integer
---@field par integer of the text of the run
---@field time number seconds
---@field helped boolean
---@field mode? string
---@field seed? integer
---@field lesson? boolean

---@class gab.dojo.Ghost
---@field seed? integer
---@field time number
---@field keys integer
---@field events { t: integer, k: integer, row?: integer, col?: integer, file?: string }[]

---@param result gab.dojo.Result
---@param ghost? gab.dojo.Ghost the timeline of this run
---@return { first: boolean, best: boolean, ghost: boolean } what the run improved
function M.record(id, result, ghost)
  local d = M.load()
  local entry = d.exercises[id] or {}
  d.exercises[id] = entry
  local improved = { first = not entry.done, best = false, ghost = false }
  local now = os.time()
  entry.done = true
  entry.runs = (entry.runs or 0) + 1
  entry.last = now
  local day = require("gab.dojo.util").day(now)
  d.days[day] = (d.days[day] or 0) + 1
  d.total.runs = (d.total.runs or 0) + 1
  d.total.time = (d.total.time or 0) + result.time
  entry.history = entry.history or {}
  table.insert(entry.history, 1, {
    t = now,
    keys = result.keys,
    par = result.par,
    time = result.time,
    stars = result.stars,
    helped = result.helped or nil,
    mode = result.mode,
  })
  entry.history = vim.list_slice(entry.history, 1, M.history)
  if result.lesson then
    entry.lesson = true
    M.save()
    return improved
  end
  if not result.helped then
    -- Each text has its own par, so compare the keys against the par of their run.
    local over = result.keys / result.par
    local best = entry.keys and entry.keys / (entry.par or result.par)
    improved.best = best ~= nil and (over < best or result.stars > (entry.stars or 0))
    if not best or over < best then
      entry.keys, entry.par = result.keys, result.par
    end
    entry.stars = math.max(entry.stars or 0, result.stars)
    entry.time = math.min(entry.time or math.huge, result.time)
    local old = d.ghosts[id]
    if ghost and (not old or ghost.time < old.time) then
      d.ghosts[id] = ghost
      improved.ghost = old ~= nil
    end
  end
  entry.stars = entry.stars or 0
  entry.box = result.stars >= 2 and math.min((entry.box or 0) + 1, #M.intervals) or 1
  entry.due = now + M.intervals[entry.box] * 86400
  M.save()
  return improved
end

---@return gab.dojo.Ghost?
function M.ghost(id)
  return M.load().ghosts[id]
end

---@param ids string[]
---@return string[] ids of the done exercises that are due, the oldest first
function M.due(ids, now)
  now = now or os.time()
  local due = vim.tbl_filter(function(id)
    local entry = M.get(id)
    return entry ~= nil and entry.done and not entry.lesson and (entry.due or 0) <= now
  end, ids)
  table.sort(due, function(a, b)
    return M.get(a).due < M.get(b).due
  end)
  return due
end

---@param chapter string
---@param passed boolean
---@param time number seconds
function M.record_exam(chapter, passed, time)
  local exams = M.load().exams
  local entry = exams[chapter] or { tries = 0 }
  exams[chapter] = entry
  entry.tries = entry.tries + 1
  entry.last = os.time()
  if passed then
    entry.passed = true
    entry.best = math.min(entry.best or math.huge, time)
  end
  M.save()
end

function M.exam(chapter)
  return M.load().exams[chapter]
end

function M.record_daily()
  M.load().daily[require("gab.dojo.util").day()] = true
  M.save()
end

-- Days in a row with practice, up to today; a streak stays alive until the end of the next day.
function M.streak(now)
  now = now or os.time()
  local days = M.load().days
  local day = require("gab.dojo.util").day
  local back = require("gab.dojo.util").days_ago
  local start = days[day(now)] and 0 or 1
  local n = 0
  while days[day(back(now, start + n))] do
    n = n + 1
  end
  return n
end

function M.reset()
  data = empty()
  M.save()
end

return M
