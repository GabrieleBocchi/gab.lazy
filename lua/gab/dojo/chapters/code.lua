-- The LSP on a small Lua project: lua_ls finds definitions, renames, fixes and formats the code.
local split = require("gab.dojo.util").split

-- The keys of a solution, for par.
local function count(...)
  local n = 0
  for _, keys in ipairs({ ... }) do
    n = n + #split(keys)
  end
  return n
end

-- lua_ls finds the modules from the root of the sandbox, which stylua.toml marks.
local base = {
  ["stylua.toml"] = 'column_width = 120\nindent_type = "Spaces"\nindent_width = 2\n',
  ["shop/price.lua"] = table.concat({
    "local M = {}",
    "",
    "--- Adds the tax to a price.",
    "---@param amount number",
    "---@param rate number",
    "---@return number",
    "function M.with_tax(amount, rate)",
    "  return amount * (1 + rate)",
    "end",
    "",
    "--- Takes a part off a price.",
    "---@param amount number",
    "---@param part number from 0 to 1",
    "---@return number",
    "function M.discount(amount, part)",
    "  return amount * (1 - part)",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["shop/cart.lua"] = table.concat({
    'local price = require("shop.price")',
    "",
    "local M = {}",
    "",
    "function M.total(items)",
    "  local sum = 0",
    "  for _, item in ipairs(items) do",
    "    sum = sum + price.with_tax(item.amount, 0.2)",
    "  end",
    "  return sum",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["main.lua"] = table.concat({
    'local cart = require("shop.cart")',
    'local price = require("shop.price")',
    "",
    "print(cart.total({ { amount = 10 } }))",
    "print(price.with_tax(5, 0.1))",
    "",
  }, "\n"),
}

local function project(extra)
  return vim.tbl_extend("force", base, extra or {})
end

local function lua_ls()
  return vim.lsp.get_clients({ bufnr = 0, name = "lua_ls" })[1]
end

-- lua_ls answers only when it has read the workspace: before that, the keys of the LSP do nothing.
---@param params? fun(client: vim.lsp.Client): table
---@param text? string|string[] the answer must have them: while lua_ls loads the workspace, it answers with a status
local function answers(method, params, text)
  return {
    timeout = 30000,
    wait = function()
      local client = lua_ls()
      if not client then
        return false
      end
      local p = params and params(client) or vim.lsp.util.make_position_params(0, client.offset_encoding)
      local res = client:request_sync(method, p, 2000, 0)
      if not (res and res.err == nil and type(res.result) == "table" and not vim.tbl_isempty(res.result)) then
        return false
      end
      local answer = vim.inspect(res.result)
      for _, t in ipairs(type(text) == "table" and text or { text }) do
        if not answer:find(t, 1, true) then
          return false
        end
      end
      return true
    end,
  }
end

local symbols = answers("textDocument/documentSymbol", function()
  return { textDocument = vim.lsp.util.make_text_document_params(0) }
end)

local function diagnostics(severity)
  return {
    timeout = 30000,
    wait = function()
      return #vim.diagnostic.get(0, { severity = severity }) > 0
    end,
  }
end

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
      local text = table.concat({ item.file or "", item.text or "", item.name or "" }, " ")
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

local input = {
  wait = function()
    return vim.bo.filetype == "snacks_input"
  end,
}

-- A floating window of the tab, other than the dojo panel, that shows text.
local function float_with(text)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.bo[buf].filetype ~= "dojo" then
      if table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find(text, 1, true) then
        return true
      end
    end
  end
  return false
end

local function has_line(lines, text)
  for _, line in ipairs(lines or {}) do
    if line:find(text, 1, true) then
      return true
    end
  end
  return false
end

-- Every given buffer is loaded, has new and has no old.
local function renamed(ctx, files, old, new)
  local found = false
  for _, rel in ipairs(files) do
    local lines = ctx.lines(rel)
    if not lines or has_line(lines, old) then
      return false
    end
    found = found or has_line(lines, new)
  end
  return found
end

local orders = {
  "local M = {}",
  "",
  "function M.create(customer)",
  "  return { customer = customer, items = {} }",
  "end",
  "",
  "function M.add(order, item)",
  "  table.insert(order.items, item)",
  "end",
  "",
  "function M.cancel(order)",
  "  order.cancelled = true",
  "end",
  "",
  "function M.ship(order)",
  "  order.shipped = true",
  "end",
  "",
  "function M.refund(order)",
  "  order.refunded = true",
  "end",
  "",
  "function M.archive(order)",
  "  order.archived = true",
  "end",
  "",
  "return M",
  "",
}

local function report(typo)
  return table.concat({
    "local M = {}",
    "",
    "function M.show(total)",
    "  local spare = 0",
    '  local label = "Total"',
    "  " .. typo .. "(label, total)",
    "end",
    "",
    "return M",
    "",
  }, "\n")
end

-- ]w puts the cursor on the first letter of the typo; xp swaps two letters.
local typos = { { "pritn", "ft" }, { "prnit", "fn" }, { "pirnt", "l" } }

local function warning(typo)
  return {
    goal = ("Jump to the warning and fix the typo: %s must be print."):format(typo[1]),
    files = project({ ["shop/report.lua"] = report(typo[1]) }),
    target = report("print"),
    solution = { diagnostics(vim.diagnostic.severity.WARN), "]w", typo[2] .. "xp" },
    par = count("]w", typo[2] .. "xp"),
  }
end

local messy = table.concat({
  "local M={}",
  "function M.total( items )",
  "local sum=0",
  "    for _,item in ipairs(items) do sum=sum+item.price*item.count end",
  "  return sum",
  "end",
  "return M",
  "",
}, "\n")

local tidy = table.concat({
  "local M = {}",
  "function M.total(items)",
  "  local sum = 0",
  "  for _, item in ipairs(items) do",
  "    sum = sum + item.price * item.count",
  "  end",
  "  return sum",
  "end",
  "return M",
  "",
}, "\n")

local function rename(name)
  return {
    goal = ("Rename with_tax to %s in every file."):format(name),
    solution = { answers("textDocument/definition", nil, "price.lua"), "<leader>cr", input, "<C-u>" .. name .. "<CR>" },
    par = count("<leader>cr", "<C-u>" .. name .. "<CR>"),
    check = function(ctx)
      return renamed(ctx, { "main.lua", "shop/cart.lua", "shop/price.lua" }, "with_tax", name)
    end,
  }
end

-- The symbol picker matches "Function M.<name>": the letter is in this name only.
local letters = { cancel = "l", ship = "s", archive = "v" }

local function symbol(name)
  local row
  for i, line in ipairs(orders) do
    if line == "function M." .. name .. "(order)" or line == "function M." .. name .. "(order, item)" then
      row = i
    end
  end
  return {
    goal = ("Jump to the function M.%s with the symbols of the file."):format(name),
    solution = {
      symbols,
      "<leader>ss",
      opened("lsp_symbols"),
      letters[name],
      shows("lsp_symbols", name),
      "<CR>",
    },
    par = count("<leader>ss", letters[name], "<CR>"),
    check = function(ctx)
      return ctx.current() == "shop/orders.lua" and ctx.cursor()[1] == row
    end,
  }
end

local stock_messy = table.concat({
  "local M={}",
  "function M.calc( items )",
  "return #items",
  "end",
  "return M",
  "",
}, "\n")

local stock_tidy = table.concat({
  "local M = {}",
  "function M.count(items)",
  "  return #items",
  "end",
  "return M",
  "",
}, "\n")

-- trouble.is_open() sees the views of every tab, also the ones of the user.
local function trouble_here(mode)
  for _, v in ipairs(require("trouble.view").get({ open = true, mode = mode })) do
    local win = v.view.win.win
    if
      win
      and vim.api.nvim_win_is_valid(win)
      and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
    then
      return true
    end
  end
  return false
end

return {
  title = "Code",
  about = "the LSP: go to, rename, fix, format",
  exercises = {
    {
      id = "definition",
      title = "Go to the definition",
      goal = "Go to the definition of with_tax.",
      keys = { "gd" },
      help = "vim.lsp.buf.definition()",
      files = project(),
      git = true,
      open = { "main.lua" },
      cursor = { 5, 12 },
      check = function(ctx)
        return ctx.current() == "shop/price.lua" and ctx.line():find("function M.with_tax", 1, true) ~= nil
      end,
      par = 2,
      slow = 5,
      hints = { "gd goes to the definition of the word under the cursor. Ctrl+o comes back.", "g d" },
      solution = { answers("textDocument/definition", nil, "price.lua"), "gd" },
    },
    {
      id = "references",
      title = "Find the references",
      goal = "Go to the line of shop/cart.lua that calls with_tax.",
      keys = { "gr" },
      help = "vim.lsp.buf.references()",
      files = project(),
      git = true,
      open = { "shop/price.lua" },
      cursor = { 7, 11 },
      check = function(ctx)
        return ctx.current() == "shop/cart.lua" and ctx.line():find("with_tax", 1, true) ~= nil
      end,
      -- The picker lists main.lua first: Neovim sorts the locations by file.
      par = 4,
      slow = 5,
      hints = {
        "gr lists every use of the word under the cursor in a picker. Ctrl+j and Ctrl+k move in the list, or type to filter it.",
        "g r <C-j> <CR>",
      },
      solution = {
        answers("textDocument/references", function(client)
          local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
          params.context = { includeDeclaration = true }
          return params
        end, { "main.lua", "cart.lua" }),
        "gr",
        opened("lsp_references"),
        shows("lsp_references", "main%.lua"),
        "<C-j>",
        shows("lsp_references", "cart"),
        "<CR>",
      },
    },
    {
      id = "hover",
      title = "Read the documentation",
      goal = "Show the documentation of with_tax, without leaving main.lua.",
      keys = { "K" },
      help = "vim.lsp.buf.hover()",
      files = project(),
      git = true,
      open = { "main.lua" },
      cursor = { 5, 12 },
      check = function(ctx)
        return ctx.current() == "main.lua" and float_with("Adds the tax")
      end,
      par = 1,
      slow = 5,
      hints = { "K shows the documentation of the word under the cursor. Press K again to go into it." },
      solution = { answers("textDocument/hover", nil, "Adds the tax"), "K" },
    },
    vim.tbl_extend("force", {
      id = "rename",
      title = "Rename everywhere",
      keys = { "<leader>cr" },
      help = "vim.lsp.buf.rename()",
      files = project(),
      git = true,
      open = { "main.lua" },
      cursor = { 5, 12 },
      slow = 5,
      hints = {
        "Space c r renames the symbol under the cursor in every file. Ctrl+u clears the old name.",
        "<Space> c r <C-u> a d d _ t a x <CR>",
      },
      vary = function(rng)
        return rename(rng.pick({ "taxed", "gross", "add_tax", "full_price" }))
      end,
    }, rename("add_tax")),
    vim.tbl_extend("force", {
      id = "warnings",
      title = "Jump to a warning",
      keys = { "]w", "[w", "]d", "[d", "]e", "[e", "<leader>cd" },
      maps = { "]w", "<leader>cd" },
      help = "]d",
      open = { "shop/report.lua" },
      git = true,
      cursor = { 1, 0 },
      slow = 5,
      hints = {
        "]d goes to the next diagnostic, ]w only to warnings, ]e only to errors. Space c d shows the whole message. xp swaps two letters.",
        "] w f t x p",
      },
      vary = function(rng)
        return warning(rng.pick(typos))
      end,
    }, { file = "shop/report.lua" }, warning(typos[1])),
    {
      id = "code-action",
      title = "Code actions",
      goal = "The variable spare is not used. Hide the hint on its line with a code action, and keep the code.",
      keys = { "<leader>ca" },
      help = "vim.lsp.buf.code_action()",
      files = project({ ["shop/report.lua"] = report("print") }),
      file = "shop/report.lua",
      git = true,
      cursor = { 4, 8 },
      check = function(ctx)
        local lines = ctx.lines()
        return has_line(lines, "---@diagnostic disable-next-line: unused-local") and has_line(lines, "local spare = 0")
      end,
      -- lua_ls lists "in the workspace" first, then "on this line".
      par = 5,
      slow = 5,
      hints = {
        "Space c a lists the fixes of the LSP for the cursor position. Ctrl+j goes down the list, Enter applies.",
        "<Space> c a <C-j> <CR>",
      },
      solution = {
        diagnostics(vim.diagnostic.severity.HINT),
        "<leader>ca",
        opened("select"),
        shows("select", "workspace"),
        "<C-j>",
        shows("select", "this line"),
        "<CR>",
      },
    },
    {
      id = "format",
      title = "Format the file",
      goal = "Format the file.",
      keys = { "<leader>cf" },
      maps = { "<leader>cf" },
      files = project({ ["shop/tidy.lua"] = messy }),
      file = "shop/tidy.lua",
      git = true,
      cursor = { 1, 0 },
      target = tidy,
      par = 3,
      hints = { "Space c f formats the file with the formatter of the language: StyLua for Lua. Saving formats too." },
      solution = { "<leader>cf" },
    },
    vim.tbl_extend("force", {
      id = "symbols",
      title = "Symbols of the file",
      keys = { "<leader>ss" },
      help = "vim.lsp.buf.document_symbol()",
      files = project({ ["shop/orders.lua"] = table.concat(orders, "\n") }),
      git = true,
      open = { "shop/orders.lua" },
      cursor = { 1, 0 },
      -- 19G or 5]f is shorter than the picker.
      uses = { "<leader>ss" },
      slow = 5,
      hints = {
        "Space s s lists the functions and the other symbols of the file. Type a part of the name: one letter can be enough.",
        "<Space> s s s <CR>",
      },
      vary = function(rng)
        return symbol(rng.pick({ "cancel", "ship", "archive" }))
      end,
    }, symbol("ship")),
    {
      id = "diagnostics",
      title = "Diagnostics of the project",
      goal = "There is a warning in shop/report.lua. Go to it with the diagnostics picker.",
      keys = { "<leader>sd", "<leader>sD" },
      maps = { "<leader>sd" },
      help = "snacks.nvim-picker-sources-diagnostics",
      files = project({ ["shop/report.lua"] = report("pritn") }),
      git = true,
      open = { "shop/report.lua", "main.lua" },
      cursor = { 1, 0 },
      check = function(ctx)
        return ctx.current() == "shop/report.lua" and ctx.cursor()[1] == 6
      end,
      -- Ctrl+^ and ]w are shorter than the picker. The picker shows the warnings before the hints.
      uses = { { "<leader>sd", "<leader>sD" } },
      par = 4,
      slow = 5,
      hints = {
        "Space s d lists the diagnostics of every open file, the worst first. Space s D lists only the ones of this file.",
        "<Space> s d <CR>",
      },
      solution = {
        {
          timeout = 30000,
          wait = function()
            return #vim.diagnostic.get(nil, { severity = vim.diagnostic.severity.WARN }) > 0
          end,
        },
        "<leader>sd",
        opened("diagnostics"),
        shows("diagnostics", "report"),
        "<CR>",
      },
    },
    {
      id = "trouble",
      title = "Lists in Trouble",
      goal = "Open the outline of the file in Trouble, then the list of diagnostics in Trouble.",
      keys = { "<leader>cs", "<leader>xx", "<leader>xX", "<leader>cS" },
      maps = { "<leader>cs", "<leader>xx" },
      help = "trouble.nvim-trouble-usage",
      files = project({ ["shop/report.lua"] = report("pritn") }),
      git = true,
      open = { "shop/report.lua" },
      cursor = { 1, 0 },
      check = function()
        return trouble_here("symbols") and trouble_here("diagnostics")
      end,
      par = 6,
      slow = 5,
      hints = {
        "Trouble keeps a list in a window. Space c s shows the symbols, Space x x the diagnostics, Space x X the diagnostics of this file, Space c S the references and definitions of the word under the cursor.",
        "<Space> c s <Space> x x",
      },
      solution = {
        symbols,
        "<leader>cs",
        {
          wait = function()
            return trouble_here("symbols")
          end,
        },
        "<leader>xx",
      },
    },
    {
      id = "hints",
      title = "Inlay hints and code lens",
      goal = "Turn off the inlay hints, and turn on the code lens.",
      keys = { "<leader>uh", "<leader>cC" },
      maps = { "<leader>uh" },
      help = "vim.lsp.inlay_hint.enable()",
      files = project(),
      git = true,
      open = { "shop/cart.lua" },
      cursor = { 1, 0 },
      check = function()
        return not vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }) and vim.lsp.codelens.is_enabled({ bufnr = 0 })
      end,
      par = 6,
      slow = 5,
      hints = {
        "Inlay hints are the grey names of the parameters. Space u h turns them on and off, Space c C the code lens.",
        "<Space> u h <Space> c C",
      },
      solution = { symbols, "<leader>uh", "<leader>cC" },
    },
    {
      id = "challenge",
      title = "Rename and tidy",
      goal = "Rename the function calc to count in every file, then format shop/stock.lua.",
      keys = { "<leader>cr", "<leader>cf" },
      maps = { "<leader>cf" },
      files = project({
        ["shop/stock.lua"] = stock_messy,
        ["main.lua"] = 'local stock = require("shop.stock")\n\nprint(stock.calc({ 1, 2 }))\n',
      }),
      git = true,
      open = { "main.lua", "shop/stock.lua" },
      cursor = { 2, 11 },
      check = function(ctx)
        return vim.deep_equal(ctx.lines("shop/stock.lua"), vim.split(stock_tidy:gsub("\n$", ""), "\n"))
          and renamed(ctx, { "main.lua" }, "calc", "stock.count(")
      end,
      par = 13,
      slow = 10,
      challenge = true,
      solution = {
        answers("textDocument/definition", nil, "stock.lua"),
        "<leader>cr",
        input,
        "<C-u>count<CR>",
        {
          wait = function()
            return not has_line(vim.api.nvim_buf_get_lines(0, 0, -1, false), "calc")
          end,
        },
        "<leader>cf",
      },
    },
  },
}
