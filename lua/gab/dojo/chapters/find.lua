-- The snacks picker and explorer, on a small project.
local project = {
  ["README.md"] = "# Shop\n\nA small project for the dojo.\n",
  [".gitignore"] = "build/\n",
  ["build/output.log"] = "build ok\n",
  ["docs/notes.md"] = "# Notes\n\n- FIX: the docs are old\n",
  ["src/server/handler.lua"] = table.concat({
    "local router = require('server.router')",
    "",
    "local M = {}",
    "",
    "function M.handle(request)",
    "  -- TODO: retry on timeout",
    "  return router.route(request)",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["src/server/router.lua"] = "local M = {}\n\n-- FIX: routes are hard coded\nfunction M.route(request)\n  return request.path\nend\n\nreturn M\n",
  ["src/client/view.lua"] = "local M = {}\n\nfunction M.render(items)\n  return table.concat(items, ', ') -- FIX: escape items\nend\n\nreturn M\n",
  ["src/util/strings.lua"] = "local M = {}\n\nfunction M.trim(s)\n  return (s:gsub('^%s+', ''):gsub('%s+$', ''))\nend\n\nreturn M\n",
}

local function ex(e)
  e.files = project
  e.git = true
  e.open = e.open or { "README.md" }
  return e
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
      return item and ((item.file or "") .. " " .. (item.text or "")):find(pattern) ~= nil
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

local function shown(ctx, rel)
  for _, win in ipairs(ctx.wins()) do
    if vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)) == ctx.path(rel) then
      return true
    end
  end
  return false
end

return {
  title = "Find",
  about = "picker and explorer",
  exercises = {
    ex({
      id = "files",
      title = "Find a file",
      goal = "Open src/client/view.lua with the file picker.",
      keys = { "<leader><space>", "<leader>ff", "<leader>fF", "<leader>fg" },
      maps = { "<leader><space>", "<leader>ff", "<leader>fF", "<leader>fg" },
      check = function(ctx)
        return ctx.current() == "src/client/view.lua"
      end,
      par = 4,
      help = "snacks.nvim-picker-sources-files",
      hints = {
        "Space Space finds files in the project. Type letters of the name, then Enter: only view.lua has a w. "
          .. "Space f f does the same, Space f F searches from the current directory, Space f g only the files of git.",
        "<Space> <Space> w <CR>",
      },
      solution = { "<leader><space>", opened("files"), "w", shows("files", "view%.lua"), "<CR>" },
    }),
    ex({
      id = "grep",
      title = "Search the text",
      goal = 'Go to the line with "retry".',
      keys = { "<leader>/" },
      maps = { "<leader>/" },
      check = function(ctx)
        return ctx.current() == "src/server/handler.lua" and ctx.line():find("retry") ~= nil
      end,
      par = 4,
      help = "snacks.nvim-picker-sources-grep",
      hints = {
        "Space / searches the text of all the files, as you type. A part of the word can be enough: only that "
          .. "line has a y.",
        "<Space> / y <CR>",
      },
      solution = { "<leader>/", opened("grep"), "y", shows("grep", "handler"), "<CR>" },
    }),
    ex({
      id = "buffers",
      title = "Switch buffers",
      goal = "Go back to docs/notes.md with the buffer picker. The file is open already.",
      keys = { "<leader>,", "<leader>fb", "<leader>fB" },
      maps = { "<leader>,", "<leader>fb", "<leader>fB" },
      open = { "docs/notes.md", "src/client/view.lua", "src/util/strings.lua", "src/server/handler.lua" },
      check = function(ctx)
        return ctx.current() == "docs/notes.md"
      end,
      -- H, L and [b of the next chapter are shorter than the picker.
      uses = { { "<leader>,", "<leader>fb", "<leader>fB" } },
      par = 4,
      help = "snacks.nvim-picker-sources-buffers",
      hints = {
        "Space comma (,) lists the open buffers, like Space f b. Space f B lists the hidden ones too. One letter can be "
          .. "enough: notes.md is the only Markdown buffer.",
        "<Space> , m <CR>",
      },
      solution = { "<leader>,", opened("buffers"), "m", shows("buffers", "notes"), "<CR>" },
    }),
    ex({
      id = "split",
      title = "Open in a split",
      goal = "Open src/server/router.lua in a vertical split, next to README.md.",
      keys = { "<leader><space>", "<C-v>" },
      maps = { "<leader><space>" },
      check = function(ctx)
        return #ctx.wins() == 2 and shown(ctx, "README.md") and ctx.current() == "src/server/router.lua"
      end,
      par = 5,
      help = "snacks-picker",
      hints = {
        "In the picker, Ctrl+v opens the file in a vertical split and Ctrl+s in a horizontal one.",
        "<Space> <Space> r o <C-v>",
      },
      solution = { "<leader><space>", opened("files"), "ro", shows("files", "router"), "<C-v>" },
    }),
    ex({
      id = "quickfix",
      title = "Send results to the quickfix list",
      goal = 'Put every "FIX" of the project in the quickfix list.',
      keys = { "<leader>/", "<C-q>" },
      maps = { "<leader>/" },
      check = function(ctx)
        return #ctx.quickfix() == 3
      end,
      par = 4,
      help = "quickfix",
      hints = {
        "In the picker, Ctrl+q sends the selected results, or all of them, to the quickfix list. Only the FIX lines "
          .. "have an X.",
        "<Space> / X <C-q>",
      },
      solution = {
        "<leader>/",
        opened("grep"),
        "X",
        {
          wait = function()
            local p = picker("grep")
            return p and require("gab.dojo.util").settled(p) and p:count() == 3
          end,
        },
        "<C-q>",
      },
    }),
    ex({
      id = "ignored",
      title = "Ignored files",
      goal = "Open build/output.log. Git ignores it, so the picker hides it.",
      keys = { "<leader><space>", "<A-i>" },
      maps = { "<leader><space>" },
      check = function(ctx)
        return ctx.current() == "build/output.log"
      end,
      par = 5,
      help = "snacks.nvim-picker-sources-files",
      hints = {
        "In the picker, Alt+i shows the ignored files and Alt+h the hidden ones. Only build/output.log has a b.",
        "<Space> <Space> b <A-i> <CR>",
      },
      solution = { "<leader><space>", opened("files"), "b", "<A-i>", shows("files", "output%.log"), "<CR>" },
    }),
    ex({
      id = "explorer-add",
      title = "Create a file",
      goal = "Create todo.md next to README.md with the explorer.",
      keys = { "<leader>e", "<leader>fe", "<leader>E", "<leader>fE", "a" },
      maps = { "<leader>e", "<leader>fe", "<leader>E", "<leader>fE" },
      check = function(ctx)
        return ctx.exists("todo.md")
      end,
      par = 11,
      help = "snacks.nvim-picker-sources-explorer",
      hints = {
        "Space e opens the explorer in the root of the project, like Space f e, with the current file selected. "
          .. "Space E and Space f E open it in the current directory. a adds a file next to the selected file, or in "
          .. "the selected directory.",
        "<Space> e a t o d o . m d <CR>",
      },
      solution = { "<leader>e", shows("explorer", "README"), "a", input, "todo.md<CR>" },
    }),
    ex({
      id = "explorer-rename",
      title = "Rename a file",
      goal = "Rename README.md to INTRO.md with the explorer.",
      keys = { "<leader>e", "r" },
      maps = { "<leader>e" },
      check = function(ctx)
        return ctx.exists("INTRO.md") and not ctx.exists("README.md")
      end,
      par = 13,
      help = "snacks.nvim-picker-sources-explorer",
      hints = {
        "In the explorer, r renames the file under the cursor. Ctrl+u clears the old name.",
        "<Space> e r <C-u> I N T R O . m d <CR>",
      },
      solution = { "<leader>e", shows("explorer", "README"), "r", input, "<C-u>INTRO.md<CR>" },
    }),
    ex({
      id = "help",
      title = "Read the help",
      goal = "Open the help of flash.nvim.",
      keys = { "<leader>sh" },
      maps = { "<leader>sh" },
      check = function()
        return vim.bo.buftype == "help" and vim.api.nvim_buf_get_name(0):find("flash") ~= nil
      end,
      -- :h flash<CR> is as short as the picker.
      uses = { "<leader>sh" },
      par = 9,
      help = "snacks.nvim-picker-sources-help",
      hints = { "Space s h searches the help pages of Neovim and of every plugin.", "<Space> s h f l a s h <CR>" },
      solution = { "<leader>sh", opened("help"), "flash", shows("help", "flash"), "<CR>" },
    }),
    ex({
      id = "keymaps",
      title = "Search the keys",
      goal = "Turn on line wrap from the list of keys, without knowing its key.",
      keys = { "<leader>sk" },
      maps = { "<leader>sk" },
      -- Not a Markdown file: LazyVim turns on wrap there.
      open = { "src/util/strings.lua" },
      check = function(ctx)
        return ctx.current() == "src/util/strings.lua" and vim.wo.wrap
      end,
      -- <leader>uw is shorter, but the goal is to find a key without knowing it.
      uses = { "<leader>sk" },
      par = 8,
      help = "snacks.nvim-picker-sources-keymaps",
      hints = { "Space s k searches every key by its description. Enter runs it.", "<Space> s k w r a p <CR>" },
      solution = { "<leader>sk", opened("keymaps"), "wrap", shows("keymaps", "Wrap"), "<CR>" },
    }),
    ex({
      id = "challenge",
      title = "Side by side",
      goal = "Show src/util/strings.lua and src/client/view.lua side by side, and nothing else.",
      keys = { "<leader><space>", "<C-v>" },
      maps = { "<leader><space>" },
      check = function(ctx)
        return #ctx.wins() == 2 and shown(ctx, "src/util/strings.lua") and shown(ctx, "src/client/view.lua")
      end,
      par = 8,
      challenge = true,
      solution = {
        "<leader><space>",
        opened("files"),
        "u",
        shows("files", "strings"),
        "<CR>",
        {
          wait = function()
            return vim.api.nvim_buf_get_name(0):find("strings") ~= nil
          end,
        },
        "<leader><space>",
        opened("files"),
        "w",
        shows("files", "view"),
        "<C-v>",
      },
    }),
  },
}
