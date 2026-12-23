return {
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      -- LazyVim lists neo-tree and fzf, which are not installed.
      opts.extensions = { "lazy", "man", "mason", "nvim-dap-ui", "quickfix", "trouble" }
      -- The tmux status bar shows the time already.
      opts.sections.lualine_z = {}
    end,
  },
}
