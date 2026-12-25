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

-- The chapters that the user opened or closed on the dashboard, by id. The others follow the next
-- exercise: only its chapter is open.
local open = {} ---@type table<string, boolean>
-- The item of the line of the practice.
local practice = {}

local function is_open(ch, next_ex)
  if open[ch.id] ~= nil then
    return open[ch.id]
  end
  return next_ex ~= nil and next_ex.chapter == ch
end

-- Tells what opens a locked chapter, or the exercise before ex.
local function locked(ch, ex)
  local d = dojo()
  if d.unlocked(ch) and ex then
    local before = ch.exercises[ex.index - 1]
    return vim.notify(("Finish %q first."):format(before.title), vim.log.levels.WARN)
  end
  local prev = d.chapters()[ch.index - 1]
  local challenge = vim.iter(prev.exercises):find(function(e)
    return e.challenge
  end)
  vim.notify(("Pass %q in %s to open %s."):format(challenge.title, prev.title, ch.title), vim.log.levels.WARN)
end

---@param at? table the chapter or exercise to put the cursor on
function M.dashboard(at)
  local d = dojo()
  local util = require("gab.dojo.util")
  local b = ui.builder()
  local t = totals()
  local next_ex = d.next_exercise()
  local streak = progress().streak()
  local cursor

  b.add("")
  belt_line(
    b,
    "  Dojo   ",
    ("   %d/%d done   ★ %d/%d"):format(t.done, t.total, t.stars, t.drills * 3)
      .. (streak > 0 and ("   %d day%s in a row"):format(streak, streak == 1 and "" or "s") or "")
  )
  b.add("  Learn this Neovim config by doing. Each exercise has a goal: reach it with the fewest keys.", "DojoDim")
  b.add("")
  local practice_row = #b.text + 1
  local items, daily = d.practice_items()
  local count = { review = 0, new = 0, weak = 0 }
  for _, it in ipairs(items) do
    count[it.kind] = count[it.kind] + 1
  end
  local kinds = {}
  for _, kind in ipairs({ { "review", "review" }, { "new", "new one" }, { "weak", "weak spot" } }) do
    local n = count[kind[1]]
    if n > 0 then
      kinds[#kinds + 1] = ("%d %s%s"):format(n, kind[2], n == 1 and "" or "s")
    end
  end
  local line
  if #items == 0 then
    line = daily and "Practice of the day: nothing to practise." or "Practice of the day done ✓"
  else
    line = ("%s: %d exercise%s (%s)."):format(
      daily and "Practice of the day" or "Practice of the day done ✓. More practice",
      #items,
      #items == 1 and "" or "s",
      table.concat(kinds, ", ")
    )
  end
  b.add("  p  " .. line, daily and #items > 0 and "DojoNext" or "DojoDim", practice)
  if next_ex then
    local keys = vim.list_slice(next_ex.keys or {}, 1, 3)
    b.add(
      ("  n  Next: %s%s"):format(next_ex.title, #keys > 0 and ("   " .. table.concat(keys, " ")) or ""),
      "DojoNext",
      next_ex
    )
  end
  local name_width = 0
  for _, ch in ipairs(d.chapters()) do
    name_width = math.max(name_width, vim.fn.strdisplaywidth(ch.title .. " · " .. ch.about))
  end
  for _, ch in ipairs(d.chapters()) do
    local done = chapter_count(ch)
    local unlocked = d.unlocked(ch)
    local expanded = unlocked and is_open(ch, next_ex)
    b.add("")
    b.add(
      ("  %s %2d  %s %3d/%-3d %s"):format(
        unlocked and (expanded and "▾" or "▸") or " ",
        ch.index,
        util.pad(ch.title .. " · " .. ch.about, name_width),
        done,
        #ch.exercises,
        unlocked and exam_info(ch) or "locked"
      ),
      unlocked and "DojoTitle" or "DojoLocked",
      ch
    )
    if at == ch then
      cursor = #b.text
    end
    -- A locked chapter shows only its challenge, when it is open: passing it skips ahead.
    local shown = expanded and ch.exercises
      or not unlocked and vim.tbl_filter(function(ex)
        return ex.challenge and d.available(ex)
      end, ch.exercises)
      or {}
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
      b.add(("         %s %s %s"):format(mark, util.pad(title, 40), info), hl, ex)
      if at == ex or (not at and ex == next_ex) then
        cursor = #b.text
      end
    end
  end
  b.add("")
  b.add("  ⏎ start   <Tab> open/close   e exam   K help", "DojoKey")
  b.add("  / find   s stats   L lab   q close", "DojoKey")

  local buf, win = ui.centered("dashboard", b, true, { cursorline = true })
  vim.api.nvim_win_set_cursor(win, { cursor or practice_row, 0 })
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
    if it == practice then
      close()
      return d.practice()
    end
    if it and it.exercises then
      if not d.unlocked(it) then
        return locked(it)
      end
      it = d.next_exercise(it) or it.exercises[1]
    end
    if not it then
      return
    end
    if not d.available(it) then
      return locked(it.chapter, it)
    end
    close()
    d.start(it.id)
  end)
  ui.map(buf, { "<Tab>" }, function()
    local it = item()
    local ch = it and (it.exercises and it or it.chapter)
    if ch and not d.unlocked(ch) then
      locked(ch)
    elseif ch then
      open[ch.id] = not is_open(ch, next_ex)
      M.dashboard(ch)
    end
  end)
  act({ "n" }, d.next)
  act({ "p" }, d.practice)
  ui.map(buf, { "e" }, function()
    local it = item()
    local ch = it and (it.exercises and it or it.chapter)
    if ch then
      close()
      d.exam(ch.id)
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
  act({ "L" }, d.lab)
end

local shades = { "░", "▒", "▓", "█" }
local weekdays = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

-- The practice days of the last weeks, one column a week, from Monday to Sunday.
local function calendar(b, weeks)
  local util = require("gab.dojo.util")
  local days = progress().load().days
  local now = os.time()
  local today = (os.date("*t", now).wday + 5) % 7
  local max = 1
  for back = 0, weeks * 7 - 1 do
    max = math.max(max, days[util.day(util.days_ago(now, back))] or 0)
  end
  for row = 0, 6 do
    local cells = {}
    for week = 0, weeks - 1 do
      local back = (weeks - 1 - week) * 7 + today - row
      local n = back >= 0 and days[util.day(util.days_ago(now, back))] or 0
      cells[#cells + 1] = back < 0 and " " or n == 0 and "·" or shades[math.max(1, math.ceil(n / max * #shades))]
    end
    b.add("    " .. weekdays[row + 1] .. "  " .. table.concat(cells, " "), "DojoBar")
  end
end

function M.stats()
  local d = dojo()
  local util = require("gab.dojo.util")
  local p = progress().load()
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
  b.add("  Practice days", "DojoTitle")
  calendar(b, 12)
  b.add("")
  b.add("  Chapters", "DojoTitle")
  for _, ch in ipairs(d.chapters()) do
    local done, stars, drills = chapter_count(ch)
    local e = progress().exam(ch.id)
    local exam = e
        and e.passed
        and ("exam ✓ %s · %d %s"):format(ui.clock(e.best), e.tries, e.tries == 1 and "try" or "tries")
      or exam_info(ch)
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
    local score = e and e.done and not ex.lesson and progress().weakness(id, ex.par) or 0
    if score > 0 then
      weak[#weak + 1] = { ex = ex, score = score, entry = e }
    end
  end
  table.sort(weak, function(a, b2)
    return a.score > b2.score
  end)
  b.add("")
  b.add("  Weak spots", "DojoTitle")
  if #weak == 0 then
    b.add(t.done > 0 and "    None: the last runs have three stars at par." or "    None yet.", "DojoDim")
  end
  for _, w in ipairs(vim.list_slice(weak, 1, 5)) do
    local runs = vim.tbl_map(function(run)
      return ui.stars(run.stars or 0)
    end, vim.list_slice(w.entry.history, 1, 3))
    b.add(("    %s last runs %s"):format(util.pad(w.ex.title, 40), table.concat(runs, " ")), nil, w.ex)
  end
  b.add("")
  b.add("  ⏎ start   / keys   R reset   d dashboard   q close", "DojoKey")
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
  ui.map(buf, { "/" }, function()
    ui.close_win("stats")
    require("gab.dojo.pick").keys()
  end)
  ui.map(buf, { "R" }, function()
    local resume = require("gab.dojo.session").pause()
    vim.ui.select({ "Keep my progress", "Delete all my progress" }, { prompt = "Reset the dojo?" }, function(choice)
      resume()
      if choice == "Delete all my progress" then
        progress().reset()
        M.stats()
      end
    end)
  end)
end

return M
