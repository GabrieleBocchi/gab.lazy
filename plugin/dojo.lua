-- Here and not in the keymaps, which LazyVim loads after `nvim +Dojo` runs the command. The dojo loads
-- only on its first use.
vim.api.nvim_create_user_command("Dojo", function(opts)
  require("gab.dojo").command(opts)
end, {
  nargs = "*",
  desc = "Dojo: exercises for this config",
  complete = function(...)
    return require("gab.dojo").complete(...)
  end,
})
