-- Windows, buffers and tabs: splits, moves, resize, zoom, the buffer list.
local util = require("gab.dojo.util")

local function varied(ex, make)
  ex.vary = make
  return vim.tbl_extend("keep", ex, make(util.rng(0)))
end

local function note(name)
  return ("# %s\n\nA file for the window exercises.\n"):format(name)
end

-- Sandbox files with these names, each with a short text.
local function notes(...)
  local files = {}
  for _, name in ipairs({ ... }) do
    files[name] = note(name)
  end
  return files
end

-- The layout of the tab, like row(a.md,col(b.md,c.md)).
local function shape(node)
  node = node or vim.fn.winlayout()
  if node[1] == "leaf" then
    return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(node[2])), ":t")
  end
  return node[1] .. "(" .. table.concat(vim.tbl_map(shape, node[2]), ",") .. ")"
end

local function listed(ctx, rel)
  return vim.fn.buflisted(vim.fn.bufnr(ctx.path(rel))) == 1
end

-- Sizes at the start of a run, by sandbox.
local start = {}

return {
  title = "Windows",
  about = "splits, buffers and tabs",
  exercises = {
    {
      id = "split",
      title = "Split windows",
      goal = "Split the window to the right, then split the new window below.",
      keys = { "<leader>|", "<leader>-" },
      maps = { "<leader>|", "<leader>-" },
      help = "CTRL-W_v",
      files = notes("notes.md"),
      open = { "notes.md" },
      check = function()
        return shape() == "row(notes.md,col(notes.md,notes.md))"
      end,
      par = 4,
      hints = {
        "Space | splits to the right, Space - below. The cursor goes to the new window.",
        "<leader> | <leader> -",
      },
      solution = { "<leader>|<leader>-" },
    },
    varied({
      id = "move",
      title = "Move between windows",
      keys = { "<C-h>", "<C-j>", "<C-k>", "<C-l>" },
      maps = { "<C-h>", "<C-j>", "<C-k>", "<C-l>" },
      help = "CTRL-W_l",
      files = notes("a.md", "b.md", "c.md", "d.md"),
      open = { "a.md" },
      after = function(ctx)
        vim.cmd.vsplit(ctx.path("b.md"))
        vim.cmd.split(ctx.path("d.md"))
        vim.cmd.wincmd("h")
        vim.cmd.split(ctx.path("c.md"))
        vim.cmd.wincmd("k")
      end,
      hints = { "Ctrl+h, j, k and l move to the window on the left, below, above and on the right." },
    }, function(rng)
      local target = rng.pick({ "b.md", "c.md", "d.md" })
      local keys = ({ ["b.md"] = "<C-l>", ["c.md"] = "<C-j>", ["d.md"] = "<C-l><C-j>" })[target]
      return {
        goal = ("Go to the window of %s. a.md and b.md are on top, c.md and d.md below them."):format(target),
        check = function(ctx)
          return #ctx.wins() == 4 and ctx.current() == target
        end,
        par = #util.tokens(keys),
        solution = { keys },
      }
    end),
    {
      id = "resize",
      title = "Resize a window",
      goal = "Make this window 4 lines taller and 4 columns narrower.",
      keys = { "<C-Up>", "<C-Down>", "<C-Left>", "<C-Right>" },
      maps = { "<C-Up>", "<C-Down>", "<C-Left>", "<C-Right>" },
      help = "window-resize",
      files = notes("a.md", "b.md", "c.md"),
      open = { "a.md" },
      after = function(ctx)
        vim.cmd.vsplit(ctx.path("b.md"))
        vim.cmd.split(ctx.path("c.md"))
        vim.cmd.wincmd("k")
        start[ctx.dir] = { vim.api.nvim_win_get_width(0), vim.api.nvim_win_get_height(0) }
      end,
      check = function(ctx)
        local size = start[ctx.dir]
        return size ~= nil
          and ctx.current() == "b.md"
          and vim.api.nvim_win_get_height(0) >= size[2] + 4
          and vim.api.nvim_win_get_width(0) <= size[1] - 4
      end,
      par = 4,
      hints = {
        "Ctrl+Up and Ctrl+Down change the height by 2 lines, Ctrl+Left and Ctrl+Right the width by 2 columns.",
        "<C-Up> <C-Up> <C-Left> <C-Left>",
      },
      solution = { "<C-Up><C-Up><C-Left><C-Left>" },
    },
    {
      id = "zoom",
      title = "Zoom a window",
      goal = "Go to the window of b.md and zoom it, so that it fills the screen.",
      keys = { "<leader>wm", "<leader>uZ" },
      maps = { "<leader>wm", "<leader>uZ" },
      help = "snacks-zen",
      files = notes("a.md", "b.md"),
      open = { "a.md" },
      after = function(ctx)
        vim.cmd.vsplit(ctx.path("b.md"))
        vim.cmd.wincmd("h")
      end,
      check = function(ctx)
        local win = _G.Snacks and Snacks.zen.win
        -- Zen mode (<leader>uz) uses the same window, centered and narrower: only a zoom has width 0.
        return win ~= nil and win:valid() and win.opts.width == 0 and ctx.current() == "b.md"
      end,
      par = 4,
      hints = { "Space w m zooms the window, and again zooms out. Space u Z does the same.", "<C-l> <leader> w m" },
      solution = { "<C-l><leader>wm" },
    },
    {
      id = "close",
      title = "Close a window",
      goal = "Close the window of b.md, and keep the other two.",
      keys = { "<leader>wd", "<C-w>c" },
      maps = { "<leader>wd" },
      help = "CTRL-W_c",
      files = notes("a.md", "b.md", "c.md"),
      open = { "a.md" },
      after = function(ctx)
        vim.cmd.vsplit(ctx.path("c.md"))
        vim.cmd.wincmd("h")
        vim.cmd.vsplit(ctx.path("b.md"))
        vim.cmd.wincmd("t")
      end,
      check = function()
        return shape() == "row(a.md,c.md)"
      end,
      par = 3,
      hints = {
        "Space w d closes the current window, like Ctrl+w c. The file stays open in its buffer.",
        "<C-l> <C-w> c",
      },
      solution = { "<C-l><C-w>c" },
    },
    varied({
      id = "buffers",
      title = "Next and previous buffer",
      keys = { "H", "L", "[b", "]b" },
      maps = { "H", "L", "[b", "]b" },
      help = ":bnext",
      files = notes("a.md", "b.md", "c.md", "d.md"),
      hints = { "H goes to the buffer before this one, L to the next one. [b and ]b do the same." },
    }, function(rng)
      local names = { "a.md", "b.md", "c.md", "d.md" }
      local from = rng.int(2, 4)
      -- Not three back from d.md: L would get there through the end of the list.
      local to = rng.pick(vim.tbl_filter(function(i)
        return i ~= from and math.abs(i - from) <= 2
      end, { 1, 2, 3, 4 }))
      local keys = to < from and ("H"):rep(from - to) or ("L"):rep(to - from)
      -- The alternate buffer is a third one, so that Ctrl+^ is not shorter.
      local other = vim.tbl_filter(function(i)
        return i ~= from and i ~= to
      end, { 1, 2, 3, 4 })[1]
      return {
        goal = ("Show %s in this window. The buffers are a.md, b.md, c.md and d.md, in this order."):format(names[to]),
        open = { "a.md", "b.md", "c.md", "d.md", names[other], names[from] },
        check = function(ctx)
          return #ctx.wins() == 1 and ctx.current() == names[to]
        end,
        par = #keys,
        solution = { keys },
      }
    end),
    {
      id = "alternate",
      title = "The other buffer",
      goal = "Go back to the file you had before: notes.md.",
      keys = { "<leader>`", "<leader>bb", "<C-^>" },
      maps = { "<leader>`", "<leader>bb" },
      help = "alternate-file",
      files = vim.tbl_extend("force", notes("notes.md"), { ["main.lua"] = "print('main')\n" }),
      open = { "notes.md", "main.lua" },
      check = function(ctx)
        return #ctx.wins() == 1 and ctx.current() == "notes.md"
      end,
      par = 1,
      hints = { "Space ` and Space b b switch to the last buffer. Ctrl+^ does the same, with one key.", "<C-^>" },
      solution = { "<C-^>" },
    },
    {
      id = "delete-buffer",
      title = "Delete a buffer",
      goal = "Delete the buffer of old.md. The window stays and shows keep.md.",
      keys = { "<leader>bd" },
      maps = { "<leader>bd" },
      help = "snacks-bufdelete",
      files = notes("keep.md", "old.md"),
      open = { "keep.md", "old.md" },
      check = function(ctx)
        return not listed(ctx, "old.md") and #ctx.wins() == 1 and ctx.current() == "keep.md"
      end,
      par = 3,
      hints = { "Space b d deletes the buffer and keeps the window." },
      solution = { "<leader>bd" },
    },
    {
      id = "delete-window",
      title = "Delete a buffer and its window",
      goal = "Close old.md: its buffer and its window.",
      keys = { "<leader>bD" },
      maps = { "<leader>bD" },
      help = ":bdelete",
      files = notes("keep.md", "old.md"),
      open = { "keep.md" },
      after = function(ctx)
        vim.cmd.vsplit(ctx.path("old.md"))
      end,
      check = function(ctx)
        return not listed(ctx, "old.md") and #ctx.wins() == 1 and ctx.current() == "keep.md"
      end,
      par = 3,
      hints = { "Space b D runs :bdelete: the buffer goes, and its window too." },
      solution = { "<leader>bD" },
    },
    {
      id = "tabs",
      title = "Tabs",
      goal = "Open a new tab, then come back to this tab. The dojo closes the new tab when you are back.",
      keys = { "<leader><Tab><Tab>", "<leader><Tab>[", "<leader><Tab>]", "gT", "gt" },
      maps = { "<leader><Tab><Tab>", "<leader><Tab>[", "<leader><Tab>]" },
      help = "tabpage",
      files = notes("notes.md"),
      open = { "notes.md" },
      check = function(ctx)
        local new = ctx.tabs()
        for _, tab in ipairs(new) do
          pcall(vim.cmd.tabclose, vim.api.nvim_tabpage_get_number(tab))
        end
        return #new > 0
      end,
      par = 5,
      hints = {
        "Space Tab Tab opens a new tab. Space Tab [ and Space Tab ] go to the tab before and after; gT and gt too.",
        "<leader> <Tab> <Tab> g T",
      },
      solution = {
        "<leader><Tab><Tab>",
        {
          wait = function()
            local s = require("gab.dojo.session").current
            return s ~= nil and vim.api.nvim_get_current_tabpage() ~= s.tab
          end,
        },
        "gT",
      },
    },
    {
      id = "more-tabs",
      title = "More tabs and buffers",
      goal = "Try these in your own session, where there are many tabs and buffers: <leader><Tab>f and "
        .. "<leader><Tab>l go to the first and the last tab, <leader><Tab>d closes this tab, <leader><Tab>o "
        .. "closes the others. <leader>bo deletes every other buffer, <leader>bi the buffers that no window shows.",
      keys = { "<leader><Tab>f", "<leader><Tab>l", "<leader><Tab>d", "<leader><Tab>o", "<leader>bo", "<leader>bi" },
      maps = { "<leader><Tab>d", "<leader>bo" },
      help = "tabpage",
      lesson = true,
      par = 0,
    },
    {
      id = "challenge",
      title = "Arrange the windows",
      goal = "Make three windows: main.lua on the left, and notes.md above test.lua on the right.",
      keys = { "<leader>|", "<leader>-", "H", "L" },
      files = vim.tbl_extend("force", notes("notes.md"), {
        ["test.lua"] = "assert(true)\n",
        ["main.lua"] = "print('main')\n",
      }),
      -- main.lua is the first buffer, so L goes to notes.md and test.lua without going round the end of the list.
      open = { "main.lua", "notes.md", "test.lua", "main.lua" },
      check = function()
        return shape() == "row(main.lua,col(notes.md,test.lua))"
      end,
      par = 6,
      challenge = true,
      solution = { "<leader>|L<leader>-L" },
    },
  },
}
