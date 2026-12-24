return {
  {
    "folke/snacks.nvim",
    opts = {
      -- LazyVim uses it anyway, and the health check fails when it is disabled.
      statuscolumn = { enabled = true },
      picker = {
        matcher = { frecency = true },
        formatters = { file = { filename_first = true } },
        win = {
          input = {
            -- Not through the global <M-BS> map: the projects picker maps <C-w> to tcd.
            keys = { ["<a-bs>"] = { "<c-s-w>", mode = { "i" }, expr = true, desc = "delete word" } },
          },
        },
        -- The library has no unversioned libsqlite3.so without the -devel package.
        db = { sqlite3_path = "libsqlite3.so.0" },
        sources = {
          files = { hidden = true },
          grep = { hidden = true },
          explorer = { hidden = true, jump = { close = true } },
          projects = {
            dev = { "~/repos" },
            max_depth = 3,
            patterns = { ".git" },
            projects = { "~/.dotfiles" },
          },
        },
      },
    },
  },
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      local keys = opts.dashboard.preset.keys
      table.insert(keys, #keys, { icon = "󰌌 ", key = "d", desc = "Dojo", action = ":Dojo" })
    end,
  },
}
