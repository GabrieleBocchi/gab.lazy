-- Results per exercise, exams, practice days and ghosts, kept in the state directory between sessions.
local M = {}

-- Days until a done exercise comes back in the review, by box.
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
    else
      -- The next save would replace the progress with an empty one: keep the file for the user.
      local bad = path() .. ".bad"
      vim.uv.fs_rename(path(), bad)
      vim.notify(("Dojo: the progress file is not valid. It is now %s."):format(bad), vim.log.levels.WARN)
      stamp = file_stamp()
    end
  end
  return data
end

function M.save()
  vim.fn.mkdir(vim.fn.fnamemodify(path(), ":h"), "p")
  -- One temporary file per process: two Neovim instances can save at the same time.
  local tmp = ("%s.%d.tmp"):format(path(), vim.uv.os_getpid())
  local file = assert(io.open(tmp, "w"))
  local ok, err = file:write(vim.json.encode(data or M.load()))
  local closed, close_err = file:close()
  -- A full disk leaves a short file: it must not replace the progress.
  if not ok or not closed then
    os.remove(tmp)
    error(err or close_err)
  end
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
---@field limit? number seconds that an exam gives to the run

---@class gab.dojo.Ghost
---@field seed? integer
---@field time number
---@field keys integer
---@field events { t: integer, k: integer, row?: integer, col?: integer, file?: string }[]

---@param result gab.dojo.Result
---@param ghost? gab.dojo.Ghost the timeline of this run
---@return { first: boolean, best: boolean } what the run improved
function M.record(id, result, ghost)
  local d = M.load()
  local entry = d.exercises[id] or {}
  d.exercises[id] = entry
  local improved = { first = not entry.done, best = false }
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
    end
  end
  entry.stars = entry.stars or 0
  -- Three stars move the exercise one box up, two when the run took half the time of an exam or less.
  -- Two stars, or a run slower than an exam, move it up to the box of three days at most, and keep a
  -- longer box. A poor run comes back tomorrow.
  local box = entry.box or 0
  local limit = result.limit
  if result.helped or result.stars <= 1 then
    box = 1
  elseif result.stars == 2 or (limit and result.time > limit) then
    box = math.max(box, math.min(box + 1, 2))
  else
    box = box + ((limit and result.time <= limit / 2) and 2 or 1)
  end
  entry.box = math.min(box, #M.intervals)
  -- From the start of the day: a run in the evening comes back in the morning.
  local date = os.date("*t", now)
  entry.due = os.time({ year = date.year, month = date.month, day = date.day + M.intervals[entry.box], hour = 0 })
  M.save()
  return improved
end

---@return gab.dojo.Ghost?
function M.ghost(id)
  return M.load().ghosts[id]
end

local function is_due(entry, now)
  return entry ~= nil and entry.done and not entry.lesson and (entry.due or 0) <= now
end

---@param ids string[]
---@return string[] ids of the done exercises that are due, the oldest first
function M.due(ids, now)
  now = now or os.time()
  local due = vim.tbl_filter(function(id)
    return is_due(M.get(id), now)
  end, ids)
  table.sort(due, function(a, b)
    return M.get(a).due < M.get(b).due
  end)
  return due
end

-- How weak an exercise is, from its last three runs: the missing stars and the keys over par.
---@return number 0 for runs at par with three stars
---@param par integer of the exercise, for a run that has no par of its own
function M.weakness(id, par)
  local runs = vim.list_slice((M.get(id) or {}).history or {}, 1, 3)
  local sum = 0
  for _, run in ipairs(runs) do
    sum = sum + (3 - (run.stars or 0)) + math.max(0, run.keys / math.max(run.par or par, 1) - 1)
  end
  return #runs > 0 and sum / #runs or 0
end

-- For the start screen of Neovim: it reads only the file, so it does not load the dojo.
---@return { streak: integer, due: integer }
function M.summary(now)
  now = now or os.time()
  local due = 0
  for _, entry in pairs(M.load().exercises) do
    if is_due(entry, now) then
      due = due + 1
    end
  end
  return { streak = M.streak(now), due = due }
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

---@param day string
function M.record_daily(day)
  M.load().daily[day] = true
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
