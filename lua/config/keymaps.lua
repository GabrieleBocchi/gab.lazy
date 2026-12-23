-- Ghostty sends Ctrl+Backspace as Alt+Backspace. remap, so the <C-w> maps of the snacks prompts apply.
vim.keymap.set({ "i", "c" }, "<M-BS>", "<C-w>", { remap = true, desc = "Delete Word Before Cursor" })

-- Neovim's LSP maps under gr never fire: LazyVim maps gr (references) with nowait.
for _, lhs in ipairs({ "gra", "gri", "grn", "grr", "grt", "grx" }) do
  for _, mode in ipairs({ "n", "x" }) do
    pcall(vim.keymap.del, mode, lhs)
  end
end
