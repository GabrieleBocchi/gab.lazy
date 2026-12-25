-- Copilot and sidekick. All lessons: the tests have no Copilot account and no AI CLI.

local shop = table.concat({
  "local M = {}",
  "",
  "-- The sum of the prices.",
  "function M.total(prices)",
  "  local sum = 0",
  "  for _, p in ipairs(prices) do",
  "    sum = sum + p",
  "  end",
  "  return sum",
  "end",
  "",
  "-- The mean of the prices.",
  "function M.average(prices)",
  "end",
  "",
  "return M",
  "",
}, "\n")

local files = { ["shop.lua"] = shop }

return {
  title = "AI",
  about = "Copilot and sidekick",
  exercises = {
    {
      id = "inline",
      title = "Inline completions",
      goal = "Copilot runs as a language server. Sign in once with :LspCopilotSignIn. In insert mode it "
        .. "shows a suggestion as grey text after the cursor: Tab accepts it, Alt+] and Alt+[ show the "
        .. "next and the previous one. Try it in the body of M.average. Secret files, like .env or "
        .. "keys, never go to Copilot.",
      keys = { "<Tab>", "<M-]>", "<M-[>" },
      help = "lsp-inline_completion",
      files = files,
      git = true,
      open = { "shop.lua" },
      cursor = { 13, 0 },
      lesson = true,
      par = 0,
    },
    {
      id = "nes",
      title = "Next edit suggestions",
      goal = "After an edit, sidekick asks Copilot for the next edits, and shows them as a diff. In normal "
        .. "mode, Tab jumps to the suggestion, and Tab again applies it. Rename sum to total in M.total, "
        .. "and see the suggestion for the other lines. <leader>uN turns the suggestions off and on.",
      keys = { "<Tab>", "<leader>uN" },
      help = "sidekick.nvim-sidekick.nvim-features",
      files = files,
      git = true,
      open = { "shop.lua" },
      cursor = { 5, 8 },
      lesson = true,
      par = 0,
    },
    {
      id = "cli",
      title = "An AI CLI in a split",
      goal = "sidekick runs AI CLIs, like Claude Code or opencode, in a terminal split. <leader>aa shows "
        .. "and hides the CLI, <leader>as picks the CLI to run, and Ctrl+. moves the focus between "
        .. "the code and the CLI, in every mode.",
      keys = { "<leader>aa", "<leader>as", "<C-.>" },
      maps = { "<leader>aa", "<leader>as", "<C-.>" },
      help = "sidekick.nvim-sidekick.nvim-ai-cli-integration",
      files = files,
      open = { "shop.lua" },
      lesson = true,
      par = 0,
    },
    {
      id = "claude",
      title = "Claude and its sessions",
      goal = "<leader>ac opens Claude Code directly, with the focus on it. <leader>ac or <leader>aa hides "
        .. "the window again: the CLI keeps running, and the same key shows it again. <leader>ad closes "
        .. "the session: it stops the CLI.",
      keys = { "<leader>ac", "<leader>ad" },
      maps = { "<leader>ac", "<leader>ad" },
      help = "sidekick.nvim-sidekick.nvim-commands",
      files = files,
      open = { "shop.lua" },
      lesson = true,
      par = 0,
    },
    {
      id = "send",
      title = "Send code to the CLI",
      goal = "<leader>at sends a reference to the file and the cursor position, <leader>af a reference "
        .. "to the file. In visual mode, <leader>at sends a reference to the selected lines, and "
        .. "<leader>av sends the selected text. Then you write the question in the CLI.",
      keys = { "<leader>at", "<leader>af", "<leader>av" },
      maps = { "<leader>at", "x:<leader>at", "<leader>af", "x:<leader>av" },
      help = "sidekick.nvim-sidekick.nvim-ai-cli-integration",
      files = files,
      open = { "shop.lua" },
      cursor = { 4, 0 },
      lesson = true,
      par = 0,
    },
    {
      id = "prompts",
      title = "Prompts",
      goal = "<leader>ap lists ready prompts: explain, fix, review, tests, diagnostics, changes and more. "
        .. "Each one fills in the context, like {this}, {file} or {diagnostics}, and sends it to the CLI. "
        .. "In visual mode, the prompt is about the selection.",
      keys = { "<leader>ap" },
      maps = { "<leader>ap", "x:<leader>ap" },
      help = "sidekick.nvim-sidekick.nvim-ai-cli-integration",
      files = files,
      open = { "shop.lua" },
      lesson = true,
      par = 0,
    },
    {
      id = "picker",
      title = "Send from a picker",
      goal = "In a snacks picker, like Space f f or Space s g, Alt+a sends the selected items, or the "
        .. "current one, to the CLI.",
      keys = { "<A-a>" },
      help = "sidekick.nvim-sidekick.nvim-ai-cli-integration",
      files = files,
      open = { "shop.lua" },
      lesson = true,
      par = 0,
    },
  },
}
