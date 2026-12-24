-- The windows of the dojo: the list of exercises, the goal panel and the result.
local M = {}

local ns = vim.api.nvim_create_namespace("gab_dojo_ui")
local wins = {} ---@type table<string, integer>

for name, link in pairs({
  DojoTitle = "Title",
  DojoDim = "Comment",
  DojoDone = "DiagnosticOk",
  DojoStar = "DiagnosticWarn",
  DojoKey = "Special",
  DojoNext = "Function",
  DojoLocked = "NonText",
}) do
  vim.api.nvim_set_hl(0, name, { link = link, default = true })
end

---@class gab.dojo.Lines
---@field text string[]
---@field hl table<integer, string>
---@field items table<integer, any>
local function builder()
  local b = { text = {}, hl = {}, items = {} }
  function b.add(text, hl, item)
    b.text[#b.text + 1] = text
    b.hl[#b.text] = hl
    b.items[#b.text] = item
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
  return b
end

local function render(buf, b)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, b.text)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for row, hl in pairs(b.hl) do
    vim.api.nvim_buf_set_extmark(buf, ns, row - 1, 0, { line_hl_group = hl })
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

local function close(name)
  local win = wins[name]
  wins[name] = nil
  if win and vim.api.nvim_win_is_valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
end

function M.close()
  close("panel")
  close("result")
end

local function stars(n)
  return ("★"):rep(n) .. ("☆"):rep(3 - n)
end
M.stars = stars

local function clock(seconds)
  return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

---@param s gab.dojo.Session
function M.panel(s)
  local ex = s.ex
  local b = builder()
  local width = 46
  b.add(
    (" %s · %d/%d%s"):format(ex.chapter.title, ex.index, #ex.chapter.exercises, ex.challenge and " · challenge" or ""),
    "DojoDim"
  )
  b.add(" " .. ex.title, "DojoTitle")
  b.wrap(ex.goal, width - 2)
  for i = 1, s.hints do
    b.wrap("Hint: " .. ex.hints[i], width - 2, "DojoKey")
  end
  b.add("")
  if s.watching then
    b.add(" Watching the solution…", "DojoKey")
  elseif s.done then
    b.add(" ✓ Done", "DojoDone")
  else
    b.add((" Keys %d · par %d · %s"):format(s.keys, ex.par, clock((vim.uv.now() - s.start) / 1000)))
  end
  b.add(ex.challenge and " <leader>h  restart, quit" or " <leader>h  hint, watch, restart, quit", "DojoDim")

  local win = wins.panel
  if not (win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_tabpage(win) == s.tab) then
    close("panel")
    if vim.api.nvim_get_current_tabpage() ~= s.tab then
      return
    end
    win = vim.api.nvim_open_win(scratch(), false, {
      relative = "editor",
      anchor = "NE",
      row = 1,
      col = vim.o.columns - 1,
      width = width,
      height = #b.text,
      style = "minimal",
      border = "rounded",
      focusable = false,
      zindex = 45,
      noautocmd = true,
    })
    wins.panel = win
  end
  vim.api.nvim_win_set_config(win, { height = #b.text })
  render(vim.api.nvim_win_get_buf(win), b)
end

local function centered(name, b, enter)
  close(name)
  local width = math.min(width_of(b), vim.o.columns - 4)
  local height = math.min(#b.text, vim.o.lines - 4)
  local buf = scratch()
  render(buf, b)
  local win = vim.api.nvim_open_win(buf, enter, {
    relative = "editor",
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    zindex = 60,
  })
  vim.wo[win].cursorline = name == "dashboard"
  wins[name] = win
  return buf, win
end

local function map(buf, keys, fn)
  for _, lhs in ipairs(keys) do
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
end

---@param s gab.dojo.Session
function M.result(s)
  local dojo = require("gab.dojo")
  local r = assert(s.result)
  local b = builder()
  b.add("")
  b.add("  ✓ " .. s.ex.title, "DojoDone")
  if s.watching then
    b.add("  That is one way to do it. Now try it yourself.", "DojoDim")
  else
    b.add(("  %d keys · par %d · %.1f s"):format(r.keys, s.ex.par, r.time))
    if s.first then
      b.add(("  %.1f s before the first key"):format((s.first - s.start) / 1000), "DojoDim")
    end
    b.add(r.helped and "  Done with help: no stars this time" or "  " .. stars(r.stars), "DojoStar")
    if r.stars < 3 and not r.helped then
      b.add(("  Three stars at %d keys or less"):format(s.ex.par), "DojoDim")
    end
  end
  b.add("")
  local actions = s.watching and "  r try it   d dashboard   q quit"
    or "  ⏎ next   r retry   w watch   d dashboard   q quit"
  b.add(actions .. "  ", "DojoKey")
  local buf = centered("result", b, true)
  map(buf, { "<CR>", "n" }, function()
    if s.watching then
      dojo.restart()
    else
      dojo.next()
    end
  end)
  map(buf, { "r" }, dojo.restart)
  map(buf, { "w" }, function()
    close("result")
    require("gab.dojo.session").watch()
  end)
  map(buf, { "d" }, function()
    dojo.quit()
    dojo.open()
  end)
  map(buf, { "q", "<Esc>" }, dojo.quit)
end

local function chapter_line(ch)
  local done, stars_won = 0, 0
  for _, ex in ipairs(ch.exercises) do
    local p = require("gab.dojo.progress").get(ex.id)
    if p and p.done then
      done = done + 1
      stars_won = stars_won + (p.stars or 0)
    end
  end
  return done, stars_won
end

function M.dashboard()
  local dojo = require("gab.dojo")
  local progress = require("gab.dojo.progress")
  local b = builder()
  local total, done, won = 0, 0, 0
  for _, ch in ipairs(dojo.chapters()) do
    local d, w = chapter_line(ch)
    total, done, won = total + #ch.exercises, done + d, won + w
  end
  local due = progress.due(dojo.ids())
  local next_ex = dojo.next_exercise()
  local cursor = 1

  b.add("")
  b.add(("  Dojo        %d/%d done   ★ %d/%d"):format(done, total, won, total * 3), "DojoTitle")
  b.add("  Learn this Neovim config by doing. Each exercise has a goal: reach it with the fewest keys.", "DojoDim")
  b.add(
    #due > 0 and ("  %d exercise%s to review: press r"):format(#due, #due == 1 and "" or "s")
      or "  Nothing to review today.",
    #due > 0 and "DojoNext" or "DojoDim"
  )
  for _, ch in ipairs(dojo.chapters()) do
    local d = chapter_line(ch)
    local open = dojo.unlocked(ch)
    b.add("")
    b.add(
      ("  %d  %-44s %d/%d"):format(ch.index, ch.title .. " · " .. ch.about, d, #ch.exercises),
      open and "DojoTitle" or "DojoLocked",
      ch
    )
    for _, ex in ipairs(ch.exercises) do
      local p = progress.get(ex.id)
      local available = dojo.available(ex)
      local mark, hl, info
      if p and p.done then
        mark, hl = "✓", "DojoDone"
        info = stars(p.stars or 0) .. (p.keys and ("  %d keys"):format(p.keys) or "")
      elseif ex == next_ex then
        mark, hl, info = "▸", "DojoNext", "par " .. ex.par
      elseif available then
        mark, hl, info = "◦", nil, "par " .. ex.par
      else
        mark, hl, info = "·", "DojoLocked", "locked"
      end
      local title = (ex.challenge and "Challenge: " or "") .. ex.title
      b.add(("     %s %-38s %s"):format(mark, title, info), hl, ex)
      if ex == next_ex then
        cursor = #b.text
      end
    end
  end
  b.add("")
  b.add("  ⏎ start   n next   r review   q close   R reset progress  ", "DojoKey")

  local buf, win = centered("dashboard", b, true)
  vim.api.nvim_win_set_cursor(win, { cursor, 0 })
  local function close_dashboard()
    close("dashboard")
  end
  map(buf, { "q", "<Esc>" }, close_dashboard)
  map(buf, { "<CR>" }, function()
    local item = b.items[vim.api.nvim_win_get_cursor(0)[1]]
    if item and item.exercises then
      item = dojo.next_exercise(item)
    end
    if not item then
      return
    end
    if not dojo.available(item) then
      return vim.notify(
        "Finish the exercise before it first, or pass the challenge of the chapter before.",
        vim.log.levels.WARN
      )
    end
    close_dashboard()
    dojo.start(item.id)
  end)
  map(buf, { "n" }, function()
    close_dashboard()
    dojo.next()
  end)
  map(buf, { "r" }, function()
    close_dashboard()
    dojo.review()
  end)
  map(buf, { "R" }, function()
    vim.ui.select({ "Keep my progress", "Delete all my progress" }, { prompt = "Reset the dojo?" }, function(choice)
      if choice == "Delete all my progress" then
        progress.reset()
        M.dashboard()
      end
    end)
  end)
end

return M
