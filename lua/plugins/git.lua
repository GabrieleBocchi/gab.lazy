return {
  {
    "lewis6991/gitsigns.nvim",
    opts = function(_, opts)
      -- Blame shows the pull request of the commit, through gh.
      opts.gh = true
      local on_attach = opts.on_attach
      opts.on_attach = function(buf)
        on_attach(buf)
        -- LazyVim maps the deprecated undo_stage_hunk; <leader>ghs on a staged hunk unstages it.
        pcall(vim.keymap.del, "n", "<leader>ghu", { buffer = buf })
      end
    end,
  },

  {
    "pwntester/octo.nvim",
    opts = {
      -- Projects are not used, and the token has no read:project scope: the health check warns.
      default_to_projects_v2 = false,
      -- With the PR branch checked out, the review shows the real files: LSP and gd work.
      use_local_fs = true,
    },
    keys = {
      { "<leader>gn", "<cmd>Octo notification list<cr>", desc = "Notifications (Octo)" },
    },
  },
}
