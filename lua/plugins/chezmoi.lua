-- The extra expects the source in ~/.local/share/chezmoi; the dotfiles keep it in ~/.dotfiles/home.
local source = vim.env.HOME .. "/.dotfiles/home"

return {
  {
    "alker0/chezmoi.vim",
    init = function()
      vim.g["chezmoi#use_tmp_buffer"] = 1
      -- An explicit path skips the .chezmoiroot lookup, so it must include home/.
      vim.g["chezmoi#source_dir_path"] = source
    end,
  },
  {
    "xvzc/chezmoi.nvim",
    opts = function(_, opts)
      -- Option of an older chezmoi.nvim that the extra still sets.
      opts.notification = nil
      opts.events = { on_watch = { notification = { enable = false } } }
    end,
    -- Replaces the autocmd of the extra, which watches ~/.local/share/chezmoi.
    init = function()
      vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
        pattern = source .. "/*",
        callback = function(ev)
          vim.schedule(function()
            require("chezmoi.commands.__edit").watch(ev.buf)
          end)
        end,
      })
    end,
  },
}
