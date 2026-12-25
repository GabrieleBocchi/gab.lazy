-- The floating windows of an exercise: the goal panel, the result and the end of a series.
local M = {}

local util = require("gab.dojo.util")

local ns = vim.api.nvim_create_namespace("gab_dojo_ui")
local wins = {} ---@type table<string, integer>
M.width = 46

local links = {
  DojoTitle = "Title",
  DojoDim = "Comment",
  DojoDone = "DiagnosticOk",
  DojoStar = "DiagnosticWarn",
  DojoKey = "Special",
  DojoNext = "Function",
  DojoLocked = "NonText",
  DojoTip = "DiagnosticInfo",
  DojoExtra = "DiagnosticError",
  DojoMissing = "DiagnosticOk",
  DojoBar = "DiagnosticInfo",
  DojoGhost = "IncSearch",
}

M.belt_colors = {
  White = { fg = "#1a1b26", bg = "#e6e6e6" },
  Yellow = { fg = "#1a1b26", bg = "#e0af68" },
  Orange = { fg = "#1a1b26", bg = "#ff9e64" },
  Green = { fg = "#1a1b26", bg = "#9ece6a" },
  Blue = { fg = "#1a1b26", bg = "#7aa2f7" },
  Brown = { fg = "#f0e6dc", bg = "#8b5a2b" },
  Black = { fg = "#e6e6e6", bg = "#101010" },
}
local function highlights()
  for name, link in pairs(links) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
  for name, color in pairs(M.belt_colors) do
    vim.api.nvim_set_hl(0, "DojoBelt" .. name, { fg = color.fg, bg = color.bg, bold = true, default = true })
  end
end
highlights()
-- :colorscheme clears every highlight group.
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("gab_dojo_ui", { clear = true }),
  callback = highlights,
})

---@class gab.dojo.Lines
---@field text string[]
---@field hl table<integer, string>
---@field marks table<integer, { [1]: integer, [2]: integer, [3]: string }[]>
---@field items table<integer, any>
function M.builder()
  local b = { text = {}, hl = {}, marks = {}, items = {} }
  ---@param marks? { [1]: integer, [2]: integer, [3]: string }[] byte ranges, from 0, with a highlight
  function b.add(text, hl, item, marks)
    b.text[#b.text + 1] = text
    b.hl[#b.text] = hl
    b.items[#b.text] = item
    b.marks[#b.text] = marks
  end
  function b.wrap(text, width, hl, indent)
    indent = indent or " "
    local line = ""
    for word in text:gmatch("%S+") do
      if line ~= "" and vim.fn.strdisplaywidth(line .. " " .. word) > width then
        b.add(indent .. line, hl)
        line = word
      else
        line = line == "" and word or line .. " " .. word
      end
    end
    if line ~= "" then
      b.add(indent .. line, hl)
    end
  end
  -- Keys on one or more lines; flags[i] gives a highlight to key i.
  function b.keys(label, tokens, flags, width, hl)
    local pad = (" "):rep(#label)
    local line, marks = label, {}
    local function flush()
      b.add(line, hl, nil, marks)
      line, marks = pad, {}
    end
    for i, token in ipairs(tokens) do
      if #line > #pad and vim.fn.strdisplaywidth(line .. " " .. token) > width then
        flush()
      end
      if #line > #pad then
        line = line .. " "
      end
      if flags and flags[i] then
        marks[#marks + 1] = { #line, #line + #token, flags[i] }
      end
      line = line .. token
    end
    if #tokens == 0 then
      line = line .. "-"
    end
    flush()
  end
  return b
end

function M.render(buf, b)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, b.text)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for row, hl in pairs(b.hl) do
    vim.api.nvim_buf_set_extmark(buf, ns, row - 1, 0, { line_hl_group = hl })
  end
  for row, marks in pairs(b.marks) do
    for _, m in ipairs(marks) do
      vim.api.nvim_buf_set_extmark(buf, ns, row - 1, m[1], { end_col = m[2], hl_group = m[3], priority = 200 })
    end
  end
end

local function width_of(b)
  local w = 0
  for _, line in ipairs(b.text) do
    w = math.max(w, vim.fn.strdisplaywidth(line))
  end
  return w + 1
end

local function scratch()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "dojo"
  return buf
end

function M.owns(win)
  return vim.tbl_contains(vim.tbl_values(wins), win)
end

function M.close_win(name)
  local win = wins[name]
  wins[name] = nil
  if win and vim.api.nvim_win_is_valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
end

function M.close()
  M.close_win("panel")
  M.close_win("result")
end

function M.stars(n)
  return ("★"):rep(n) .. ("☆"):rep(3 - n)
end

function M.clock(seconds)
  seconds = math.max(0, seconds)
  return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- A bar of width cells, filled for the part done of total.
function M.bar(done, total, width)
  local full = total > 0 and math.floor(width * math.min(done, total) / total + 0.5) or 0
  return ("▰"):rep(full) .. ("▱"):rep(width - full)
end

---@param name string
function M.belt_chip(name)
  return (" %s belt "):format(name), "DojoBelt" .. name
end

local function tag(s)
  local se = s.series
  if s.mode == "exam" and se then
    return ("exam %d/%d"):format(se.i, #se.items)
  elseif s.mode == "daily" and se then
    return ("practice %d/%d"):format(se.i, #se.items)
  elseif s.mode == "drill" and se then
    return ("more practice %d/%d"):format(se.i, #se.items)
  elseif s.mode == "ghost" then
    return "ghost race"
  end
end

---@param s gab.dojo.Session
local function panel_lines(s)
  local ex = s.ex
  local width = M.width
  local b = M.builder()
  if ex.lab then
    b.add(" Lab", "DojoTitle")
    b.wrap(ex.goal, width - 2)
    b.add("")
    b.add(" <leader>h  reset, dashboard, quit", "DojoDim")
    return b
  end
  local head = ("%s · %d/%d"):format(ex.chapter.title, ex.index, #ex.chapter.exercises)
  if ex.challenge then
    head = head .. " · challenge"
  end
  if ex.lesson then
    head = head .. " · lesson"
  end
  local t = tag(s)
  b.wrap(head .. (t and " · " .. t or ""), width - 2, "DojoDim")
  b.add(" " .. ex.title, "DojoTitle")
  b.wrap(s.run.goal, width - 2)
  for i = 1, s.hints do
    b.wrap("Hint: " .. s.run.hints[i], width - 2, "DojoKey")
  end
  b.add("")
  if s.watching then
    local shown = s.shown
    local first = math.max(1, #shown - 11)
    local last = vim.list_slice(shown, first)
    local flags = { [#last] = "DojoKey" }
    b.keys(" Watching: ", last, flags, width - 1, "DojoDim")
  elseif s.done then
    b.add(" ✓ Done", "DojoDone")
  elseif ex.lesson then
    b.wrap("Try the keys, then mark the lesson as done with <leader>h.", width - 2, "DojoDim")
  else
    b.add((" Keys %d · par %d · %s"):format(s.keys, s.run.par, M.clock((vim.uv.now() - s.start) / 1000)))
  end
  if s.ghost and not s.done then
    local g = s.ghost
    if s.ghost_done then
      b.add((" Ghost done: %d keys in %.1f s"):format(g.keys, g.time), "DojoTip")
    else
      local k = s.ghost_keys or 0
      b.add((" Ghost %s %d/%d keys"):format(M.bar(k, g.keys, 12), k, g.keys), "DojoTip")
    end
  end
  local se = s.series
  if se and se.deadline and not s.done then
    b.add((" Time left %s"):format(M.clock((se.deadline - vim.uv.now()) / 1000)), "DojoStar")
  end
  if s.coach.tip and not s.done then
    b.wrap("Tip: " .. s.coach.tip, width - 2, "DojoTip")
  end
  b.add(" <leader>h  menu", "DojoDim")
  return b
end

---@param s gab.dojo.Session
function M.panel(s)
  local b = panel_lines(s)
  local win = wins.panel
  local config = {
    relative = "editor",
    anchor = "NE",
    row = 1,
    col = vim.o.columns - 1,
    width = M.width,
    height = #b.text,
  }
  if not (win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_tabpage(win) == s.tab) then
    M.close_win("panel")
    if vim.api.nvim_get_current_tabpage() ~= s.tab then
      return
    end
    win = vim.api.nvim_open_win(
      scratch(),
      false,
      vim.tbl_extend("force", config, {
        style = "minimal",
        border = "rounded",
        focusable = false,
        zindex = 45,
        noautocmd = true,
      })
    )
    wins.panel = win
  else
    vim.api.nvim_win_set_config(win, config)
  end
  M.render(vim.api.nvim_win_get_buf(win), b)
end

---@param enter boolean
---@param opts? { cursorline?: boolean }
function M.centered(name, b, enter, opts)
  M.close_win(name)
  local width = math.min(width_of(b), vim.o.columns - 4)
  local height = math.min(#b.text, vim.o.lines - 4)
  local buf = scratch()
  M.render(buf, b)
  local win = vim.api.nvim_open_win(buf, enter, {
    relative = "editor",
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    zindex = 60,
  })
  vim.wo[win].cursorline = opts and opts.cursorline or false
  wins[name] = win
  return buf, win
end

function M.map(buf, keys, fn)
  for _, lhs in ipairs(keys) do
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
end

-- Fills the stars one by one.
local function animate(buf, row, n)
  for k = 1, n do
    vim.defer_fn(function()
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      vim.bo[buf].modifiable = true
      vim.api.nvim_buf_set_lines(buf, row - 1, row, false, { "  " .. M.stars(k) })
      vim.bo[buf].modifiable = false
      vim.api.nvim_buf_set_extmark(buf, ns, row - 1, 0, { line_hl_group = "DojoStar" })
    end, 120 + k * 180)
  end
end

-- The chapter news after a run: a chapter that is done now, or a chapter that opens.
local function chapter_news(b, s)
  local dojo = require("gab.dojo")
  if not (s.improved and s.improved.first) then
    return
  end
  local ch = s.ex.chapter
  if s.ex.challenge then
    b.add("")
    b.add("  Challenge passed: " .. ch.title .. " is yours.", "DojoDone")
    local next_ch = dojo.chapters()[ch.index + 1]
    if next_ch then
      b.add("  New chapter: " .. next_ch.title .. " · " .. next_ch.about, "DojoNext")
    end
    if dojo.has_exam(ch) then
      b.add("  The exam of the chapter is open: :Dojo exam " .. ch.id, "DojoNext")
    end
  elseif not dojo.next_exercise(ch) then
    b.add("")
    b.add("  Every exercise of " .. ch.title .. " is done.", "DojoDone")
  end
end

---@param s gab.dojo.Session
function M.result(s)
  local dojo = require("gab.dojo")
  local se = s.series
  local r = assert(s.result)
  local b = M.builder()
  local width = 64
  b.add("")
  b.add("  ✓ " .. s.ex.title, "DojoDone")
  local star_row
  if s.ex.lesson then
    b.add("  Lesson done.", "DojoDim")
  elseif s.watching then
    b.add("  That is one way to do it. Now try it yourself.", "DojoDim")
  else
    b.add(("  %d keys · par %d · %.1f s"):format(r.keys, s.run.par, r.time))
    if s.first then
      b.add(("  %.1f s before the first key"):format((s.first - s.start) / 1000), "DojoDim")
    end
    if r.helped then
      b.add("  Done with help: no stars this time", "DojoStar")
    else
      b.add("  " .. M.stars(0), "DojoStar")
      star_row = #b.text
      if s.improved and s.improved.best then
        b.add("  New best!", "DojoNext")
      end
    end
    if s.ghost then
      local diff = s.ghost.time - r.time
      b.add(
        diff > 0 and ("  You beat your ghost by %.1f s"):format(diff)
          or ("  The ghost was faster by %.1f s"):format(-diff),
        diff > 0 and "DojoDone" or "DojoTip"
      )
    end
    local unused = not r.helped and require("gab.dojo.session").unused(s)
    if unused then
      b.wrap(("The exercise is about %s: without it, one star at most."):format(unused), width - 2, "DojoStar", "  ")
    elseif s.hints > 0 and not r.helped then
      b.add(
        ("  With %s: %s at most"):format(
          s.hints == 1 and "a hint" or "the hints",
          ("★"):rep(math.max(1, 3 - s.hints))
        ),
        "DojoDim"
      )
    elseif r.stars < 3 and not r.helped then
      b.add(("  Three stars at %d keys or less"):format(s.run.par), "DojoDim")
    end
    local mine = s.typed
    local best = util.solution_tokens(s.run.solution)
    -- A run at par found a way as short as the solution: its other keys are no mistake.
    local short = r.keys <= s.run.par and not unused
    local extra, missing = {}, {}
    if not short then
      extra, missing = util.diff(mine, best)
    end
    local function flags(set, hl)
      local out = {}
      for i in pairs(set) do
        out[i] = hl
      end
      return out
    end
    b.add("")
    b.keys("  You   ", mine, flags(extra, "DojoExtra"), width)
    b.keys("  Par   ", best, flags(missing, "DojoMissing"), width, "DojoDim")
    -- The coach stays out of exams.
    local tip = s.ex.chapter.vim and s.mode ~= "exam" and not short and require("gab.dojo.coach").missed(mine, best)
    if tip then
      b.add("")
      b.wrap(tip, width - 2, "DojoTip", "  ")
    end
  end
  chapter_news(b, s)
  b.add("")
  local actions
  if se and se.kind == "exam" then
    actions = se.stop and "  ⏎ results" or ("  ⏎ next (%d/%d)   q give up"):format(se.i, #se.items)
  elseif s.watching then
    actions = "  ⏎ try it"
      .. (se and ("   n next (%d/%d)   q stop"):format(se.i, #se.items) or "   d dashboard   q quit")
  else
    actions = (se and ("  ⏎ next (%d/%d)"):format(se.i, #se.items) or "  ⏎ next")
      .. "   r retry"
      .. (s.ex.lesson and "" or "   w watch")
      .. (not se and not s.ex.lesson and require("gab.dojo.progress").ghost(s.ex.id) and "   G ghost" or "")
      .. (s.ex.help and "   K help" or "")
      .. (se and "   q stop" or "   d dashboard   q quit")
  end
  b.add(actions .. "  ", "DojoKey")
  local buf = M.centered("result", b, true)
  if star_row then
    animate(buf, star_row, r.stars)
  end
  M.map(buf, { "<CR>" }, function()
    if s.watching then
      dojo.restart()
    else
      dojo.next()
    end
  end)
  M.map(buf, { "n" }, function()
    if s.watching and not se then
      dojo.restart()
    else
      dojo.next()
    end
  end)
  -- Leaving a practice shows its end, also before the last item. Leaving an exam gives it up.
  local leave = dojo.quit
  if se and se.stop then
    leave = dojo.next
  elseif se and se.kind ~= "exam" then
    leave = function()
      require("gab.dojo.series").finish()
    end
  end
  M.map(buf, { "q", "<Esc>" }, leave)
  if se and se.kind == "exam" then
    return
  end
  M.map(buf, { "r" }, dojo.restart)
  -- The summary of a series has the key: here it would drop the results of the series.
  if not se then
    M.map(buf, { "d" }, function()
      dojo.quit()
      dojo.open()
    end)
  end
  if not s.watching and not s.ex.lesson then
    M.map(buf, { "w" }, function()
      M.close_win("result")
      require("gab.dojo.session").watch()
    end)
  end
  -- A ghost race is not part of a series: it would end the series.
  if not se and not s.watching and not s.ex.lesson then
    -- Not g: which-key takes it and waits for a second key.
    M.map(buf, { "G" }, function()
      dojo.ghost(s.ex.id)
    end)
  end
  M.map(buf, { "K" }, function()
    dojo.help(s.ex)
  end)
end

---@param se gab.dojo.Series
---@param time number seconds
function M.summary(se, time)
  local dojo = require("gab.dojo")
  local progress = require("gab.dojo.progress")
  local b = M.builder()
  b.add("")
  local title = se.kind == "exam" and ("Exam · " .. se.chapter.title)
    or se.kind == "daily" and "Practice of the day"
    or "More practice"
  b.add("  " .. title, "DojoTitle")
  b.add("")
  for i, item in ipairs(se.items) do
    local ex = dojo.get(item.id)
    local r = se.results[i]
    local info = r and (r.helped and "with help" or ("%s  %d keys  %.1f s"):format(M.stars(r.stars), r.keys, r.time))
      or "not done"
    b.add(("  %s %-34s %s"):format(r and "✓" or "·", ex.title, info), r and "DojoDone" or "DojoLocked")
  end
  b.add("")
  b.add(("  Total time %s"):format(M.clock(time)), "DojoDim")
  if se.kind == "exam" then
    local passed = require("gab.dojo.series").passed(se)
    if se.ended == "timeout" then
      b.add("  Time is up. Try the exam again.", "DojoExtra")
    elseif passed then
      b.add("  Exam passed!", "DojoDone")
      if not se.record or time < se.record then
        b.add(
          "  New record: " .. M.clock(time) .. (se.record and (" (before: %s)"):format(M.clock(se.record)) or ""),
          "DojoNext"
        )
      else
        b.add("  Record: " .. M.clock(se.record), "DojoDim")
      end
    else
      b.add("  Not passed: every exercise needs two stars or more, without help.", "DojoExtra")
    end
    local belt = dojo.belts[dojo.belt()]
    local text, hl = M.belt_chip(belt.name)
    b.add("  " .. text, nil, nil, { { 2, 2 + #text, hl } })
  elseif se.kind == "daily" and require("gab.dojo.series").complete(se) then
    local n = progress.streak()
    b.add(("  Done for today. Streak: %d day%s"):format(n, n == 1 and "" or "s"), "DojoDone")
  elseif se.kind == "daily" then
    b.add("  Some exercises are not done: the practice of the day is still open.", "DojoDim")
  end
  b.add("")
  b.add("  d dashboard   q close  ", "DojoKey")
  local buf = M.centered("summary", b, true)
  M.map(buf, { "q", "<Esc>", "<CR>" }, function()
    M.close_win("summary")
  end)
  M.map(buf, { "d" }, function()
    M.close_win("summary")
    dojo.open()
  end)
end

return M
