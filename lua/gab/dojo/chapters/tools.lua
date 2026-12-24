-- The tools around the text: terminal, toggles, undo tree, notifications, pickers and plugin windows.
local long = "-- "
  .. ("This comment is long, so it goes past the right edge of the window when wrap is off. "):rep(3)
  .. "\nlocal M = {}\n\nreturn M\n"

-- Sets window options of the exercise window.
local function window(options)
  return function()
    for name, value in pairs(options) do
      -- vim.wo sets the global value too, like :set.
      vim.wo[0][0][name] = value
    end
  end
end

local function screen()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local function waits(fn, timeout)
  return { wait = fn, timeout = timeout }
end

-- The shell prints its prompt first: keys typed before that can get lost.
local term_ready = waits(function()
  return vim.bo.buftype == "terminal" and vim.fn.mode() == "t" and screen():find("%S") ~= nil
end, 15000)

local back = waits(function()
  return vim.bo.buftype == ""
end)

local function exists(name)
  return waits(function()
    return vim.uv.fs_stat(vim.fn.getcwd() .. "/" .. name) ~= nil
  end)
end

local function picker(source)
  return _G.Snacks and Snacks.picker.get({ source = source })[1]
end

-- Waits until the prompt of the picker has the focus: keys typed before that miss the filter.
local function opened(source)
  return waits(function()
    local p = picker(source)
    local win = p and p.input and p.input.win
    return win and win.win == vim.api.nvim_get_current_win() and vim.fn.mode() == "i"
  end)
end

-- Waits until the picker shows the first result that matches pattern, so the next key acts on it.
local function shows(source, pattern)
  return waits(function()
    local p = picker(source)
    local item = p and require("gab.dojo.util").settled(p) and p:current()
    local text = item and table.concat({ item.file or "", item.text or "", item.name or "" }, " ")
    return text and text:find(pattern) ~= nil
  end)
end

-- A normal window of the exercise tab shows a buffer of this filetype.
local function window_with(filetype)
  return function()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == filetype then
        return true
      end
    end
    return false
  end
end

return {
  title = "Tools",
  about = "terminal, toggles, undo tree, plugin windows",
  exercises = {
    {
      id = "terminal",
      title = "A terminal",
      goal = "Make the file hello.txt with touch, in a terminal. Then close the terminal with exit.",
      keys = { "<C-/>", "<leader>ft", "<leader>fT" },
      maps = { "<C-/>", "t:<C-/>", "<leader>ft", "<leader>fT" },
      help = "snacks-terminal",
      text = "Open a terminal with Ctrl+/.\n",
      cursor = { 1, 0 },
      check = function(ctx)
        return ctx.exists("hello.txt") and vim.bo.buftype == ""
      end,
      par = 22,
      slow = 5,
      hints = {
        "Ctrl+/ opens a terminal at the bottom, and hides it again. <leader>ft opens one in the project root, <leader>fT in the current directory.",
        "<C-/> t o u c h <Space> h e l l o . t x t <CR> e x i t <CR>",
      },
      solution = { "<C-/>", term_ready, "touch hello.txt<CR>", exists("hello.txt"), "exit<CR>" },
    },
    {
      id = "view",
      title = "Toggle the view",
      goal = "Turn on line wrap, and show plain line numbers instead of relative ones.",
      keys = { "<leader>uw", "<leader>uL", "<leader>ul" },
      maps = { "<leader>uw", "<leader>uL", "<leader>ul" },
      help = "snacks-toggle",
      file = "notes.lua",
      text = long,
      cursor = { 1, 0 },
      after = window({ wrap = false, number = true, relativenumber = true }),
      check = function()
        return vim.wo.wrap and vim.wo.number and not vim.wo.relativenumber
      end,
      par = 6,
      hints = {
        "The <leader>u keys toggle things: w wrap, L relative numbers, l all line numbers.",
        "<leader> u w <leader> u L",
      },
      solution = {
        "<leader>uw<leader>uL",
      },
    },
    {
      id = "spell",
      title = "Spell checking",
      goal = "Turn on spell checking, then fix the wrong word with its first suggestion.",
      keys = { "<leader>us", "]s", "[s", "z=" },
      maps = { "<leader>us" },
      help = "z=",
      file = "notes.lua",
      text = "-- The weather is nice and teh sun is out.\nlocal M = {}\n\nreturn M\n", -- codespell:ignore teh
      cursor = { 1, 0 },
      after = window({ spell = false }),
      target = "-- The weather is nice and the sun is out.\nlocal M = {}\n\nreturn M\n",
      par = 8,
      hints = {
        "<leader>us toggles spell checking. ]s jumps to the next wrong word, [s to the one before.",
        "z= lists the suggestions; a count picks one: 1z= takes the first.",
      },
      solution = {
        "<leader>us]s1z=",
      },
    },
    {
      id = "zen",
      title = "Zen mode",
      goal = "Hide everything around the code: turn on zen mode.",
      keys = { "<leader>uz", "<leader>uZ" },
      maps = { "<leader>uz", "<leader>uZ" },
      help = "snacks-zen",
      file = "notes.lua",
      text = long,
      cursor = { 1, 0 },
      check = function()
        return Snacks.zen.win ~= nil and Snacks.zen.win:valid()
      end,
      par = 3,
      hints = {
        "<leader>uz puts the window in the middle of the screen, alone. <leader>uZ zooms the window to the full screen. The same key turns them off.",
      },
      solution = { "<leader>uz" },
    },
    {
      id = "notifications",
      title = "Old messages",
      goal = "A message showed up and went away. Find it in the notification history, then leave the prompt with Esc.",
      keys = { "<leader>n", "<leader>un" },
      maps = { "<leader>n", "<leader>un" },
      help = "Snacks.notifier.show_history()",
      text = "Where did the message go?\n",
      cursor = { 1, 0 },
      setup = function()
        vim.notify("The build is done.", vim.log.levels.INFO, { title = "Dojo" })
      end,
      check = function()
        local p = picker("notifications")
        local item = p and p:current()
        return item ~= nil and (item.text or ""):find("build is done", 1, true) ~= nil
      end,
      par = 8,
      hints = {
        "<leader>n lists the old notifications. Type a word of the message: the preview shows all of it. Esc leaves the prompt.",
        "<leader>un hides the notifications on the screen.",
      },
      solution = { "<leader>n", opened("notifications"), "build", shows("notifications", "build"), "<Esc>" },
    },
    {
      id = "undo",
      title = "The undo tree",
      goal = 'The text was "pie", then "cake" came back with u, then it became "tart". Bring back "pie": u cannot reach it.',
      keys = { "<leader>su", "g-", "g+" },
      maps = { "<leader>su" },
      help = "undo-tree",
      file = "menu.txt",
      text = "dessert: cake\n",
      cursor = { 1, 0 },
      after = function()
        -- Setting undolevels ends the undo block, so each change is a state of its own.
        vim.cmd("let &undolevels = &undolevels")
        vim.api.nvim_buf_set_lines(0, 0, 1, false, { "dessert: pie" })
        vim.cmd("let &undolevels = &undolevels")
        vim.cmd("silent undo")
        vim.api.nvim_buf_set_lines(0, 0, 1, false, { "dessert: tart" })
        vim.cmd("let &undolevels = &undolevels")
      end,
      target = "dessert: pie\n",
      par = 7,
      hints = {
        "<leader>su lists every state of the text, also the ones on other branches. Type a word of the change to find it, then Enter.",
        "g- and g+ move back and forward in time through every state.",
      },
      solution = {
        "<leader>su",
        opened("undo"),
        "pie",
        shows("undo", "pie"),
        "<CR>",
      },
    },
    {
      id = "config",
      title = "A file of the config",
      goal = "Open lua/config/lazy.lua of your Neovim config.",
      keys = { "<leader>fc", "<leader>fr", "<leader>fR", "<leader>fn", "<leader>fp" },
      maps = { "<leader>fc", "<leader>fr", "<leader>fR", "<leader>fn", "<leader>fp" },
      help = "snacks.nvim-picker-sources-files",
      text = "Your config is one key away.\n",
      cursor = { 1, 0 },
      after = function(ctx)
        local config = vim.fn.stdpath("config")
        local file = config .. "/lua/config/lazy.lua"
        local root = vim.uv.fs_realpath(config)
        local before = vim.fn.bufnr(file) ~= -1
        local clients = {}
        for _, client in ipairs(vim.lsp.get_clients()) do
          clients[client.id] = true
        end
        ctx.on_stop(function()
          local buf = vim.fn.bufnr(file)
          if before or buf == -1 or vim.bo[buf].modified or vim.fn.win_findbuf(buf)[1] then
            return
          end
          vim.api.nvim_buf_delete(buf, {})
          -- The file starts a server for the whole config, and a server with no buffers keeps running.
          for _, client in ipairs(vim.lsp.get_clients()) do
            local own = client.root_dir and vim.uv.fs_realpath(client.root_dir) == root
            if own and not clients[client.id] and vim.tbl_isempty(client.attached_buffers) then
              client:stop()
            end
          end
        end)
      end,
      check = function()
        return vim.endswith(vim.api.nvim_buf_get_name(0), "/lua/config/lazy.lua")
      end,
      par = 12,
      hints = {
        "<leader>fc finds a file of your config, from anywhere. <leader>fr lists recent files, <leader>fR only the ones here.",
        "<leader>fn starts a new file, and <leader>fp switches to another project.",
      },
      solution = { "<leader>fc", opened("files"), "lazy.lua", shows("files", "config/lazy%.lua"), "<CR>" },
    },
    {
      id = "inspect",
      title = "The syntax tree",
      goal = "Show the treesitter syntax tree of this code.",
      keys = { "<leader>uI", "<leader>ui" },
      maps = { "<leader>uI", "<leader>ui" },
      help = ":InspectTree",
      file = "code.lua",
      text = "local answer = 6 * 7\n",
      cursor = { 1, 0 },
      check = function()
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          local buf = vim.api.nvim_win_get_buf(win)
          if vim.bo[buf].filetype == "query" and vim.bo[buf].buftype == "nofile" then
            return true
          end
        end
        return false
      end,
      par = 3,
      hints = {
        "<leader>uI opens the syntax tree next to the code. <leader>ui shows the highlight groups under the cursor.",
      },
      solution = { "<leader>uI" },
    },
    {
      id = "plugins",
      title = "Plugins and tools",
      goal = "Open Mason, which installs the LSP servers and the other tools.",
      keys = { "<leader>l", "<leader>cm", "<leader>D" },
      maps = { "<leader>l", "<leader>cm", "<leader>D" },
      text = "Plugins are pinned in this config: look, but do not update them here.\n",
      cursor = { 1, 0 },
      check = window_with("mason"),
      par = 3,
      hints = {
        "<leader>cm opens Mason. <leader>l opens lazy.nvim, the plugin manager.",
        "<leader>D opens the database UI of vim-dadbod.",
      },
      solution = { "<leader>cm" },
    },
    {
      id = "toggles",
      title = "More toggles",
      goal = "These toggles change the whole editor, so try them outside the dojo, twice each: "
        .. "<leader>ud diagnostics, <leader>uf auto format, <leader>uF auto format of the buffer, "
        .. "<leader>ug indent guides, <leader>ub dark background, <leader>up auto pairs, <leader>uA tab line, "
        .. "<leader>uS smooth scroll, <leader>ua animations, <leader>uD dimming, <leader>uT treesitter "
        .. "highlight, <leader>uc conceal, <leader>uG git signs.",
      keys = {
        "<leader>ud",
        "<leader>uf",
        "<leader>uF",
        "<leader>ug",
        "<leader>ub",
        "<leader>up",
        "<leader>uA",
        "<leader>uS",
        "<leader>ua",
        "<leader>uD",
        "<leader>uT",
        "<leader>uc",
        "<leader>uG",
      },
      maps = { "<leader>ud", "<leader>uf", "<leader>ug" },
      help = "snacks-toggle",
      lesson = true,
      par = 0,
    },
    {
      id = "more",
      title = "Sessions and more",
      goal = "Try these in a real project. Sessions: <leader>qs restores the session of this directory, "
        .. "<leader>ql the last one, <leader>qS lists them, <leader>qd does not save this one, "
        .. "<leader>qq quits. Scratch notes: <leader>. toggles one, <leader>S lists them. "
        .. "Look up: <leader>? keys of the buffer, <leader>K the keywordprg of the word, "
        .. "<leader>sC commands, <leader>sH highlights, <leader>sa autocmds, <leader>sM man pages, "
        .. "<leader>sp plugin specs, <leader>si icons to insert, <leader>sz chezmoi files. "
        .. "Look and news: <leader>uC changes the colorscheme, <leader>ur redraws the screen, <leader>L shows "
        .. "the LazyVim changelog, <leader>snh <leader>sna <leader>snl <leader>snt show the Noice messages, "
        .. "<leader>snd dismisses them.",
      keys = {
        "<leader>qs",
        "<leader>ql",
        "<leader>qS",
        "<leader>qd",
        "<leader>qq",
        "<leader>.",
        "<leader>S",
        "<leader>?",
        "<leader>K",
        "<leader>sC",
        "<leader>sH",
        "<leader>sa",
        "<leader>sM",
        "<leader>sp",
        "<leader>si",
        "<leader>sz",
        "<leader>uC",
        "<leader>ur",
        "<leader>L",
        "<leader>snh",
        "<leader>sna",
        "<leader>snl",
        "<leader>snt",
        "<leader>snd",
      },
      maps = { "<leader>qs", "<leader>.", "<leader>K", "<leader>sC" },
      help = "snacks-scratch",
      lesson = true,
      par = 0,
    },
    {
      id = "challenge",
      title = "Terminal and view",
      goal = "Make the file done.txt in a terminal and close the terminal. Then turn on line wrap.",
      keys = { "<C-/>", "<leader>uw" },
      maps = { "<C-/>", "<leader>uw" },
      file = "notes.lua",
      text = long,
      cursor = { 1, 0 },
      after = window({ wrap = false }),
      check = function(ctx)
        return ctx.exists("done.txt") and vim.bo.buftype == "" and vim.wo.wrap
      end,
      par = 24,
      slow = 5,
      challenge = true,
      solution = { "<C-/>", term_ready, "touch done.txt<CR>", exists("done.txt"), "exit<CR>", back, "<leader>uw" },
    },
  },
}
