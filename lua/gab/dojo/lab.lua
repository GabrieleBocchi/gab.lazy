-- :Dojo lab: a small project in several languages, to try any key with no goal.
local M = {}

local files = {
  ["README.md"] = table.concat({
    "# Shop",
    "",
    "A small project to try the keys of the config. Nothing is checked here.",
    "",
    "## Ideas",
    "",
    "- Rename `total` in `lua/shop/cart.lua` with the LSP: `<leader>cr`.",
    "- Run the Go tests: open `go/calc_test.go`, then `<leader>tt`.",
    "- Stage the changed hunk of `lua/shop/cart.lua`: `]h`, then `<leader>ghs`.",
    "- Replace `price` in every file: `<leader>sr`.",
    "- Open lazygit: `<leader>gg`.",
    "",
    "```lua",
    "print(require('shop.cart').total({ { price = 2, count = 3 } }))",
    "```",
    "",
  }, "\n"),
  [".luarc.json"] = '{ "runtime.version": "LuaJIT" }\n',
  ["lua/shop/cart.lua"] = table.concat({
    "local M = {}",
    "",
    "-- TODO: add taxes",
    "function M.total(items)",
    "  local total = 0",
    "  for _, item in ipairs(items) do",
    "    total = total + item.price * item.count",
    "  end",
    "  return total",
    "end",
    "",
    "function M.count(items)",
    "  local unused = 0",
    "  return #items",
    "end",
    "",
    "return M",
    "",
  }, "\n"),
  ["lua/shop/init.lua"] = "local cart = require('shop.cart')\n\nreturn { cart = cart }\n",
  ["go/go.mod"] = "module example.com/calc\n\ngo 1.22\n",
  ["go/calc.go"] = table.concat({
    "package calc",
    "",
    "// Add returns the sum of a and b.",
    "func Add(a, b int) int {",
    "\treturn a + b",
    "}",
    "",
    "// Mul returns the product of a and b.",
    "func Mul(a, b int) int {",
    "\treturn a + b // FIX: wrong operator",
    "}",
    "",
  }, "\n"),
  ["go/calc_test.go"] = table.concat({
    "package calc",
    "",
    'import "testing"',
    "",
    "func TestAdd(t *testing.T) {",
    "\tif Add(2, 3) != 5 {",
    '\t\tt.Fatal("Add(2, 3) is not 5")',
    "\t}",
    "}",
    "",
    "func TestMul(t *testing.T) {",
    "\tif Mul(2, 3) != 6 {",
    '\t\tt.Fatal("Mul(2, 3) is not 6")',
    "\t}",
    "}",
    "",
  }, "\n"),
  ["python/app.py"] = table.concat({
    "def price(amount: float, tax: float) -> float:",
    '    """The price with the tax."""',
    "    return amount * (1 + tax)",
    "",
    "",
    'if __name__ == "__main__":',
    "    print(price(10, 0.2))",
    "",
  }, "\n"),
  ["web/app.ts"] = table.concat({
    "interface Item {",
    "  price: number;",
    "  count: number;",
    "}",
    "",
    "export function total(items: Item[]): number {",
    "  return items.reduce((sum, item) => sum + item.price * item.count, 0);",
    "}",
    "",
  }, "\n"),
  ["config/settings.json"] = '{\n  "currency": "EUR",\n  "tax": 0.2,\n  "items": ["book", "pen"]\n}\n',
  ["config/deploy.yaml"] = "name: shop\nreplicas: 2\nports:\n  - 80\n  - 443\n",
  ["notes/todo.md"] = "# Todo\n\n- [ ] Add taxes\n- [x] Fix the tests\n",
}

-- Replaces the first old with new: Lua patterns read "-" as a quantifier.
local function replace(text, old, new)
  local i, j = text:find(old, 1, true)
  return text:sub(1, i - 1) .. new .. text:sub(j + 1)
end

local lab = {
  id = "lab",
  title = "Lab",
  goal = "A small project with a git history: try any key or plugin. Nothing is checked, and a reset brings the files back.",
  keys = {},
  par = 0,
  lab = true,
  git = true,
  files = files,
  open = { "lua/shop/cart.lua", "README.md" },
  setup = function(ctx)
    ctx.write(
      "go/calc.go",
      replace(ctx.read("go/calc.go"), "// Add returns", "// Add returns, with no overflow check,")
    )
    ctx.git("commit", "--quiet", "--all", "--message", "Document Add")
    -- A change that is not committed, so gitsigns shows a hunk.
    ctx.write(
      "lua/shop/cart.lua",
      replace(ctx.read("lua/shop/cart.lua"), "local M = {}\n", "local M = {}\n\n-- Prices are in cents.\n")
    )
  end,
  chapter = { title = "Lab", exercises = {} },
  index = 1,
}

function M.start()
  require("gab.dojo.session").start(lab, { mode = "lab" })
end

return M
