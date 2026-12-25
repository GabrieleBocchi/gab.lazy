-- Standard Vim: the keys that every other chapter builds on.
local words = { "apple", "pear", "plum", "lemon", "mango", "peach", "cherry", "melon", "grape", "olive" }

local function lines(list)
  return table.concat(list, "\n") .. "\n"
end

local function par(keys)
  return #require("gab.dojo.util").tokens(keys)
end

return {
  title = "Basics",
  about = "the standard Vim keys",
  vim = true,
  exercises = {
    {
      id = "insert",
      title = "Insert and append",
      goal = "Change the line to: Hello, world!",
      keys = { "i", "a", "A", "e", "<Esc>" },
      help = "a",
      text = "Hello world\n",
      cursor = { 1, 0 },
      target = "Hello, world!\n",
      par = 7,
      hints = {
        "a inserts after the cursor, A at the end of the line. e jumps to the end of a word.",
        "e a , <Esc> A ! <Esc>",
      },
      solution = { "ea,<Esc>A!<Esc>" },
      vary = function(rng)
        local a, b = unpack(rng.sample(words, 2))
        return {
          goal = ("Change the line to: %s, %s!"):format(a, b),
          text = ("%s %s\n"):format(a, b),
          target = ("%s, %s!\n"):format(a, b),
        }
      end,
    },
    {
      id = "open-line",
      title = "Open a line",
      goal = 'Add the line "alpha" above the line, and "gamma" below it.',
      keys = { "o", "O" },
      help = "o",
      text = "beta\n",
      cursor = { 1, 0 },
      target = "alpha\nbeta\ngamma\n",
      par = 15,
      hints = {
        "o opens a new line below the cursor and starts insert mode there, O opens one above.",
        "O a l p h a <Esc> j o g a m m a <Esc>",
      },
      solution = { "Oalpha<Esc>jogamma<Esc>" },
      vary = function(rng)
        local a, b, c = unpack(rng.sample(words, 3))
        local keys = ("O%s<Esc>jo%s<Esc>"):format(a, c)
        return {
          goal = ('Add the line "%s" above the line, and "%s" below it.'):format(a, c),
          text = b .. "\n",
          target = lines({ a, b, c }),
          par = par(keys),
          solution = { keys },
        }
      end,
    },
    {
      id = "words",
      title = "Move by words",
      goal = 'Delete both words "very".',
      keys = { "w", "b", "dw", "{count}" },
      help = "w",
      text = "This is a very very long line.\n",
      cursor = { 1, 0 },
      target = "This is a long line.\n",
      par = 5,
      hints = {
        "A count repeats a motion: 3w moves three words. dw deletes a word, and dot (.) repeats it.",
        "3w dw .",
      },
      solution = { "3wdw." },
      vary = function(rng)
        local word = rng.pick({ "very", "quite", "really", "rather" })
        local noun = rng.pick({ "line", "road", "story", "list" })
        return {
          goal = ('Delete both words "%s".'):format(word),
          text = ("This is a %s %s long %s.\n"):format(word, word, noun),
          target = ("This is a long %s.\n"):format(noun),
        }
      end,
    },
    {
      id = "line-ends",
      title = "Line ends",
      goal = "Add a semicolon at the end of every line.",
      keys = { "A", "j", "." },
      help = "A",
      text = "let a = 1\nlet b = 2\nlet c = 3\n",
      cursor = { 1, 0 },
      target = "let a = 1;\nlet b = 2;\nlet c = 3;\n",
      par = 7,
      hints = { "Do it once with A, then repeat the change with dot (.) on the next lines.", "A ; <Esc> j . j ." },
      solution = { "A;<Esc>j.j." },
      vary = function(rng)
        local n = rng.int(3, 5)
        local text, target = {}, {}
        for i = 1, n do
          text[i] = ("let %s = %d"):format(string.char(96 + i), rng.int(1, 99))
          target[i] = text[i] .. ";"
        end
        local keys = "A;<Esc>" .. ("j."):rep(n - 1)
        return { text = lines(text), target = lines(target), par = par(keys), solution = { keys } }
      end,
    },
    {
      id = "find-char",
      title = "Find a character",
      goal = "Delete the first two arguments: call(gamma).",
      keys = { "f", "t", "dt" },
      help = "f",
      text = "call(alpha, beta, gamma)\n",
      cursor = { 1, 0 },
      target = "call(gamma)\n",
      par = 5,
      hints = { "f{char} jumps to a character. dt{char} deletes until the character.", "w w d t g" },
      solution = { "wwdtg" },
      vary = function(rng)
        local names = { "alpha", "beta", "gamma", "delta", "omega", "kappa", "sigma", "theta" }
        local a, b, c
        repeat
          a, b, c = unpack(rng.sample(names, 3))
        until not (a .. ", " .. b .. ", "):find(c:sub(1, 1), 1, true)
        return {
          goal = ("Delete the first two arguments: call(%s)."):format(c),
          text = ("call(%s, %s, %s)\n"):format(a, b, c),
          target = ("call(%s)\n"):format(c),
          solution = { "wwdt" .. c:sub(1, 1) },
        }
      end,
    },
    {
      id = "find-back",
      title = "Find backward and repeat",
      goal = "Change both + to -.",
      keys = { "F", "T", ";", "," },
      help = ";",
      text = "total = a + b + c\n",
      cursor = { 1, 16 },
      target = "total = a - b - c\n",
      par = 6,
      hints = {
        "F{char} and T{char} find a character to the left. Semicolon (;) repeats the last f, t, F or T, and "
          .. "comma (,) repeats it the other way. Dot (.) repeats the change.",
        "F + r - ; .",
      },
      solution = { "F+r-;." },
    },
    {
      id = "line-rest",
      title = "The rest of the line",
      goal = "Delete the comment on line 1, and change line 2 to: total = 3",
      keys = { "D", "C" },
      help = "D",
      text = "print(x) -- debug\ntotal = 2 * price\n",
      cursor = { 1, 0 },
      target = "print(x)\ntotal = 3\n",
      par = 8,
      hints = {
        "D deletes from the cursor to the end of the line. C does the same and starts insert mode.",
        "f <Space> D j w C 3 <Esc>",
      },
      solution = { "f DjwC3<Esc>" },
    },
    {
      id = "replace",
      title = "Fix typos",
      goal = "Fix the two typos: The quick brown fox.",
      keys = { "r", "x", "f" },
      help = "r",
      text = "Thr quiick brown fox.\n",
      cursor = { 1, 0 },
      target = "The quick brown fox.\n",
      par = 6,
      hints = { "r{char} replaces one character, x deletes one.", "e r e f i x" },
      solution = { "erefix" },
    },
    {
      id = "join",
      title = "Join lines and change case",
      goal = "Make one line: Hello world",
      keys = { "~", "J" },
      help = "J",
      text = "hello\nworld\n",
      cursor = { 1, 0 },
      target = "Hello world\n",
      par = 2,
      hints = { "~ switches the case of a character. J joins the next line." },
      solution = { "~J" },
      vary = function(rng)
        local a, b = unpack(rng.sample(words, 2))
        local line = a:sub(1, 1):upper() .. a:sub(2) .. " " .. b
        return { goal = "Make one line: " .. line, text = lines({ a, b }), target = line .. "\n" }
      end,
    },
    {
      id = "lines",
      title = "Delete lines",
      goal = 'Delete the three "drop" lines.',
      keys = { "dd", "{count}" },
      help = "dd",
      text = "keep 1\ndrop\ndrop\ndrop\nkeep 2\n",
      cursor = { 1, 0 },
      target = "keep 1\nkeep 2\n",
      par = 4,
      hints = { "dd deletes a line. A count before it deletes more lines.", "j 3 d d" },
      solution = { "j3dd" },
      vary = function(rng)
        local n = rng.int(2, 7)
        local text = { "keep 1" }
        for _ = 1, n do
          text[#text + 1] = "drop"
        end
        text[#text + 1] = "keep 2"
        return {
          goal = ('Delete the %d "drop" lines.'):format(n),
          text = lines(text),
          solution = { ("j%ddd"):format(n) },
        }
      end,
    },
    {
      id = "yank-paste",
      title = "Copy and paste lines",
      goal = "Put the lines in order, then copy the last line below itself.",
      keys = { "dd", "p", "yy", "G" },
      help = "yy",
      -- Words, not letters: o and the word typed again would be shorter than yy p.
      text = "two\none\nthree\n",
      cursor = { 1, 0 },
      target = "one\ntwo\nthree\nthree\n",
      par = 7,
      hints = { "dd cuts a line and p puts it below. yy copies a line, G goes to the last line.", "d d p G y y p" },
      solution = { "ddpGyyp" },
    },
    {
      id = "search",
      title = "Search and repeat",
      goal = 'Change every "red" to "blue".',
      keys = { "/", "n", "cw", "." },
      help = "/",
      text = "The red car and the red bike are red.\n",
      cursor = { 1, 0 },
      target = "The blue car and the blue bike are blue.\n",
      par = 16,
      hints = {
        "Search with /, change the word with cw, then n goes to the next match and dot (.) repeats the change.",
        "/ r e d <CR> c w b l u e <Esc> n . n .",
      },
      solution = { "/red<CR>cwblue<Esc>n.n." },
      vary = function(rng)
        local old, new = unpack(rng.sample({ "red", "blue", "green", "black", "white", "pink" }, 2))
        local function text(c)
          return ("The %s car and the %s bike are %s.\n"):format(c, c, c)
        end
        local keys = ("/%s<CR>cw%s<Esc>n.n."):format(old, new)
        return {
          goal = ('Change every "%s" to "%s".'):format(old, new),
          text = text(old),
          target = text(new),
          par = par(keys),
          solution = { keys },
        }
      end,
    },
    {
      id = "dot",
      title = "Repeat with the dot",
      goal = 'Start every line with "- ".',
      keys = { "I", "." },
      help = ".",
      text = "apple\npear\nfig\nplum\n",
      cursor = { 1, 0 },
      target = "- apple\n- pear\n- fig\n- plum\n",
      par = 10,
      hints = {
        "I inserts at the start of the line. Dot (.) repeats the whole insert.",
        "I - <Space> <Esc> j . j . j .",
      },
      solution = { "I- <Esc>j.j.j." },
      vary = function(rng)
        local list = rng.sample(words, rng.int(3, 5))
        local keys = "I- <Esc>" .. ("j."):rep(#list - 1)
        return {
          text = lines(list),
          target = lines(vim.tbl_map(function(w)
            return "- " .. w
          end, list)),
          par = par(keys),
          solution = { keys },
        }
      end,
    },
    {
      id = "indent",
      title = "Visual mode",
      goal = "Indent the two print lines once.",
      keys = { "V", ">", "<Esc>" },
      help = ">",
      text = "if ok then\nprint(1)\nprint(2)\nend\n",
      cursor = { 1, 0 },
      target = function()
        local indent = (" "):rep(vim.fn.shiftwidth())
        return ("if ok then\n%sprint(1)\n%sprint(2)\nend\n"):format(indent, indent)
      end,
      -- >j indents the two lines too: the exercise is about visual mode.
      uses = { "V" },
      par = 5,
      hints = {
        "V selects whole lines, > indents them. The selection stays, to indent again: Esc ends it.",
        "j V j > <Esc>",
      },
      solution = { "jVj><Esc>" },
    },
    {
      id = "macro",
      title = "Record a macro",
      goal = "Make every line like this: * apple;",
      keys = { "q", "@", "{count}" },
      help = "q",
      text = "apple\npear\nfig\nplum\n",
      cursor = { 1, 0 },
      target = "* apple;\n* pear;\n* fig;\n* plum;\n",
      par = 14,
      hints = {
        "qa records the keys into register a, q stops. A count before @a plays them that many times. End the recording on the next line.",
        "q a I * <Space> <Esc> A ; <Esc> j q 3 @ a",
      },
      solution = { "qaI* <Esc>A;<Esc>jq3@a" },
      vary = function(rng)
        local list = rng.sample(words, rng.int(4, 7))
        return {
          goal = ("Make every line like this: * %s;"):format(list[1]),
          text = lines(list),
          target = lines(vim.tbl_map(function(w)
            return "* " .. w .. ";"
          end, list)),
          solution = { ("qaI* <Esc>A;<Esc>jq%d@a"):format(#list - 1) },
        }
      end,
    },
    {
      id = "challenge",
      title = "One line",
      goal = "Make one line: red, green, blue",
      keys = { "A", ".", "J" },
      help = "J",
      text = "red\ngreen\nblue\n",
      cursor = { 1, 0 },
      target = "red, green, blue\n",
      par = 8,
      challenge = true,
      solution = { "A,<Esc>j.kJJ" },
      vary = function(rng)
        local list = rng.sample(words, 3)
        local line = table.concat(list, ", ")
        return { goal = "Make one line: " .. line, text = lines(list), target = line .. "\n" }
      end,
    },
  },
}
