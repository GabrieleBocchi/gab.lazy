return {
  -- Not maintained, and redundant: the LazyVim extras set up every adapter, and its handlers add a
  -- second set of Go and C/C++ configurations. It would also install adapters outside the pins.
  { "jay-babu/mason-nvim-dap.nvim", enabled = false },

  {
    "mfussenegger/nvim-dap-python",
    config = function()
      local dap_python = require("dap-python")
      dap_python.setup("debugpy-adapter")
      -- Detection needs a pytest marker in the project, and some repos have none.
      dap_python.test_runner = "pytest"
    end,
  },

  {
    "mfussenegger/nvim-dap",
    optional = true,
    opts = function()
      local dap = require("dap")
      -- The php extra adds the adapter only. Xdebug must listen on its default port.
      dap.configurations.php = dap.configurations.php
        or { { type = "php", request = "launch", name = "Listen for Xdebug", port = 9003 } }
      -- Stopping at a breakpoint must not jump into the dap-ui windows.
      dap.defaults.fallback.switchbuf = "usevisible,usetab,uselast"
    end,
  },
}
