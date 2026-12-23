return {
  -- No repo uses Pest, and the adapter calls the deprecated vim.tbl_flatten.
  { "V13Axel/neotest-pest", enabled = false },

  {
    "nvim-neotest/neotest",
    optional = true,
    dependencies = { "marilari88/neotest-vitest" },
    opts = function(_, opts)
      -- The php extra adds it as a list entry, which `false` cannot remove.
      for i = #opts.adapters, 1, -1 do
        if opts.adapters[i] == "neotest-pest" then
          table.remove(opts.adapters, i)
        end
      end
      opts.adapters["neotest-vitest"] = {}

      local go = opts.adapters["neotest-golang"]
      -- Option of neotest-golang v1 that LazyVim still sets; v2 uses dap_mode.
      go.dap_go_enabled = nil
      go.runner = "gotestsum"

      local php = opts.adapters["neotest-phpunit"]
      -- The defaults treat any folder with a .gitignore as a root, and scan vendor/.
      php.root_files = { "phpunit.xml", "phpunit.xml.dist" }
      php.filter_dirs = { ".git", "node_modules", "vendor" }
      php.dap = { type = "php", request = "launch", name = "Listen for Xdebug", port = 9003 }
    end,
  },

  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "gotestsum" } },
  },
}
