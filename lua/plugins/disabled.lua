return {
  -- LazyVim installs it as an alternative theme.
  { "catppuccin/nvim", name = "catppuccin", enabled = false },

  { "akinsho/bufferline.nvim", enabled = false },
  -- Not maintained.
  { "iamcco/markdown-preview.nvim", enabled = false },
  { "theHamsta/nvim-dap-virtual-text", enabled = false },

  -- basedpyright, nvim-dap-python and neotest-python find the .venv of the project on their own.
  { "linux-cultist/venv-selector.nvim", enabled = false },
}
