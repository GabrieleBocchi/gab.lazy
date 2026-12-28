-- Git in the editor: the hunks of gitsigns, the git pickers of snacks and lazygit, on a small repository.
local price = table.concat({
  "local M = {}",
  "",
  "M.tax = 0.2",
  "",
  "function M.total(items)",
  "  local sum = 0",
  "  for _, item in ipairs(items) do",
  "    sum = sum + item.price",
  "  end",
  "  return sum",
  "end",
  "",
  "function M.with_tax(amount)",
  "  return amount * (1 + M.tax)",
  "end",
  "",
  "return M",
  "",
}, "\n")

local project = {
  ["price.lua"] = price,
  ["notes.md"] = "# Notes\n\n- The tax is 20%.\n",
}

-- Each change is { old, new } on the text of price.lua.
local tax = { "M.tax = 0.2", "M.tax = 0.25" }
local count = { "    sum = sum + item.price", "    sum = sum + item.price * item.count" }
local round = { "  return amount * (1 + M.tax)", "  return math.floor(amount * (1 + M.tax))" }
-- A changed line, not a new one: dd would throw away a new line in fewer keys than <leader>ghr.
local debug_line = { "  local sum = 0", "  local sum = 100 -- debug" }
local prints = {
  "    sum = sum + item.price\n",
  "    sum = sum + item.price\n    print(item)\n    print(sum)\n    print('next')\n",
}

-- Applies the changes in order. Plain find: Lua patterns read "-" and "(" as magic characters.
local function apply(text, ...)
  for _, change in ipairs({ ... }) do
    local i, j = text:find(change[1], 1, true)
    text = text:sub(1, i - 1) .. change[2] .. text:sub(j + 1)
  end
  return text
end

local function lines(text)
  return vim.split((text:gsub("\n$", "")), "\n", { plain = true })
end

local function ex(e)
  e.files = e.files or project
  e.git = true
  e.file = e.file or "price.lua"
  local setup = e.setup
  e.setup = function(ctx)
    -- Commits in lazygit read this config: a global one can ask for a signature, and CI has no name.
    ctx.git("config", "user.name", "Dojo")
    ctx.git("config", "user.email", "dojo@localhost")
    ctx.git("config", "commit.gpgsign", "false")
    if setup then
      setup(ctx)
    end
  end
  return e
end

-- Changes price.lua after the first commit, so git sees the changes.
local function changed(...)
  local changes = { ... }
  return function(ctx)
    ctx.write("price.lua", apply(price, unpack(changes)))
  end
end

-- Two more commits after "Start".
local function history(ctx)
  ctx.write("price.lua", apply(price, tax))
  ctx.git("commit", "--quiet", "--all", "--message", "Raise the tax")
  ctx.write("price.lua", apply(price, tax, count))
  ctx.git("commit", "--quiet", "--all", "--message", "Count the items")
end

-- Waits until gitsigns knows the hunks of the buffer: its keys exist only then. <leader>ghS stages the
-- hunks that gitsigns knows, so it must wait too after a change.
local function hunks(n)
  return {
    wait = function()
      local ok, gs = pcall(require, "gitsigns")
      local list = ok and gs.get_hunks(vim.api.nvim_get_current_buf())
      return type(list) == "table" and #list == n
    end,
  }
end

-- gitsigns moves the cursor a moment after the key.
local function at_row(row)
  return {
    wait = function()
      return vim.api.nvim_win_get_cursor(0)[1] == row
    end,
  }
end

local function picker(source)
  return _G.Snacks and Snacks.picker.get({ source = source })[1]
end

-- Waits until the prompt of the picker has the focus: keys typed before that miss the filter.
local function opened(source)
  return {
    wait = function()
      local p = picker(source)
      local win = p and p.input and p.input.win
      return win and win.win == vim.api.nvim_get_current_win() and vim.fn.mode() == "i"
    end,
  }
end

-- Waits until the picker shows the first result that matches pattern, so the next key acts on it.
local function shows(source, pattern)
  return {
    wait = function()
      local p = picker(source)
      local item = p and require("gab.dojo.util").settled(p) and p:current()
      local text = item and table.concat({ item.file or "", item.text or "", item.msg or "" }, " ")
      return text and text:find(pattern) ~= nil
    end,
  }
end

-- Waits until the refresh after a stage ends. Esc before that hits a bug of Snacks:
-- https://github.com/folke/snacks.nvim/issues/3018
local function staged(source)
  return {
    wait = function()
      local p = picker(source)
      local item = p and require("gab.dojo.util").settled(p) and p:current()
      return item and item.status and item.status:match("^%u") ~= nil
    end,
  }
end

local function git_out(...)
  return vim.fn.system(vim.list_extend({ "git" }, { ... }))
end

local function screen()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

-- Waits until lazygit shows its files. On its very first start, lazygit shows a welcome popup: the
-- solution closes it through the terminal channel, so it does not count as a key.
local lazygit_ready = {
  wait = function()
    if vim.bo.buftype ~= "terminal" or vim.fn.mode() ~= "t" then
      return false
    end
    local text = screen()
    if text:find("Press <enter> to get started", 1, true) then
      vim.api.nvim_chan_send(vim.b.terminal_job_id, "\r")
      return false
    end
    -- The panel title shows before the files load, and a key before them stages nothing.
    return text:find("notes.md", 1, true) ~= nil and text:find("price.lua", 1, true) ~= nil
  end,
  timeout = 20000,
}

local function shows_text(text)
  return {
    wait = function()
      return vim.bo.buftype == "terminal" and screen():find(text, 1, true) ~= nil
    end,
  }
end

local function waits(fn)
  return { wait = fn }
end

-- Each goal takes one hunk key: a goal of two jumps is shorter with a line number, like 8G.
local hunk_goals = {
  { goal = "Put the cursor on the next change.", cursor = { 1, 0 }, row = 3, solution = { "]h" }, par = 2 },
  {
    goal = "Put the cursor on the last change of the file.",
    cursor = { 1, 0 },
    row = 14,
    solution = { "]H" },
    par = 2,
  },
  {
    goal = "Put the cursor on the first change of the file.",
    cursor = { 17, 0 },
    row = 3,
    solution = { "[H" },
    par = 2,
  },
  { goal = "Put the cursor on the change just above it.", cursor = { 17, 0 }, row = 14, solution = { "[h" }, par = 2 },
}

local function hunk_run(g)
  return {
    goal = g.goal,
    cursor = g.cursor,
    check = function(ctx)
      return ctx.current() == "price.lua" and ctx.cursor()[1] == g.row
    end,
    solution = vim.list_extend({ hunks(3) }, g.solution),
    par = g.par,
  }
end

local first_hunks = hunk_run(hunk_goals[1])

return {
  title = "Git",
  about = "hunks, blame, pickers and lazygit",
  exercises = {
    ex({
      id = "hunks",
      title = "Jump between changes",
      goal = first_hunks.goal,
      keys = { "]h", "[h", "]H", "[H" },
      help = "gitsigns.nav_hunk()",
      setup = changed(tax, count, round),
      cursor = first_hunks.cursor,
      check = first_hunks.check,
      par = first_hunks.par,
      hints = {
        "The sign column marks the lines that changed since the last commit. ]h jumps to the next change, [h to the one before.",
        "]H jumps to the last change, [H to the first.",
      },
      solution = first_hunks.solution,
      vary = function(rng)
        return hunk_run(rng.pick(hunk_goals))
      end,
    }),
    ex({
      id = "preview",
      title = "See the old text",
      goal = "Show the old text of the changed line, inside the file.",
      keys = { "<leader>ghp" },
      help = "gitsigns.preview_hunk_inline()",
      setup = changed(tax),
      cursor = { 3, 0 },
      check = function()
        local ns = vim.api.nvim_get_namespaces().gitsigns_preview_inline
        return ns ~= nil and #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { limit = 1 }) > 0
      end,
      par = 4,
      hints = { "<leader>ghp shows the old lines of the hunk under the cursor, above the new ones." },
      solution = { hunks(1), "<leader>ghp" },
    }),
    ex({
      id = "blame",
      title = "Blame a line",
      goal = "Show who changed this line last, and why.",
      keys = { "<leader>ghb", "<leader>ghB" },
      help = "gitsigns.blame_line()",
      setup = function(ctx)
        ctx.write("price.lua", apply(price, tax))
        ctx.git("commit", "--quiet", "--all", "--message", "Raise the tax")
      end,
      cursor = { 3, 0 },
      check = function()
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if vim.w[win].gitsigns_preview == "blame" then
            return true
          end
        end
        return false
      end,
      par = 4,
      hints = {
        "<leader>ghb shows the commit of the line in a popup: author, date and message.",
        "<leader>ghB blames every line, in a window at the side.",
      },
      solution = { hunks(0), "<leader>ghb" },
    }),
    ex({
      id = "stage",
      title = "Stage one change",
      goal = "Stage the second change only. The first one stays out of the next commit.",
      keys = { "<leader>ghs", "<leader>ghS" },
      help = "gitsigns.stage_hunk()",
      setup = changed(tax, count),
      cursor = { 1, 0 },
      check = function(ctx)
        local diff = ctx.git("diff", "--cached")
        return diff:find("item.count", 1, true) ~= nil and diff:find("0.25", 1, true) == nil
      end,
      par = 6,
      hints = {
        "<leader>ghs stages the hunk under the cursor. On a staged hunk, it unstages it. <leader>ghS stages the file.",
        "] H <leader> g h s",
      },
      solution = { hunks(2), "]H", at_row(8), "<leader>ghs" },
    }),
    ex({
      id = "reset",
      title = "Throw away a change",
      goal = "Throw away the change on this line.",
      keys = { "<leader>ghr", "<leader>ghR" },
      help = "gitsigns.reset_hunk()",
      setup = changed(round),
      cursor = { 14, 0 },
      target = price,
      par = 4,
      hints = {
        "<leader>ghr puts the hunk under the cursor back as it is in the index. <leader>ghR does it for the whole file.",
      },
      solution = { hunks(1), "<leader>ghr" },
    }),
    ex({
      id = "hunk-object",
      title = "The hunk text object",
      goal = "Delete the three new lines with one command.",
      keys = { "ih" },
      help = "gitsigns.select_hunk()",
      setup = changed(prints),
      cursor = { 10, 0 },
      target = price,
      par = 3,
      hints = { "ih is the hunk under the cursor, as a text object: dih deletes it, vih selects it.", "d i h" },
      solution = { hunks(1), "dih" },
    }),
    ex({
      id = "diff",
      title = "Diff the file",
      goal = "Compare the file with its staged version, side by side.",
      keys = { "<leader>ghd", "<leader>ghD" },
      help = "gitsigns.diffthis()",
      setup = changed(tax),
      cursor = { 1, 0 },
      check = function(ctx)
        local wins = ctx.wins()
        return #wins == 2 and vim.wo[wins[1]].diff and vim.wo[wins[2]].diff
      end,
      par = 4,
      hints = {
        "<leader>ghd opens a diff with the version in the index. <leader>ghD compares with the commit before the last one.",
      },
      solution = { hunks(1), "<leader>ghd" },
    }),
    ex({
      id = "status",
      title = "The git status picker",
      goal = "Stage notes.md from the git status picker, and only that file.",
      keys = { "<leader>gs", "<leader>gd" },
      maps = { "<leader>gs", "<leader>gd" },
      help = "snacks.nvim-picker-sources-git_status",
      setup = function(ctx)
        ctx.write("price.lua", apply(price, tax))
        ctx.write("notes.md", project["notes.md"] .. "- The tax is 25% now.\n")
      end,
      cursor = { 1, 0 },
      check = function(ctx)
        return ctx.git("diff", "--cached", "--name-only") == "notes.md\n"
      end,
      -- git status lists the files by path: notes.md is the first one. The goal needs normal mode.
      par = 5,
      hints = {
        "<leader>gs lists the changed files. Tab stages or unstages the file under the cursor, Esc closes the picker. Ctrl+j and Ctrl+k move in the list.",
        "<leader>gd lists every changed hunk instead, with the same keys.",
      },
      solution = {
        "<leader>gs",
        opened("git_status"),
        shows("git_status", "notes"),
        "<Tab>",
        staged("git_status"),
        "<Esc>",
      },
    }),
    ex({
      id = "history",
      title = "The history of a file",
      goal = "Bring back the first version of price.lua from its history.",
      keys = { "<leader>gf", "<leader>gb" },
      maps = { "<leader>gf", "<leader>gb" },
      help = "snacks.nvim-picker-sources-git_log_file",
      setup = history,
      cursor = { 1, 0 },
      check = function(ctx)
        return ctx.read("price.lua") == price
      end,
      par = 5,
      hints = {
        "<leader>gf lists the commits of this file, the newest first. Enter puts the file back as it was in the commit under the cursor. Ctrl+k on the first item goes to the last one.",
        "<leader>gb lists the commits of the line under the cursor.",
      },
      solution = {
        "<leader>gf",
        opened("git_log_file"),
        shows("git_log_file", "Count the items"),
        "<C-k>",
        shows("git_log_file", "Start"),
        "<CR>",
      },
    }),
    ex({
      id = "log",
      title = "The git log",
      goal = 'Check out the commit "Start" from the git log.',
      keys = { "<leader>gl", "<leader>gL" },
      maps = { "<leader>gl", "<leader>gL" },
      help = "snacks.nvim-picker-sources-git_log",
      setup = history,
      cursor = { 1, 0 },
      check = function(ctx)
        return ctx.git("rev-parse", "HEAD") == ctx.git("rev-list", "--max-parents=0", "main")
      end,
      par = 5,
      hints = {
        "<leader>gl lists the commits of the project, the newest first. Enter checks out the commit under the cursor. Ctrl+k on the first item goes to the last one. <leader>gL does it for the current directory.",
        "To go back to the newest commit, check out main in lazygit or in a terminal.",
      },
      solution = {
        "<leader>gl",
        opened("git_log"),
        shows("git_log", "Count the items"),
        "<C-k>",
        shows("git_log", "Start"),
        "<CR>",
      },
    }),
    ex({
      id = "lazygit",
      title = "Commit with lazygit",
      goal = 'Commit every change with lazygit. Use the message "Save", then quit lazygit.',
      keys = { "<leader>gg", "<leader>gG" },
      maps = { "<leader>gg", "<leader>gG" },
      help = "snacks-lazygit",
      setup = function(ctx)
        ctx.write("price.lua", apply(price, tax))
        ctx.write("notes.md", project["notes.md"] .. "- The tax is 25% now.\n")
      end,
      cursor = { 1, 0 },
      check = function(ctx)
        return vim.bo.buftype == ""
          and ctx.git("log", "--format=%s") == "Save\nStart\n"
          and ctx.git("status", "--porcelain") == ""
      end,
      par = 11,
      slow = 10,
      hints = {
        "<leader>gg opens lazygit on the project. In the files panel, a stages every file and c commits.",
        "Type the message, Enter commits, q quits lazygit.",
      },
      solution = {
        "<leader>gg",
        lazygit_ready,
        "a",
        waits(function()
          return git_out("diff", "--name-only") == ""
        end),
        "c",
        shows_text("Commit summary"),
        "Save",
        shows_text("Save"),
        "<CR>",
        waits(function()
          return git_out("log", "--format=%s") == "Save\nStart\n"
        end),
        "q",
      },
    }),
    ex({
      id = "github",
      title = "GitHub from the editor",
      goal = "These keys need a GitHub repository and a gh login, so try them in a real project. "
        .. "Octo: <leader>gi issues, <leader>gp pull requests, <leader>gI and <leader>gP search them, "
        .. "<leader>gr your repositories, <leader>gn notifications. "
        .. "<leader>gB opens the line on GitHub, and <leader>gY copies its link. "
        .. "<leader>gD shows the diff against origin.",
      keys = {
        "<leader>gi",
        "<leader>gI",
        "<leader>gp",
        "<leader>gP",
        "<leader>gr",
        "<leader>gn",
        "<leader>gB",
        "<leader>gY",
        "<leader>gD",
      },
      maps = { "<leader>gi", "<leader>gp", "<leader>gB" },
      help = "snacks-gitbrowse",
      lesson = true,
      par = 0,
    }),
    ex({
      id = "challenge",
      title = "Clean up before a commit",
      goal = "Throw away the debug change, and stage the other change.",
      keys = { "]h", "<leader>ghr", "<leader>ghS" },
      setup = changed(debug_line, count),
      cursor = { 1, 0 },
      check = function(ctx)
        local diff = ctx.git("diff", "--cached")
        return vim.deep_equal(ctx.lines(), lines(apply(price, count)))
          and diff:find("item.count", 1, true) ~= nil
          and diff:find("debug", 1, true) == nil
      end,
      par = 10,
      challenge = true,
      solution = { hunks(2), "]h", at_row(6), "<leader>ghr", hunks(1), "<leader>ghS" },
    }),
  },
}
