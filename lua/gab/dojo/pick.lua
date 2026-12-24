-- Pickers of the dojo: the exercises, and the keys of the config with what you know of them.
local M = {}

local function dojo()
  return require("gab.dojo")
end

local function progress()
  return require("gab.dojo.progress")
end

local function when(t)
  return os.date("%Y-%m-%d", t)
end

---@param ex gab.dojo.Exercise
local function preview(ex)
  local run = require("gab.dojo.session").resolve(ex)
  local p = progress().get(ex.id)
  local lines = {
    "# " .. ex.title,
    "",
    ex.chapter.title .. (ex.challenge and " · challenge" or "") .. (ex.lesson and " · lesson" or ""),
    "",
    run.goal,
    "",
    "Keys: " .. table.concat(ex.keys, " "),
  }
  if not ex.lesson then
    lines[#lines + 1] = "Par: " .. ex.par .. " keys"
  end
  if ex.help then
    lines[#lines + 1] = "Help: `:help " .. ex.help .. "`"
  end
  lines[#lines + 1] = ""
  if p and p.done then
    if not ex.lesson then
      lines[#lines + 1] = ("Best: %s · %d keys · %.1f s"):format(
        require("gab.dojo.ui").stars(p.stars or 0),
        p.keys or 0,
        p.time or 0
      )
      lines[#lines + 1] = "Next review: " .. when(p.due)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## History"
    lines[#lines + 1] = ""
    for _, h in ipairs(p.history or {}) do
      lines[#lines + 1] = ("- %s  %d keys  %.1f s  %s%s"):format(
        when(h.t),
        h.keys,
        h.time,
        h.mode or "practice",
        h.helped and ", with help" or ""
      )
    end
  elseif not dojo().available(ex) then
    lines[#lines + 1] = "Locked: finish the exercise before it, or the challenge of the chapter before."
  end
  if run.file and run.files[run.file] then
    vim.list_extend(lines, { "", "## Start", "", "```" .. (vim.filetype.match({ filename = run.file }) or "") })
    vim.list_extend(lines, vim.split(run.files[run.file]:gsub("\n$", ""), "\n"))
    lines[#lines + 1] = "```"
  end
  return { text = table.concat(lines, "\n"), ft = "markdown", loc = false }
end

local function mark(ex)
  local p = progress().get(ex.id)
  if p and p.done then
    return "✓", "DojoDone"
  elseif dojo().available(ex) then
    return "◦", "DojoNext"
  end
  return "·", "DojoLocked"
end

function M.exercises()
  local items = {}
  for _, ch in ipairs(dojo().chapters()) do
    for _, ex in ipairs(ch.exercises) do
      items[#items + 1] = {
        text = table.concat({ ch.title, ex.title, ex.id, table.concat(ex.keys, " ") }, " "),
        ex = ex,
        preview = preview(ex),
      }
    end
  end
  local resume = require("gab.dojo.session").pause()
  Snacks.picker.pick({
    source = "dojo",
    on_close = resume,
    title = "Dojo exercises",
    items = items,
    preview = "preview",
    format = function(item)
      local icon, hl = mark(item.ex)
      return {
        { icon .. " ", hl },
        { ("%-10s "):format(item.ex.chapter.title), "DojoDim" },
        { item.ex.title },
        { "  " .. table.concat(item.ex.keys, " "), "DojoKey" },
      }
    end,
    confirm = function(picker, item)
      picker:close()
      if not item then
        return
      end
      if not dojo().available(item.ex) then
        return vim.notify("This exercise is locked.", vim.log.levels.WARN)
      end
      dojo().start(item.ex.id)
    end,
  })
end

---@param exercises gab.dojo.Exercise[]
local function key_state(exercises)
  local best
  for _, ex in ipairs(exercises) do
    local p = progress().get(ex.id)
    local state = "new"
    if p and p.done then
      if ex.lesson or (p.stars >= 2 and (p.due or 0) > os.time()) then
        state = "known"
      elseif (p.due or 0) <= os.time() then
        state = "due"
      else
        state = "learning"
      end
    end
    local rank = { known = 4, due = 3, learning = 2, new = 1 }
    if not best or rank[state] > rank[best] then
      best = state
    end
  end
  return best
end

local states = {
  known = { "✓", "DojoDone", "you know it" },
  due = { "↻", "DojoStar", "due for review" },
  learning = { "◑", "DojoNext", "learning" },
  new = { "◦", "DojoKey", "not tried yet" },
  none = { "·", "DojoLocked", "not in the dojo" },
}

function M.keys()
  local coverage = require("gab.dojo.coverage")
  local taught = coverage.taught()
  local items = {}
  for _, km in ipairs(coverage.keymaps({ "n", "x", "o", "i", "t" })) do
    local exercises = taught[km.lhs] or {}
    local state = #exercises > 0 and key_state(exercises) or "none"
    local lines = { "# " .. km.lhs, "", km.desc, "", "Mode: " .. km.mode, "" }
    local s = states[state]
    lines[#lines + 1] = "State: " .. s[3]
    if #exercises > 0 then
      vim.list_extend(lines, { "", "## Exercises", "" })
      for _, ex in ipairs(exercises) do
        lines[#lines + 1] = ("- %s · %s"):format(ex.chapter.title, ex.title)
      end
    else
      local why = coverage.skipped(km.lhs)
      if why then
        vim.list_extend(lines, { "", "Why: " .. why })
      end
    end
    items[#items + 1] = {
      text = table.concat({ km.lhs, km.desc, s[3] }, " "),
      km = km,
      state = state,
      exercises = exercises,
      preview = { text = table.concat(lines, "\n"), ft = "markdown", loc = false },
    }
  end
  local resume = require("gab.dojo.session").pause()
  Snacks.picker.pick({
    source = "dojo_keys",
    on_close = resume,
    title = "Keys of the config",
    items = items,
    preview = "preview",
    format = function(item)
      local s = states[item.state]
      return {
        { s[1] .. " ", s[2] },
        { item.km.mode .. " ", "DojoDim" },
        { ("%-20s "):format(item.km.lhs), "DojoKey" },
        { item.km.desc },
      }
    end,
    confirm = function(picker, item)
      picker:close()
      if not item then
        return
      end
      for _, ex in ipairs(item.exercises) do
        if dojo().available(ex) then
          return dojo().start(ex.id)
        end
      end
      vim.notify(
        #item.exercises > 0 and "The exercises for this key are locked." or "No exercise for this key.",
        vim.log.levels.INFO
      )
    end,
  })
end

return M
