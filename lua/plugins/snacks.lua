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
      -- A function runs when the dashboard shows, not at every start.
      table.insert(keys, #keys, function()
        local dojo = require("gab.dojo.progress").summary()
        local desc = "Dojo"
        if dojo.streak > 0 then
          desc = desc .. (" · %d day%s in a row"):format(dojo.streak, dojo.streak == 1 and "" or "s")
        end
        if dojo.due > 0 then
          desc = desc .. (" · %d to review"):format(dojo.due)
        end
        return { icon = "󰌌 ", key = "d", desc = desc, action = ":Dojo" }
      end)
    end,
  },
}
