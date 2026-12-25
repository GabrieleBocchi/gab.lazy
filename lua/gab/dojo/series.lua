-- A row of exercises with one result at the end: an exam or a practice.
local M = {}

---@alias gab.dojo.SeriesKind "exam"|"daily"|"drill"

---@class gab.dojo.Series
---@field kind gab.dojo.SeriesKind
---@field items { id: string, seed?: integer }[]
---@field i integer
---@field results table<integer, gab.dojo.Result>
---@field chapter? gab.dojo.Chapter the chapter of an exam
---@field deadline? integer uv.now() at the end of the time of an exam
---@field limit? number seconds
---@field timer? uv.uv_timer_t ends the exam at the deadline
---@field start integer
---@field day string the day of the start: a practice of the day can end after midnight
---@field ended? "done"|"timeout"
---@field stop? integer uv.now() when the last item ended
---@field record? number seconds, the best time of the exam before this one

---@type gab.dojo.Series?
M.current = nil

-- A new text for each run, so the keys come from the head and not from memory.
function M.seed()
  return vim.uv.hrtime() % 1000000 + 1
end

-- Seconds for an exercise in an exam: time to read the goal, then a little more than two seconds a key.
---@param ex gab.dojo.Exercise
---@param par integer of the run
function M.item_time(ex, par)
  return 15 + 2.5 * par + (ex.slow or 0)
end

---@param items { id: string, seed?: integer }[]
function M.time_limit(items)
  local total = 0
  for _, item in ipairs(items) do
    local ex = require("gab.dojo").get(item.id)
    local run = require("gab.dojo.session").resolve(ex, item.seed)
    total = total + M.item_time(ex, run.par)
  end
  return math.ceil(total / 10) * 10
end

---@param kind gab.dojo.SeriesKind
---@param items { id: string, seed?: integer }[]
---@param opts? { chapter?: gab.dojo.Chapter, limit?: number }
function M.begin(kind, items, opts)
  opts = opts or {}
  M.cancel()
  M.current = {
    kind = kind,
    items = items,
    i = 0,
    results = {},
    chapter = opts.chapter,
    limit = opts.limit,
    start = vim.uv.now(),
    day = require("gab.dojo.util").day(),
  }
  if opts.limit then
    local s = M.current
    s.deadline = vim.uv.now() + opts.limit * 1000
    -- A timer of its own: the time also runs on the result of an item, between two exercises.
    s.timer = assert(vim.uv.new_timer())
    s.timer:start(
      opts.limit * 1000,
      0,
      vim.schedule_wrap(function()
        if M.current == s then
          M.timeout()
        end
      end)
    )
  end
  M.advance()
end

function M.advance()
  local s = M.current
  if not s then
    return
  end
  s.i = s.i + 1
  local item = s.items[s.i]
  if not item then
    return M.finish("done")
  end
  require("gab.dojo").start(item.id, { seed = item.seed, mode = s.kind, series = s })
end

-- The same item again, with the same text.
function M.retry()
  local s = M.current
  if s and s.kind ~= "exam" and s.items[s.i] then
    s.i = s.i - 1
    M.advance()
  end
end

-- Every item has a result: :Dojo next can skip an item.
---@param s gab.dojo.Series
function M.complete(s)
  for i = 1, #s.items do
    if not s.results[i] then
      return false
    end
  end
  return true
end

---@param s gab.dojo.Series
function M.passed(s)
  if s.ended ~= "done" then
    return false
  end
  for i = 1, #s.items do
    local r = s.results[i]
    if not r or r.helped or r.stars < 2 then
      return false
    end
  end
  return true
end

local function close_timer(s)
  if s.timer then
    s.timer:close()
    s.timer = nil
  end
end

-- The last item is done: the time of the series ends here, also when the user reads the result long.
---@param s gab.dojo.Series
function M.last_done(s)
  s.stop = vim.uv.now()
  close_timer(s)
end

---@param s gab.dojo.Series
---@param ended "done"|"timeout"
---@return number time seconds
local function record(s, ended)
  close_timer(s)
  s.ended = ended
  -- Without the time spent on the last result.
  local time = ((s.stop or vim.uv.now()) - s.start) / 1000
  local progress = require("gab.dojo.progress")
  if s.kind == "exam" then
    s.record = (progress.exam(s.chapter.id) or {}).best
    progress.record_exam(s.chapter.id, M.passed(s), time)
  elseif s.kind == "daily" and ended == "done" and M.complete(s) then
    progress.record_daily(s.day)
  end
  return time
end

function M.finish(ended)
  local s = M.current
  if not s then
    return
  end
  M.current = nil
  local time = record(s, ended)
  require("gab.dojo.session").stop()
  require("gab.dojo.ui").summary(s, time)
end

function M.timeout()
  M.finish("timeout")
end

-- A series that has the result of its last item is over, also when the user leaves it another way.
function M.cancel()
  local s = M.current
  M.current = nil
  if s and s.stop then
    record(s, "done")
  elseif s then
    close_timer(s)
  end
end

return M
