local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
package.path = root .. "/?.lua;" .. package.path

local pin = require("gab.versions").tests["nvim-mini/mini.test"]
local path = vim.fn.stdpath("data") .. "/tests/mini.test"

local function git(...)
  local out = vim.fn.system({ "git", ... })
  if vim.v.shell_error ~= 0 then
    io.stderr:write(out)
    os.exit(1)
  end
  return out
end

if not vim.uv.fs_stat(path) then
  git("clone", "--quiet", "--filter=blob:none", "https://github.com/nvim-mini/mini.test.git", path)
end
if vim.trim(git("-C", path, "rev-parse", "HEAD")) ~= pin.commit then
  git("-C", path, "fetch", "--quiet", "origin")
  git("-C", path, "checkout", "--quiet", pin.commit)
end
vim.opt.rtp:prepend(path)

require("mini.test").setup()
require("gab.pins").run(function()
  MiniTest.run({
    collect = {
      find_files = function()
        local only = vim.split(vim.env.TEST_FILES or "", "\n", { trimempty = true })
        return #only > 0 and only or vim.fn.globpath(root .. "/tests", "test_*.lua", true, true)
      end,
    },
    execute = { reporter = MiniTest.gen_reporter.stdout({ group_depth = 2 }) },
  })
end)
