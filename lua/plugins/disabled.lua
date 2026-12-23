return {
  -- LazyVim installs it as an alternative theme; tokyonight is the only one in use.
  { "catppuccin/nvim", name = "catppuccin", enabled = false },

  -- No longer maintained. render-markdown.nvim previews Markdown in the buffer, and the picker
  -- (<leader>,) and <S-h>/<S-l> replace the buffer tabs.
  { "iamcco/markdown-preview.nvim", enabled = false },
  { "akinsho/bufferline.nvim", enabled = false },
  { "theHamsta/nvim-dap-virtual-text", enabled = false },

  -- basedpyright, nvim-dap-python and neotest-python find the uv .venv of the project on their own.
  { "linux-cultist/venv-selector.nvim", enabled = false },
}
