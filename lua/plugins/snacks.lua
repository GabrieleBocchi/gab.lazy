return {
  {
    "folke/snacks.nvim",
    opts = {
      -- LazyVim draws its status column with snacks anyway; a disabled module fails its health check.
      statuscolumn = { enabled = true },
      picker = {
        matcher = { frecency = true },
        -- Readable file names on narrow screens (phone over Rex).
        formatters = { file = { filename_first = true } },
        -- The library has no unversioned libsqlite3.so without the -devel package.
        db = { sqlite3_path = "libsqlite3.so.0" },
        sources = {
          -- Show .github/, .pre-commit-config.yaml, .editorconfig …; .git/ stays excluded.
          files = { hidden = true },
          grep = { hidden = true },
          explorer = { hidden = true },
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
}
