-- The editing plugins of the config: mini.ai, mini.surround, flash, comments and line moves.

local words = { "apple", "pear", "plum", "lemon", "mango", "peach", "cherry", "melon", "grape", "olive" }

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

-- f of flash goes over lines too: with two j before "job", s is the shortest way.
local paragraph = table.concat({
  "Talk to the team, and enjoy the start of the day,",
  "then take the major task at the top of the list.",
  "Test it, fix it, and mark the job as done before lunch.",
  "Write a short note, so that the team knows the state,",
  "and go home when the clock says five.",
  "",
}, "\n")
local target_col = vim.split(paragraph, "\n")[3]:find("job") - 1

return {
  title = "Edit",
  about = "text objects, surround, flash",
  exercises = {
    {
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
      help = "MiniAi-builtin-textobjects",
      vary = function(rng)
        local fn = rng.pick({ "say", "print", "log", "show" })
        local old = rng.pick({ "hello world", "good morning", "see you", "well done" })
        local new = rng.pick(words)
        return {
          goal = ('Change the text in the quotes to "%s".'):format(new),
          text = ('%s("%s")\n'):format(fn, old),
          target = ('%s("%s")\n'):format(fn, new),
          par = 4 + #new,
          solution = { ("ciq%s<Esc>"):format(new) },
        }
      end,
    },
    {
      id = "arguments",
      title = "Arguments",
      goal = "Delete the argument third, with its comma.",
      keys = { "daa" },
      maps = { "o:a" },
      -- The last argument: dW deletes a middle one with its comma too.
      text = "call(first, second, third)\n",
      cursor = { 1, 22 },
      target = "call(first, second)\n",
      par = 3,
      hints = { "a is an argument. aa takes the comma too." },
      solution = { "daa" },
      help = "MiniAi-builtin-textobjects",
      vary = function(rng)
        local a, b, c = unpack(rng.sample(words, 3))
        return {
          goal = ("Delete the argument %s, with its comma."):format(c),
          text = ("call(%s, %s, %s)\n"):format(a, b, c),
          cursor = { 1, #"call(" + #a + 2 + #b + 2 + math.floor(#c / 2) },
          target = ("call(%s, %s)\n"):format(a, b),
        }
      end,
    },
    {
      id = "next",
      title = "The next pair",
      goal = 'Change "red fox" to "cat".',
      keys = { "cinb" },
      maps = { "o:i" },
      -- Two words in the pair: with one, $ and cb are shorter.
      text = "foo(a) bar(red fox)\n",
      cursor = { 1, 4 },
      target = "foo(a) bar(cat)\n",
      par = 8,
      hints = { "b is any bracket. n after i or a picks the next one, l the last one.", "c i n b c a t <Esc>" },
      solution = { "cinbcat<Esc>" },
      help = "MiniAi-builtin-textobjects",
      vary = function(rng)
        local f, g = unpack(rng.sample({ "foo", "bar", "run", "add", "get", "put" }, 2))
        local a = rng.pick({ "a", "b", "c", "d", "n", "m", "x", "y" })
        local b, c, new = unpack(rng.sample(words, 3))
        return {
          goal = ('Change "%s %s" to "%s".'):format(b, c, new),
          text = ("%s(%s) %s(%s %s)\n"):format(f, a, g, b, c),
          cursor = { 1, #f + 1 },
          target = ("%s(%s) %s(%s)\n"):format(f, a, g, new),
          par = 5 + #new,
          solution = { ("cinb%s<Esc>"):format(new) },
        }
      end,
    },
    {
      id = "word-parts",
      title = "Parts of a word",
      goal = "Change Handler to Box: getBoxName.",
      keys = { "cie" },
      maps = { "o:i" },
      -- The new part is shorter by 4 letters and has none of the old ones: R and r are not shorter.
      text = "getHandlerName\n",
      cursor = { 1, 3 },
      target = "getBoxName\n",
      par = 7,
      hints = { "e is a part of a word in camelCase or snake_case.", "c i e B o x <Esc>" },
      solution = { "cieBox<Esc>" },
      help = "MiniAi-builtin-textobjects",
      vary = function(rng)
        local function cap(w)
          return w:sub(1, 1):upper() .. w:sub(2)
        end
        local a, c = unpack(rng.sample(words, 2))
        local old, new
        repeat
          old = rng.pick({ "Handler", "Counter", "Printer", "Builder", "Element", "Message" })
          new = rng.pick({ "Box", "Key", "Map", "Tab", "Row", "Pin", "Fix", "Top" })
        until not old:lower():find("[" .. new:lower() .. "]")
        return {
          goal = ("Change %s to %s: %s%s%s."):format(old, new, a, new, cap(c)),
          text = ("%s%s%s\n"):format(a, old, cap(c)),
          cursor = { 1, #a },
          target = ("%s%s%s\n"):format(a, new, cap(c)),
          par = 4 + #new,
          solution = { ("cie%s<Esc>"):format(new) },
        }
      end,
    },
    {
      id = "functions",
      title = "Whole functions",
      goal = "Delete the function drop, with its body.",
      keys = { "daf" },
      maps = { "o:a" },
      file = "code.lua",
      -- No empty lines, a long body and the cursor in its middle: dap, counts and [f d]f are not shorter.
      text = table.concat({
        "local M = {}",
        "function M.keep()",
        "  return 1",
        "end",
        "function M.drop(list)",
        "  local sum = 0",
        "  for _, n in ipairs(list) do",
        "    if n > 0 then",
        "      sum = sum + n",
        "    else",
        "      sum = sum - n",
        "    end",
        "  end",
        "  print(sum)",
        "  return sum",
        "end",
        "return M",
        "",
      }, "\n"),
      cursor = { 10, 4 },
      target = "local M = {}\nfunction M.keep()\n  return 1\nend\nreturn M\n",
      par = 4,
      hints = {
        "f is a function, from treesitter. af takes all of it. daf leaves an empty line: J joins it to the next one.",
        "d a f J",
      },
      solution = { "dafJ" },
      help = "MiniAi-builtin-textobjects",
    },
    {
      id = "surround-add",
      title = "Add quotes around a word",
      goal = 'Put zebra in double quotes: "zebra" apple',
      keys = { "gsa" },
      maps = { "gsa" },
      text = "zebra apple\n",
      cursor = { 1, 0 },
      target = '"zebra" apple\n',
      par = 5,
      help = "MiniSurround.add()",
      hints = { "gsa adds a surrounding around a motion or a text object: e takes the word.", 'g s a e "' },
      solution = { 'gsae"' },
      vary = function(rng)
        local a, b = unpack(rng.sample(words, 2))
        return {
          goal = ('Put %s in double quotes: "%s" %s'):format(a, a, b),
          text = ("%s %s\n"):format(a, b),
          target = ('"%s" %s\n'):format(a, b),
        }
      end,
    },
    {
      id = "surround-change",
      title = "Change and delete surroundings",
      goal = "Change the single quotes on line 1 to double quotes, and remove the parentheses on line 2.",
      keys = { "gsr", "gsd" },
      maps = { "gsr", "gsd" },
      -- Two words between the quotes and the cursor in the middle: r and x on the ends are not shorter.
      text = "x = 'good morning'\ny = (one + two)\n",
      cursor = { 1, 10 },
      target = 'x = "good morning"\ny = one + two\n',
      par = 10,
      help = "MiniSurround.replace()",
      hints = { "gsr replaces a surrounding, gsd deletes it. The cursor must be inside.", "g s r ' \" j g s d )" },
      solution = { "gsr'\"jgsd)" },
      vary = function(rng)
        local a, b, c, d = unpack(rng.sample(words, 4))
        return {
          text = ("x = '%s %s'\ny = (%s + %s)\n"):format(a, b, c, d),
          cursor = { 1, #"x = '" + #a + 1 },
          target = ('x = "%s %s"\ny = %s + %s\n'):format(a, b, c, d),
        }
      end,
    },
    {
      id = "surround-tag",
      title = "Wrap in a tag",
      goal = "Make it <strong>bold</strong>.",
      keys = { "gsa", "t" },
      maps = { "gsa" },
      file = "page.html",
      text = "bold\n",
      cursor = { 1, 0 },
      target = "<strong>bold</strong>\n",
      par = 12,
      help = "MiniSurround-builtin-surroundings",
      hints = { "t is a tag: gsa asks for its name.", "g s a e t s t r o n g <CR>" },
      solution = { "gsaetstrong<CR>" },
      vary = function(rng)
        local word = rng.pick(words)
        local tag = rng.pick({ "strong", "em", "code", "mark" })
        local keys = ("gsaet%s<CR>"):format(tag)
        return {
          goal = ("Make it <%s>%s</%s>."):format(tag, word, tag),
          text = word .. "\n",
          target = ("<%s>%s</%s>\n"):format(tag, word, tag),
          par = 6 + #tag,
          solution = { keys },
        }
      end,
    },
    {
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
      help = "commenting",
      vary = function(rng)
        local names = rng.sample({ "a", "b", "c", "d", "x", "y", "n" }, 3)
        local text = vim.tbl_map(function(n)
          return ("%s = %d"):format(n, rng.int(1, 9))
        end, names)
        return {
          text = table.concat(text, "\n") .. "\n",
          target = ("-- %s\n-- %s\n%s\n"):format(text[1], text[2], text[3]),
        }
      end,
    },
    {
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
      help = ":m",
      vary = function(rng)
        local a, b, c = unpack(rng.sample(words, 3))
        return {
          goal = ("Put the lines in order: %s, %s, %s."):format(a, b, c),
          text = ("%s\n%s\n%s\n"):format(c, a, b),
          target = ("%s\n%s\n%s\n"):format(a, b, c),
        }
      end,
    },
    {
      id = "flash",
      title = "Jump with flash",
      goal = 'Put the cursor on the word "job", without changing the text.',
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
      par = 3,
      hints = {
        "s, then the first letters of the word: a label shows on each match. Press the label. Here one letter is "
          .. "enough.",
        "s j, then the label",
      },
      solution = vim.list_extend({ "sj" }, flash_label(3, target_col)),
      help = "flash.nvim.txt",
    },
    {
      id = "challenge",
      title = "Clean up a call",
      goal = 'Make the line: -- print("hello")',
      keys = { "gsr", "daa", "gcc" },
      maps = { "gsr", "o:a", "gc" },
      file = "code.lua",
      -- The text in the quotes stays: with a new one, ca' and the closing quote of mini.pairs are shorter.
      text = "print('hello', extra)\n",
      cursor = { 1, 8 },
      target = '-- print("hello")\n',
      par = 12,
      challenge = true,
      solution = { "gsr'\"danagcc" },
      vary = function(rng)
        local word = rng.pick(words)
        local extra = rng.pick({ "true", "nil", "opts", "level" })
        return {
          goal = ('Make the line: -- print("%s")'):format(word),
          text = ("print('%s', %s)\n"):format(word, extra),
          target = ('-- print("%s")\n'):format(word),
        }
      end,
    },
  },
}
