-- The tools of the language extras: Markdown, Go, Python, TypeScript and C, and lessons for the tools
-- that need a browser or the network.

local readme = table.concat({
  "# Shop",
  "",
  "A small shop.",
  "",
  "## Install",
  "",
  "Run `make`.",
  "",
  "## Use",
  "",
  "- add items",
  "- pay",
  "",
}, "\n")

local function ts_project(app)
  return {
    ["tsconfig.json"] = '{ "compilerOptions": { "strict": true } }\n',
    ["cart.ts"] = "export function total(prices: number[]): number {\n  return prices.reduce((a, b) => a + b, 0);\n}\n",
    ["tax.ts"] = "export function tax(price: number): number {\n  return price * 0.2;\n}\n",
    ["app.ts"] = app,
  }
end

-- The key of a language server exists only in its buffers, after the server starts.
local function mapped(lhs)
  return {
    timeout = 30000,
    wait = function()
      return vim.fn.maparg(lhs, "n", false, true).buffer == 1
    end,
  }
end

-- The server has read the project: before that, its code actions find nothing.
---@param row? integer from 1: the diagnostic of a changed text
local function diagnosed(text, row)
  return {
    timeout = 30000,
    wait = function()
      for _, d in ipairs(vim.diagnostic.get(0)) do
        if d.message:find(text, 1, true) and (not row or d.lnum == row - 1) then
          return true
        end
      end
      return false
    end,
  }
end

local function has_line(lines, pattern)
  for _, line in ipairs(lines or {}) do
    if line:find(pattern) then
      return true
    end
  end
  return false
end

local function python(names, used)
  local out = {}
  for _, name in ipairs(names) do
    out[#out + 1] = "import " .. name
  end
  return table.concat(out, "\n") .. "\n\nprint(" .. table.concat(used, ", ") .. ")\n"
end

return {
  title = "Languages",
  about = "tools for each language",
  exercises = {
    {
      id = "render",
      title = "Raw Markdown",
      goal = "Markdown files show rendered headings and lists. Turn the rendering off, to see the raw text.",
      keys = { "<leader>um" },
      help = "render-markdown-commands",
      files = { ["README.md"] = readme },
      open = { "README.md" },
      after = function(ctx)
        if package.loaded["render-markdown"] then
          local before = require("render-markdown").get()
          require("render-markdown").set(true)
          ctx.on_stop(function()
            require("render-markdown").set(before)
          end)
        end
      end,
      check = function()
        return package.loaded["render-markdown"] ~= nil and require("render-markdown").get() == false
      end,
      par = 3,
      hints = {
        "The u keys toggle UI options, and m is for Markdown. The same key turns the rendering on again.",
        "<Space> u m",
      },
      solution = {
        {
          wait = function()
            return vim.fn.maparg("<leader>um", "n") ~= ""
          end,
        },
        "<leader>um",
      },
    },
    {
      id = "toc",
      title = "Table of contents",
      goal = "README.md has a <!-- toc --> line. Format the file: markdown-toc writes the table of contents there.",
      keys = { "<leader>cf" },
      maps = { "<leader>cf" },
      help = "conform.format",
      files = { ["README.md"] = (readme:gsub("A small shop.\n", "A small shop.\n\n<!-- toc -->\n")) },
      open = { "README.md" },
      check = function(ctx)
        local lines = ctx.lines("README.md")
        return has_line(lines, "^%- %[Install%]%(#install%)$") and has_line(lines, "^%- %[Use%]%(#use%)$")
      end,
      par = 3,
      slow = 10,
      hints = {
        "Markdown goes through prettier, markdownlint-cli2 and markdown-toc. markdown-toc runs only on files with the toc line.",
        "<Space> c f",
      },
      solution = { "<leader>cf" },
    },
    {
      id = "goimports",
      title = "Imports in Go",
      goal = "main.go uses strings, but does not import it. Format the file: goimports adds the import.",
      keys = { "<leader>cf" },
      maps = { "<leader>cf" },
      help = "conform.format",
      files = {
        ["go.mod"] = "module example.com/shop\n\ngo 1.21\n",
        ["main.go"] = 'package main\n\nimport "fmt"\n\nfunc main() {\n\tfmt.Println(strings.ToUpper("shop"))\n}\n',
      },
      file = "main.go",
      target = 'package main\n\nimport (\n\t"fmt"\n\t"strings"\n)\n\nfunc main() {\n\tfmt.Println(strings.ToUpper("shop"))\n}\n',
      par = 3,
      slow = 10,
      hints = {
        "Go files go through goimports, then gofumpt. Saving the file formats it too.",
        "<Space> c f",
      },
      solution = { "<leader>cf" },
    },
    {
      id = "ruff",
      title = "Sort the imports",
      goal = "Sort the imports of app.py with ruff.",
      keys = { "<leader>co" },
      file = "app.py",
      -- Three names in reverse: with two, Alt+j swaps them in one key.
      text = python({ "sys", "os", "json" }, { "json", "os", "sys" }),
      target = python({ "json", "os", "sys" }, { "json", "os", "sys" }),
      vary = function(rng)
        local names = rng.sample({ "json", "math", "os", "random", "re", "sys", "time" }, 3)
        local sorted = vim.deepcopy(names)
        table.sort(sorted)
        table.sort(names, function(a, b)
          return a > b
        end)
        return { text = python(names, sorted), target = python(sorted, sorted) }
      end,
      par = 3,
      slow = 10,
      hints = {
        "o organizes the imports with the language server of the file: ruff for Python, vtsls for TypeScript.",
        "<Space> c o",
      },
      solution = { mapped("<leader>co"), "<leader>co" },
    },
    {
      id = "missing",
      title = "Add the missing import",
      goal = "app.ts calls total from cart.ts, but does not import it. Let vtsls add the import.",
      keys = { "<leader>cM" },
      files = ts_project("console.log(total([3, 5]));\n"),
      file = "app.ts",
      target = 'import { total } from "./cart";\n\nconsole.log(total([3, 5]));\n',
      par = 3,
      slow = 20,
      hints = {
        "M imports all the names that the file uses and other files export. It is a key of TypeScript files.",
        "<Space> c M",
      },
      solution = { diagnosed("Cannot find name 'total'"), mapped("<leader>cM"), "<leader>cM" },
    },
    {
      id = "header",
      title = "Source and header",
      goal = "Go from shop.c to its header shop.h.",
      keys = { "<leader>ch" },
      files = {
        ["shop.c"] = '#include "shop.h"\n\nint total(int a, int b) { return a + b; }\n',
        ["shop.h"] = "int total(int a, int b);\n",
      },
      open = { "shop.c" },
      check = function(ctx)
        return ctx.current() == "shop.h"
      end,
      par = 3,
      slow = 10,
      hints = {
        "clangd knows the header of each source file. The same key goes back from the header to the source.",
        "<Space> c h",
      },
      solution = { mapped("<leader>ch"), "<leader>ch" },
    },
    {
      id = "schemas",
      title = "JSON and YAML schemas",
      goal = "jsonls and yamlls get the schema of a file from SchemaStore: package.json, tsconfig.json, "
        .. "GitHub workflows, docker compose files and more. In package.json, K on a key shows its doc, "
        .. "Ctrl+Space in a value lists the values that the schema allows, and ]d goes to a wrong value. "
        .. "The server downloads each schema the first time.",
      keys = { "K", "<C-Space>" },
      help = "schemastore",
      files = {
        ["package.json"] = '{\n  "name": "shop",\n  "version": "1.0.0",\n  "license": "MIT",\n  "private": "yes"\n}\n',
      },
      open = { "package.json" },
      lesson = true,
      par = 0,
    },
    {
      id = "typst",
      title = "Typst",
      goal = "Typst files use tinymist as language server and typstyle as formatter. In main.typ, "
        .. "<leader>cp opens a live preview in the browser, and the preview follows the cursor. "
        .. "<leader>cP pins main.typ as the main file, for the files that it includes.",
      keys = { "<leader>cp", "<leader>cP" },
      help = "typst-preview",
      files = { ["main.typ"] = "= Shop\n\nA small shop.\n\n== Prices\n\n- apple: 3\n- pear: 5\n" },
      open = { "main.typ" },
      lesson = true,
      par = 0,
    },
    {
      id = "rust",
      title = "Rust and crates",
      goal = "In Cargo.toml, crates.nvim shows the last version of each dependency, from crates.io. "
        .. "K on a crate shows its versions and features, and <leader>ca updates it. In src/main.rs, "
        .. "<leader>cR shows the code actions of rust-analyzer, and <leader>dr lists the targets to debug.",
      keys = { "<leader>cR", "<leader>dr" },
      help = "crates",
      files = {
        ["Cargo.toml"] = '[package]\nname = "shop"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nserde = "1.0.100"\n',
        ["src/main.rs"] = 'fn main() {\n    println!("shop");\n}\n',
      },
      open = { "Cargo.toml" },
      lesson = true,
      par = 0,
    },
    {
      id = "challenge",
      title = "Clean the imports",
      goal = "app.ts imports tax and does not use it, and uses total and does not import it. Fix both.",
      keys = { "dj", "<leader>cM" },
      files = ts_project('import { tax } from "./tax";\n\nconsole.log(total([3, 5]));\n'),
      file = "app.ts",
      target = 'import { total } from "./cart";\n\nconsole.log(total([3, 5]));\n',
      challenge = true,
      -- dj deletes the unused import and the empty line after it: shorter than <leader>co.
      par = 5,
      slow = 20,
      solution = {
        diagnosed("Cannot find name 'total'"),
        mapped("<leader>cM"),
        "dj",
        -- The fix of a missing import reads the diagnostics of the text after dj.
        diagnosed("Cannot find name 'total'", 1),
        "<leader>cM",
      },
    },
  },
}
