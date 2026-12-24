-- Search and replace in one file and in the whole project: grep, quickfix, grug-far, todo comments, history.
local split = require("gab.dojo.util").split

-- The keys of a solution, for par.
local function count(...)
  local n = 0
  for _, keys in ipairs({ ... }) do
    n = n + #split(keys)
  end
  return n
end

local project = {
  ["README.md"] = "# Billing\n\nThe colour of the invoice is blue.\n",
  ["src/orders.lua"] = table.concat({
    "local M = {}",
    "",
    "-- TODO: check the stock first",
    "function M.create(customer)",
    '  return { customer = customer, colour = "blue", total = old_total(customer) }',
    "end",
    "",
    "function M.checkout(order)",
    "  return order",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["src/payments.lua"] = table.concat({
    "local M = {}",
    "",
    "-- FIX: the rate is hard coded",
    "function M.apply_discount(total, rate)",
    "  return total * (1 - rate)",
    "end",
    "",
    "function M.charge(order)",
    "  return M.apply_discount(old_total(order), 0.1)",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["src/report.lua"] = table.concat({
    'local payments = require("src.payments")',
    "",
    "-- TODO: print a header",
    "local function show(order)",
    '  local colour = "grey"',
    "  print(payments.apply_discount(old_total(order), 0.2), colour)",
    "end",
    "",
    "return show",
    "",
  }, "\n"),
}

local lua_files = { "src/orders.lua", "src/payments.lua", "src/report.lua" }

local function picker(source)
  return _G.Snacks and Snacks.picker.get({ source = source })[1]
end

-- Waits until the picker shows the first result that matches pattern, so the next key acts on it.
local function shows(source, pattern)
  return {
    wait = function()
      local p = picker(source)
      local item = p and require("gab.dojo.util").settled(p) and p:current()
      if not item then
        return false
      end
      local text = table.concat({ item.file or "", item.text or "", item.line or "", item.label or "" }, " ")
      return text:find(pattern) ~= nil
    end,
  }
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

local function results(source, n)
  return {
    wait = function()
      local p = picker(source)
      return p and require("gab.dojo.util").settled(p) and p:count() == n
    end,
  }
end

local cmdline = {
  wait = function()
    return vim.fn.mode() == "c" and vim.fn.getcmdline() ~= ""
  end,
}

-- Waits for n matches. grug-far shows them below the inputs, and the search input has the pattern too.
local function grug_found(pattern, n)
  return {
    timeout = 15000,
    wait = function()
      if vim.bo.filetype ~= "grug-far" then
        return false
      end
      -- The results are complete only when the search ends.
      local ok, inst = pcall(require("grug-far").get_instance, 0)
      if not (ok and inst and inst:get_status_info().status == "success") then
        return false
      end
      local found = 0
      for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
        if line:find(pattern, 1, true) then
          found = found + 1
        end
      end
      return found > n
    end,
  }
end

local grug_input = {
  wait = function()
    return vim.bo.filetype == "grug-far" and vim.fn.mode() == "i"
  end,
}

local function nowhere(ctx, files, text)
  for _, rel in ipairs(files) do
    local content = ctx.read(rel)
    if not content or content:find(text, 1, true) then
      return false
    end
  end
  return true
end

local function at(ctx, rel, text)
  return ctx.current() == rel and ctx.line():find(text, 1, true) ~= nil
end

local function star(word, new)
  local text = table.concat({
    ("local %s = 0"):format(word),
    "for _, price in ipairs(prices) do",
    ("  %s = %s + price"):format(word, word),
    "end",
    ("print(%s)"):format(word),
    "",
  }, "\n")
  return {
    goal = ("Change the %s on the last line to %s."):format(word, new),
    text = text,
    target = text:gsub("print%(" .. word .. "%)", "print(" .. new .. ")"),
    cursor = { 1, 6 },
    solution = { "#ciw" .. new .. "<Esc>" },
    par = count("#ciw" .. new .. "<Esc>"),
  }
end

local settings = {
  "name",
  "host",
  "port",
  "user",
  "timeout",
  "retries",
  "colour",
  "language",
  "theme",
  "region",
  "currency",
  "backup",
}

local function lines_exercise(key, order)
  local text, row = {}, nil
  for i, name in ipairs(order) do
    vim.list_extend(text, { ("# part %d"):format(i), ("%s = %d"):format(name, i * 10), "" })
    if name == key then
      row = #text - 1
    end
  end
  return {
    goal = ("Jump to the line that sets %s."):format(key),
    text = table.concat(text, "\n"),
    file = "settings.conf",
    solution = { "<leader>sb", opened("lines"), key, shows("lines", key .. " ="), "<CR>" },
    par = count("<leader>sb", key, "<CR>"),
    check = function(ctx)
      return ctx.cursor()[1] == row
    end,
  }
end

-- The session takes the entries out of the history again when the exercise stops.
local function history(name, entries)
  for _, entry in ipairs(entries) do
    vim.fn.histadd(name, entry)
  end
end

local function review_list(ctx)
  vim.fn.setqflist({}, " ", {
    title = "Review",
    items = {
      { filename = ctx.path("src/orders.lua"), lnum = 4, text = "create takes a customer" },
      { filename = ctx.path("src/payments.lua"), lnum = 3, text = "the rate is hard coded" },
      { filename = ctx.path("src/report.lua"), lnum = 6, text = "the result is printed" },
    },
  })
end

local todo_text = table.concat({
  "local M = {}",
  "",
  "-- TODO: check the input",
  "function M.parse(s)",
  "  return s",
  "end",
  "",
  "-- TODO: remove this function",
  "function M.old() end",
  "",
  "return M",
  "",
}, "\n")

local phone = table.concat({
  "Contacts",
  "",
  "Anna: room 12, floor 3",
  "Marco: call 555-0142 after noon",
  "Luca: room 7",
  "",
}, "\n")

local unsorted = "pear\napple\nfig\napple\nkiwi\nfig\n"

local grug_keys = "colour<Esc><Tab>icolor<Esc><localleader>r"

return {
  title = "Search",
  about = "search and replace in the project",
  exercises = {
    vim.tbl_extend("force", {
      id = "star",
      title = "Search the word under the cursor",
      keys = { "*", "#", "n", "N" },
      help = "star",
      file = "count.lua",
      hints = {
        "* searches the word under the cursor forward, # backward. Both wrap around the end of the file.",
        "# c i w s u m <Esc>",
      },
      vary = function(rng)
        return star(rng.pick({ "count", "amount", "value" }), rng.pick({ "n", "acc", "result" }))
      end,
    }, star("total", "sum")),
    {
      id = "word",
      title = "Grep the word under the cursor",
      goal = "Go to the line where apply_discount is defined. Search for the word under the cursor.",
      keys = { "<leader>sw", "<leader>sW" },
      maps = { "<leader>sw" },
      help = "snacks.nvim-picker-sources-grep_word",
      files = project,
      git = true,
      open = { "src/report.lua" },
      cursor = { 6, 17 },
      check = function(ctx)
        return at(ctx, "src/payments.lua", "function M.apply_discount")
      end,
      par = 8,
      hints = {
        "Space s w greps the word under the cursor in the project. Type to filter the results.",
        "<Space> s w f u n c <CR>",
      },
      solution = { "<leader>sw", opened("grep_word"), "func", shows("grep_word", "function"), "<CR>" },
    },
    vim.tbl_extend("force", {
      id = "lines",
      title = "Search the lines of the file",
      keys = { "<leader>sb" },
      maps = { "<leader>sb" },
      help = "snacks.nvim-picker-sources-lines",
      cursor = { 1, 0 },
      hints = {
        "Space s b searches the lines of this file, as you type. Enter jumps to the line.",
        "<Space> s b t i m e o u t <CR>",
      },
      vary = function(rng)
        return lines_exercise(rng.pick({ "port", "retries", "currency", "backup" }), rng.shuffle(settings))
      end,
    }, lines_exercise("timeout", settings)),
    {
      id = "cdo",
      slow = 3,
      title = "Change every result",
      goal = "Rename old_total to grand_total in every file, and save the files.",
      keys = { "<leader>sg", "<leader>sG", "<C-q>", ":cdo" },
      maps = { "<leader>sg" },
      help = ":cdo",
      files = project,
      git = true,
      open = { "README.md" },
      check = function(ctx)
        return nowhere(ctx, lua_files, "old_total") and (ctx.read("src/orders.lua") or ""):find("grand_total") ~= nil
      end,
      par = count("<leader>sg", "old_total", "<C-q>", ":cdo s/old_total/grand_total/ | update<CR>"),
      hints = {
        "Grep with Space s g, send the results to the quickfix list with Ctrl+q, then :cdo runs a command on each line.",
        ":cdo s/old_total/grand_total/ | update",
      },
      solution = {
        "<leader>sg",
        opened("grep"),
        "old_total",
        results("grep", 3),
        "<C-q>",
        {
          wait = function()
            local session = require("gab.dojo.session")
            return #session.context(session.current).quickfix() == 3
          end,
        },
        ":cdo s/old_total/grand_total/ | update<CR>",
      },
    },
    {
      id = "replace",
      slow = 3,
      title = "Search and replace",
      goal = "Replace colour with color in the Lua files. README.md keeps colour.",
      keys = { "<leader>sr" },
      maps = { "<leader>sr" },
      files = project,
      git = true,
      open = { "src/orders.lua" },
      check = function(ctx)
        return nowhere(ctx, lua_files, "colour") and (ctx.read("README.md") or ""):find("colour") ~= nil
      end,
      par = count("<leader>sr", grug_keys),
      hints = {
        "Space s r opens grug-far, with a filter for the type of this file. Tab goes to the next field, \\ r replaces.",
        "<Space> s r c o l o u r <Esc> <Tab> i c o l o r <Esc> \\ r",
      },
      solution = {
        "<leader>sr",
        grug_input,
        "colour",
        grug_found("colour", 3),
        "<Esc><Tab>icolor<Esc>",
        grug_found("color", 3),
        "<localleader>r",
      },
    },
    {
      id = "resume",
      title = "Resume a search",
      goal = "Search TODO with Space /, and open one of the two files. Then press Space s R: the picker comes back with its text and its results. Open the other file.",
      keys = { "<leader>sR" },
      maps = { "<leader>sR" },
      help = "snacks.nvim-picker-sources-resume",
      files = project,
      git = true,
      open = { "README.md" },
      -- A lesson: the order of the results changes with the files opened before, so no check can follow it.
      lesson = true,
      par = 0,
      hints = { "Space s R opens the last picker again. Ctrl+j and Ctrl+k move in the list." },
    },
    {
      id = "marks",
      title = "Find a mark",
      goal = "One of the marks is on the line of function M.checkout. Jump to it with the list of marks.",
      keys = { "<leader>sm" },
      maps = { "<leader>sm" },
      help = "snacks.nvim-picker-sources-marks",
      files = project,
      git = true,
      open = { "src/orders.lua" },
      cursor = { 1, 0 },
      -- Marks of this buffer only: capital marks are global and would replace the marks of the user.
      setup = function(ctx)
        local buf = vim.fn.bufadd(ctx.path("src/orders.lua"))
        vim.fn.bufload(buf)
        for mark, row in pairs({ a = 3, b = 8, c = 12 }) do
          vim.api.nvim_buf_set_mark(buf, mark, row, 0, {})
        end
      end,
      check = function(ctx)
        return at(ctx, "src/orders.lua", "function M.checkout")
      end,
      par = count("<leader>sm", "checkout", "<CR>"),
      hints = {
        "Space s m lists the marks with the text of their lines. Type a part of the line.",
        "<Space> s m c h e c k o u t <CR>",
      },
      solution = { "<leader>sm", opened("marks"), "checkout", shows("marks", "checkout"), "<CR>" },
    },
    {
      id = "quickfix",
      title = "Walk the quickfix list",
      goal = "Open the quickfix list, then go to its last entry.",
      keys = { "<leader>xq", "]q", "[q", "]Q", "[Q" },
      maps = { "<leader>xq", "]q" },
      help = ":clast",
      files = project,
      git = true,
      open = { "README.md" },
      setup = review_list,
      check = function(ctx)
        return vim.fn.getqflist({ winid = 0 }).winid ~= 0 and ctx.current() == "src/report.lua" and ctx.cursor()[1] == 6
      end,
      par = 5,
      hints = {
        "Space x q opens and closes the quickfix list. ]q goes to the next entry, ]Q to the last.",
        "<Space> x q ] Q",
      },
      solution = { "<leader>xq", "]Q" },
    },
    {
      id = "quickfix-picker",
      title = "Filter the quickfix list",
      goal = "Go to the quickfix entry about the rate.",
      keys = { "<leader>sq", "<leader>xQ" },
      maps = { "<leader>sq" },
      help = "snacks.nvim-picker-sources-qflist",
      files = project,
      git = true,
      open = { "README.md" },
      setup = review_list,
      check = function(ctx)
        return ctx.current() == "src/payments.lua" and ctx.cursor()[1] == 3
      end,
      par = 8,
      hints = {
        "Space s q searches the quickfix list in a picker. Space x Q shows it in Trouble.",
        "<Space> s q r a t e <CR>",
      },
      solution = { "<leader>sq", opened("qflist"), "rate", shows("qflist", "payments"), "<CR>" },
    },
    {
      id = "todo",
      title = "Next todo comment",
      goal = "Go to the second TODO comment and delete its line.",
      keys = { "]t", "[t" },
      maps = { "]t" },
      text = todo_text,
      file = "parse.lua",
      cursor = { 1, 0 },
      target = todo_text:gsub("%-%- TODO: remove this function\n", ""),
      par = 6,
      hints = { "]t goes to the next TODO, FIX or NOTE comment, [t to the one before.", "] t ] t d d" },
      solution = { "]t]tdd" },
    },
    {
      id = "todo-picker",
      title = "Todo comments of the project",
      goal = "Open the FIX comment of the project.",
      keys = { "<leader>st", "<leader>sT", "<leader>xt", "<leader>xT" },
      maps = { "<leader>st" },
      help = "snacks.nvim-picker-examples-todo_comments",
      files = project,
      git = true,
      open = { "README.md" },
      check = function(ctx)
        return at(ctx, "src/payments.lua", "FIX:")
      end,
      par = 7,
      hints = {
        "Space s t lists the TODO, FIX and NOTE comments of the project, Space s T only TODO and FIX. Space x t shows them in Trouble.",
        "<Space> s t F I X <CR>",
      },
      solution = { "<leader>st", opened("todo_comments"), "FIX", shows("todo_comments", "payments"), "<CR>" },
    },
    {
      id = "command-history",
      title = "Run a command again",
      goal = "Sort the lines and drop the copies. The command is in the command history.",
      keys = { "<leader>:", "<leader>sc" },
      maps = { "<leader>:" },
      help = "cmdline-history",
      text = unsorted,
      file = "fruit.txt",
      setup = function()
        history("cmd", { "sort u", "set number", "echo 'hello'" })
      end,
      target = "apple\nfig\nkiwi\npear\n",
      par = 8,
      hints = {
        "Space : searches the command history. Enter puts the command on the command line: Enter again runs it.",
        "<Space> : s o r t <CR> <CR>",
      },
      solution = {
        "<leader>:",
        opened("command_history"),
        "sort",
        shows("command_history", "sort"),
        "<CR>",
        cmdline,
        "<CR>",
      },
    },
    {
      id = "search-history",
      title = "Search again",
      goal = "Go to the phone number. The search for it is in the search history.",
      keys = { "<leader>s/" },
      maps = { "<leader>s/" },
      help = "q/",
      text = phone,
      file = "contacts.txt",
      cursor = { 1, 0 },
      setup = function()
        history("search", { [[\v\d{3}-\d{4}]], "room", "floor" })
      end,
      check = function(ctx)
        local row, col = unpack(ctx.cursor())
        return row == 4 and col == 12
      end,
      par = 8,
      hints = {
        "Space s / searches the search history. Enter puts the pattern on the command line: Enter again searches.",
        "<Space> s / d { 3 <CR> <CR>",
      },
      solution = {
        "<leader>s/",
        opened("search_history"),
        "d{3",
        shows("search_history", "d{3"),
        "<CR>",
        cmdline,
        "<CR>",
      },
    },
    {
      id = "lists",
      title = "Other lists",
      goal = "Pickers for lists that you know from other exercises: <leader>sj the jump list of Ctrl+o, "
        .. '<leader>s" the registers, <leader>sB a grep in the open buffers only. The location list is a '
        .. "quickfix list of one window: <leader>sl and <leader>xl show it, <leader>xL in Trouble.",
      keys = { "<leader>sj", '<leader>s"', "<leader>sB", "<leader>sl", "<leader>xl", "<leader>xL" },
      maps = { "<leader>sj", "<leader>sl" },
      help = "location-list",
      lesson = true,
      par = 0,
    },
    {
      id = "challenge",
      title = "Clean up the project",
      goal = "Replace colour with color in the Lua files, then open the FIX comment of the project.",
      keys = { "<leader>sr", "<leader>st" },
      maps = { "<leader>sr", "<leader>st" },
      files = project,
      git = true,
      open = { "src/orders.lua" },
      check = function(ctx)
        return nowhere(ctx, lua_files, "colour") and at(ctx, "src/payments.lua", "FIX:")
      end,
      par = count("<leader>sr", grug_keys, "<leader>st", "FIX", "<CR>"),
      slow = 5,
      challenge = true,
      solution = {
        "<leader>sr",
        grug_input,
        "colour",
        grug_found("colour", 3),
        "<Esc><Tab>icolor<Esc>",
        grug_found("color", 3),
        "<localleader>r",
        {
          timeout = 15000,
          wait = function()
            return nowhere({
              read = function(rel)
                local f = io.open(vim.fn.getcwd() .. "/" .. rel)
                local content = f and f:read("*a")
                if f then
                  f:close()
                end
                return content
              end,
            }, lua_files, "colour")
          end,
        },
        "<leader>st",
        opened("todo_comments"),
        "FIX",
        shows("todo_comments", "payments"),
        "<CR>",
      },
    },
  },
}
