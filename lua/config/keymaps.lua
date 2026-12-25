-- Ghostty sends Ctrl+Backspace as Alt+Backspace. remap, so the <C-w> maps of the snacks prompts apply.
vim.keymap.set({ "i", "c" }, "<M-BS>", "<C-w>", { remap = true, desc = "Delete Word Before Cursor" })

-- In normal mode LazyVim maps gr (references) with nowait, so Neovim's gr* maps never fire there.
for _, lhs in ipairs({ "gra", "gri", "grn", "grr", "grt", "grx" }) do
  pcall(vim.keymap.del, "n", lhs)
end

-- The dojo loads only on its first use. plugin/dojo.lua defines :Dojo.
vim.keymap.set("n", "<leader>h", function()
  require("gab.dojo").menu()
end, { desc = "Dojo" })
