-- The editing plugins of the config: mini.ai, mini.surround, flash, comments and line moves.
local function ex(e)
  e.id = "edit." .. e.id
  e.file = e.file or "practice.txt"
  e.files = e.files or { [e.file] = e.text }
  e.text = nil
  return e
end

-- flash puts a label after each match: type the label of the match that starts at row, col.
local function flash_label(row, col)
  local function mark()
    local ns = vim.api.nvim_get_namespaces().flash
    local best
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns or -1, { row - 1, 0 }, { row - 1, -1 }, { details = true })) do
      if m[4].virt_text and m[3] >= col and (not best or m[3] < best[3]) then
        best = m
      end
    end
    return best
  end
  return {
    {
      wait = function()
        return mark() ~= nil
      end,
    },
    function()
      return mark()[4].virt_text[1][1]
    end,
  }
end

local paragraph = table.concat({
  "Talk to the team at the start of the day,",
  "then take the task that is at the top.",
  "Tag it, test it, and mark the target as done.",
  "",
}, "\n")
local target_col = vim.split(paragraph, "\n")[3]:find("target") - 1

return {
  title = "Edit",
  about = "text objects, surround, flash",
  exercises = {
    ex({
      id = "quotes",
      title = "Inside any quotes",
      goal = 'Change the text in the quotes to "bye".',
      keys = { "ciq" },
      maps = { "o:i" },
      text = 'say("hello world")\n',
      cursor = { 1, 0 },
      target = 'say("bye")\n',
      par = 7,
      hints = { "q is any quote: ' \" or `. From before the quotes, ci changes the next ones.", "c i q b y e <Esc>" },
      solution = { "ciqbye<Esc>" },
    }),
    ex({
      id = "arguments",
      title = "Arguments",
      goal = "Delete the argument second, with its comma.",
      keys = { "daa" },
      maps = { "o:a" },
      text = "call(first, second, third)\n",
      cursor = { 1, 12 },
      target = "call(first, third)\n",
      par = 3,
      hints = { "a is an argument. aa takes the comma too." },
      solution = { "daa" },
    }),
    ex({
      id = "next",
      title = "The next pair",
      goal = "Change b to x without moving first.",
      keys = { "cinb" },
      maps = { "o:i" },
      text = "foo(a) bar(b)\n",
      cursor = { 1, 4 },
      target = "foo(a) bar(x)\n",
      par = 6,
      hints = { "b is any bracket. n after i or a picks the next one, l the last one.", "c i n b x <Esc>" },
      solution = { "cinbx<Esc>" },
    }),
    ex({
      id = "word-parts",
      title = "Parts of a word",
      goal = "Change Case to Big: camelBigWord.",
      keys = { "cie" },
      maps = { "o:i" },
      text = "camelCaseWord\n",
      cursor = { 1, 5 },
      target = "camelBigWord\n",
      par = 7,
      hints = { "e is a part of a word in camelCase or snake_case.", "c i e B i g <Esc>" },
      solution = { "cieBig<Esc>" },
    }),
    ex({
      id = "functions",
      title = "Whole functions",
      goal = "Delete the function drop, with its body.",
      keys = { "daf", "dk" },
      maps = { "o:a" },
      file = "code.lua",
      text = "local function keep()\n  return 1\nend\n\nlocal function drop()\n  return 2\nend\n",
      cursor = { 6, 2 },
      target = "local function keep()\n  return 1\nend\n",
      par = 5,
      hints = {
        "f is a function, from treesitter. af takes all of it. Then dk deletes the empty line and the one above.",
        "d a f d k",
      },
      solution = { "dafdk" },
    }),
    ex({
      id = "surround-add",
      title = "Add quotes around a word",
      goal = 'Put zebra in double quotes: "zebra" apple',
      keys = { "gsa" },
      maps = { "gsa" },
      text = "zebra apple\n",
      cursor = { 1, 0 },
      target = '"zebra" apple\n',
      par = 6,
      hints = { "gsa adds a surrounding around a motion or a text object.", 'g s a i w "' },
      solution = { 'gsaiw"' },
    }),
    ex({
      id = "surround-change",
      title = "Change and delete surroundings",
      goal = 'Make the first line "hello" and remove the parentheses on the second.',
      keys = { "gsr", "gsd" },
      maps = { "gsr", "gsd" },
      text = "'hello'\n(world)\n",
      cursor = { 1, 1 },
      target = '"hello"\nworld\n',
      par = 10,
      hints = { "gsr replaces a surrounding, gsd deletes it. The cursor must be inside.", "g s r ' \" j g s d )" },
      solution = { "gsr'\"jgsd)" },
    }),
    ex({
      id = "surround-tag",
      title = "Wrap in a tag",
      goal = "Make it <strong>bold</strong>.",
      keys = { "gsa", "t" },
      maps = { "gsa" },
      file = "page.html",
      text = "bold\n",
      cursor = { 1, 0 },
      target = "<strong>bold</strong>\n",
      par = 13,
      hints = { "t is a tag: gsa asks for its name.", "g s a i w t s t r o n g <CR>" },
      solution = { "gsaiwtstrong<CR>" },
    }),
    ex({
      id = "comment",
      title = "Comment lines",
      goal = "Comment out the first two lines.",
      keys = { "gc", "gcc" },
      maps = { "gc" },
      file = "code.lua",
      text = "a = 1\nb = 2\nc = 3\n",
      cursor = { 1, 0 },
      target = "-- a = 1\n-- b = 2\nc = 3\n",
      par = 3,
      hints = { "gc comments a motion: gcj takes this line and the next. gcc is one line." },
      solution = { "gcj" },
    }),
    ex({
      id = "move",
      title = "Move lines",
      goal = "Put the lines in order: a, b, c.",
      keys = { "<M-j>", "<M-k>" },
      maps = { "<M-j>" },
      text = "c\na\nb\n",
      cursor = { 1, 0 },
      target = "a\nb\nc\n",
      par = 2,
      hints = { "Alt+j moves the line down, Alt+k up. In visual mode they move the selection." },
      solution = { "<M-j><M-j>" },
    }),
    ex({
      id = "flash",
      title = "Jump with flash",
      goal = 'Put the cursor on the word "target", without changing the text.',
      keys = { "s" },
      maps = { "s" },
      text = paragraph,
      cursor = { 1, 0 },
      check = function(ctx)
        local row, col = unpack(ctx.cursor())
        return vim.deep_equal(ctx.lines(), vim.split(paragraph:gsub("\n$", ""), "\n"))
          and row == 3
          and col == target_col
      end,
      par = 4,
      hints = {
        "s, then the first letters of the word: a label shows on each match. Press the label.",
        "s t a, then the label",
      },
      solution = vim.list_extend({ "sta" }, flash_label(3, target_col)),
    }),
    ex({
      id = "challenge",
      title = "Clean up a call",
      goal = 'Make the line: -- print("new")',
      keys = { "gsr", "ciq", "gcc" },
      maps = { "gsr", "gc" },
      file = "code.lua",
      text = "print('old')\n",
      cursor = { 1, 7 },
      target = '-- print("new")\n',
      par = 15,
      challenge = true,
      solution = { "gsr'\"ciqnew<Esc>gcc" },
    }),
  },
}
