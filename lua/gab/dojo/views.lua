-- The dashboard with every chapter, and the stats.
local M = {}

local ui = require("gab.dojo.ui")

local function dojo()
  return require("gab.dojo")
end

local function progress()
  return require("gab.dojo.progress")
end

---@return integer done, integer stars, integer drills
local function chapter_count(ch)
  local done, stars, drills = 0, 0, 0
  for _, ex in ipairs(ch.exercises) do
    local p = progress().get(ex.id)
    if not ex.lesson then
      drills = drills + 1
    end
    if p and p.done then
      done = done + 1
      stars = stars + (ex.lesson and 0 or (p.stars or 0))
    end
  end
  return done, stars, drills
end

local function totals()
  local t = { total = 0, done = 0, stars = 0, drills = 0 }
  for _, ch in ipairs(dojo().chapters()) do
    local d, s, dr = chapter_count(ch)
    t.total, t.done, t.stars, t.drills = t.total + #ch.exercises, t.done + d, t.stars + s, t.drills + dr
  end
  return t
end

local function exam_info(ch)
  if not dojo().has_exam(ch) then
    return ""
  end
  local e = progress().exam(ch.id)
  if e and e.passed then
    return "exam ✓"
  end
  return dojo().exam_open(ch) and "exam open" or ""
end

-- The belt chip and the line it sits on.
local function belt_line(b, prefix, suffix)
  local belt = dojo().belts[dojo().belt()]
  local chip, hl = ui.belt_chip(belt.name)
  b.add(prefix .. chip .. suffix, "DojoTitle", nil, { { #prefix, #prefix + #chip, hl } })
end

function M.dashboard()
  local d = dojo()
  local b = ui.builder()
  local t = totals()
  local due = progress().due(d.ids())
  local next_ex = d.next_exercise()
  local streak = progress().streak()
  local cursor = 1

  b.add("")
  belt_line(
    b,
    "  Dojo   ",
    ("   %d/%d done   ★ %d/%d   %d day%s in a row"):format(
      t.done,
      t.total,
      t.stars,
      t.drills * 3,
      streak,
      streak == 1 and "" or "s"
    )
  )
  b.add("  Learn this Neovim config by doing. Each exercise has a goal: reach it with the fewest keys.", "DojoDim")
  local today = progress().load().daily[require("gab.dojo.util").day()]
  b.add(
    (#due > 0 and ("  %d exercise%s to review: r"):format(#due, #due == 1 and "" or "s") or "  Nothing to review today")
      .. (today and "   ·   Daily practice done ✓" or "   ·   Daily practice: D"),
    #due > 0 and "DojoNext" or "DojoDim"
  )
  for _, ch in ipairs(d.chapters()) do
    local done = chapter_count(ch)
    local open = d.unlocked(ch)
    b.add("")
    b.add(
      ("  %2d  %-46s %3d/%-3d %s"):format(
        ch.index,
        ch.title .. " · " .. ch.about,
        done,
        #ch.exercises,
        open and exam_info(ch) or "locked"
      ),
      open and "DojoTitle" or "DojoLocked",
      ch
    )
    -- A closed chapter shows only its challenge, when it is open: passing it skips ahead.
    local shown = open and ch.exercises
      or vim.tbl_filter(function(ex)
        return ex.challenge and d.available(ex)
      end, ch.exercises)
    for _, ex in ipairs(shown) do
      local p = progress().get(ex.id)
      local mark, hl, info
      if p and p.done then
        mark, hl = "✓", "DojoDone"
        info = ex.lesson and "lesson" or ui.stars(p.stars or 0) .. (p.keys and ("  %d keys"):format(p.keys) or "")
      elseif ex == next_ex then
        mark, hl, info = "▸", "DojoNext", ex.lesson and "lesson" or "par " .. ex.par
      elseif d.available(ex) then
        mark, hl, info = "◦", nil, ex.lesson and "lesson" or "par " .. ex.par
      else
        mark, hl, info = "·", "DojoLocked", "locked"
      end
      local title = (ex.challenge and "Challenge: " or "") .. ex.title
      b.add(("       %s %-40s %s"):format(mark, title, info), hl, ex)
      if ex == next_ex then
        cursor = #b.text
      end
    end
  end
  b.add("")
  b.add("  ⏎ start   n next   r review   D daily   e exam   G ghost   K help", "DojoKey")
  b.add("  / find   s stats   k keys   l lab   R reset   q close  ", "DojoKey")

  local buf, win = ui.centered("dashboard", b, true, { cursorline = true })
  vim.api.nvim_win_set_cursor(win, { cursor, 0 })
  local function item()
    return b.items[vim.api.nvim_win_get_cursor(0)[1]]
  end
  local function close()
    ui.close_win("dashboard")
  end
  -- Closes the dashboard, then runs fn.
  local function act(keys, fn)
    ui.map(buf, keys, function()
      close()
      fn()
    end)
  end
  ui.map(buf, { "q", "<Esc>" }, close)
  ui.map(buf, { "<CR>" }, function()
    local it = item()
    if it and it.exercises then
      if not d.unlocked(it) then
        return vim.notify("Pass the challenge of the chapter before to open it.", vim.log.levels.WARN)
      end
      it = d.next_exercise(it) or it.exercises[1]
    end
    if not it then
      return
    end
    if not d.available(it) then
      return vim.notify(
        "Finish the exercise before it first, or pass the challenge of the chapter before.",
        vim.log.levels.WARN
      )
    end
    close()
    d.start(it.id)
  end)
  act({ "n" }, d.next)
  act({ "r" }, d.review)
  act({ "D" }, d.daily)
  ui.map(buf, { "e" }, function()
    local it = item()
    local ch = it and (it.exercises and it or it.chapter)
    if ch then
      close()
      d.exam(ch.id)
    end
  end)
  ui.map(buf, { "G" }, function()
    local it = item()
    if it and it.id then
      close()
      d.ghost(it.id)
    end
  end)
  ui.map(buf, { "K" }, function()
    local it = item()
    if it and it.id then
      d.help(it)
    end
  end)
  act({ "/" }, function()
    require("gab.dojo.pick").exercises()
  end)
  act({ "s" }, M.stats)
  act({ "k" }, function()
    require("gab.dojo.pick").keys()
  end)
  act({ "l" }, d.lab)
  ui.map(buf, { "R" }, function()
    local resume = require("gab.dojo.session").pause()
    vim.ui.select({ "Keep my progress", "Delete all my progress" }, { prompt = "Reset the dojo?" }, function(choice)
      resume()
      if choice == "Delete all my progress" then
        progress().reset()
        M.dashboard()
      end
    end)
  end)
end

local sparks = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

function M.stats()
  local d = dojo()
  local p = progress().load()
  local util = require("gab.dojo.util")
  local b = ui.builder()
  local t = totals()

  b.add("")
  belt_line(b, "  Stats   ", "")
  local belt = d.belt()
  local next_belt = d.belts[belt + 1]
  if next_belt then
    local parts = {}
    for _, id in ipairs(next_belt.chapters) do
      local ch = d.chapter(id)
      if ch and d.has_exam(ch) then
        parts[#parts + 1] = ch.title .. ((progress().exam(id) or {}).passed and " ✓" or "")
      end
    end
    b.add(("  Next: %s belt, with the exams of %s"):format(next_belt.name, table.concat(parts, ", ")), "DojoDim")
  else
    b.add("  Every belt is yours.", "DojoDone")
  end
  b.add("")
  local streak = progress().streak()
  b.add(
    ("  %d day%s in a row · %d runs · %s practised · %d/%d exercises · ★ %d/%d"):format(
      streak,
      streak == 1 and "" or "s",
      p.total.runs or 0,
      ui.clock(p.total.time or 0),
      t.done,
      t.total,
      t.stars,
      t.drills * 3
    )
  )
  b.add("")
  local counts, max = {}, 1
  local now = os.time()
  for i = 13, 0, -1 do
    local n = p.days[util.day(util.days_ago(now, i))] or 0
    counts[#counts + 1] = n
    max = math.max(max, n)
  end
  local line = vim.tbl_map(function(n)
    return n == 0 and "·" or sparks[math.max(1, math.ceil(n / max * #sparks))]
  end, counts)
  b.add("  Last 14 days  " .. table.concat(line), "DojoBar")
  b.add("")
  b.add("  Chapters", "DojoTitle")
  for _, ch in ipairs(d.chapters()) do
    local done, stars, drills = chapter_count(ch)
    local e = progress().exam(ch.id)
    local exam = e and e.passed and ("exam ✓ %s"):format(ui.clock(e.best)) or exam_info(ch)
    b.add(
      ("    %-10s %s %3d/%-3d ★ %3d/%-3d %s"):format(
        ch.title,
        ui.bar(done, #ch.exercises, 10),
        done,
        #ch.exercises,
        stars,
        drills * 3,
        exam
      ),
      d.unlocked(ch) and nil or "DojoLocked"
    )
  end
  local weak = {}
  for _, id in ipairs(d.ids()) do
    local ex, e = d.get(id), progress().get(id)
    local par = e and (e.par or ex.par)
    if e and e.done and not ex.lesson and e.keys and e.keys > par then
      weak[#weak + 1] = { ex = ex, over = e.keys / par, keys = e.keys, par = par }
    end
  end
  table.sort(weak, function(a, b2)
    return a.over > b2.over
  end)
  b.add("")
  b.add("  Most keys over par", "DojoTitle")
  if #weak == 0 then
    b.add("    None: every done exercise is at par.", "DojoDim")
  end
  for _, w in ipairs(vim.list_slice(weak, 1, 5)) do
    b.add(("    %-40s %d keys · par %d"):format(w.ex.title, w.keys, w.par), nil, w.ex)
  end
  b.add("")
  b.add("  ⏎ practise   d dashboard   q close  ", "DojoKey")
  local buf = ui.centered("stats", b, true, { cursorline = true })
  ui.map(buf, { "q", "<Esc>" }, function()
    ui.close_win("stats")
  end)
  ui.map(buf, { "d" }, function()
    ui.close_win("stats")
    M.dashboard()
  end)
  ui.map(buf, { "<CR>" }, function()
    local ex = b.items[vim.api.nvim_win_get_cursor(0)[1]]
    if ex then
      ui.close_win("stats")
      d.start(ex.id)
    end
  end)
end

return M
