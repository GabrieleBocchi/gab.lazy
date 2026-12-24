-- More standard Vim: registers, marks and jumps, visual block, :s and :g, undo, text objects.
local util = require("gab.dojo.util")

-- The text of the chapter comes from a fixed seed; vary gives a new one for each seed.
local function varied(ex, make)
  ex.vary = make
  return vim.tbl_extend("keep", ex, make(util.rng(0)))
end

local function lines(list)
  return table.concat(list, "\n") .. "\n"
end

local function par(keys)
  return #util.tokens(keys)
end

local words = { "apple", "pear", "plum", "lemon", "mango", "peach", "cherry", "melon", "grape", "olive" }

return {
  title = "More Vim",
  about = "registers, marks, visual block, :s",
  vim = true,
  exercises = {
    varied({
      id = "registers",
      title = "The yank register",
      keys = { "yiw", "viw", '"0', "p" },
      help = "quote0",
      hints = {
        'A delete puts its text in the unnamed register, but "0 keeps the last yank. In visual mode, p replaces the selection.',
        'y i w j d d $ v i w " 0 p',
      },
    }, function(rng)
      local fruit = rng.pick(words)
      local junk = rng.pick({ "junk", "noise", "trash", "clutter" })
      return {
        goal = ('Delete the line "%s", then replace TODO with the word after "fruit:" on line 1.'):format(junk),
        text = lines({ "fruit: " .. fruit, junk, "fruit: TODO" }),
        cursor = { 1, 7 },
        target = lines({ "fruit: " .. fruit, "fruit: " .. fruit }),
        par = 13,
        solution = { 'yiwjdd$viw"0p' },
      }
    end),
    varied({
      id = "block-insert",
      title = "Insert on many lines",
      goal = 'Start every line with "- ", in one change.',
      keys = { "<C-v>", "I" },
      help = "v_b_I",
      hints = {
        "Ctrl+v selects a block. I inserts before the block on every line, when you press Esc.",
        "<C-v> 2 j I - <Space> <Esc>",
      },
    }, function(rng)
      local list = rng.sample(words, rng.int(3, 6))
      return {
        text = lines(list),
        cursor = { 1, 0 },
        target = lines(vim.tbl_map(function(w)
          return "- " .. w
        end, list)),
        par = 7,
        solution = { ("<C-v>%djI- <Esc>"):format(#list - 1) },
      }
    end),
    varied({
      id = "marks",
      title = "Marks",
      keys = { "m", "'", "`", "''" },
      help = "mark-motions",
      hints = {
        "ma puts mark a on the cursor. 'a jumps back to its line, `a to its exact place. '' jumps back after a jump.",
        "m a G d d ' a p",
      },
    }, function(rng)
      local list = rng.sample(words, 8)
      local row = rng.int(2, 4)
      local target = vim.list_slice(list, 1, 7)
      table.insert(target, row + 1, list[8])
      return {
        goal = ("Move the last line, %s, to below the line of the cursor."):format(list[8]),
        text = lines(list),
        cursor = { row, 0 },
        target = lines(target),
        par = 8,
        solution = { "maGdd'ap" },
      }
    end),
    varied({
      id = "jumps",
      title = "Jump back",
      keys = { "<C-o>", "<C-i>" },
      help = "CTRL-O",
      hints = {
        "A search is a jump. Ctrl+o goes back to where you were before it, Ctrl+i goes forward again.",
        "/ m i s s i n g <CR> A ; <Esc> <C-o> .",
      },
    }, function(rng)
      local here, there = rng.int(5, 7), rng.int(10, 12)
      local list, target = {}, {}
      for i = 1, 12 do
        list[i] = i == there and "let missing = 0" or ("let %s = %d"):format(string.char(96 + i), i)
        target[i] = (i == here or i == there) and list[i] .. ";" or list[i]
      end
      return {
        goal = 'Add ";" at the end of the line with "missing". Then jump back with Ctrl+o and repeat the change on this line.',
        text = lines(list),
        cursor = { here, 0 },
        target = lines(target),
        par = 14,
        solution = { "/missing<CR>A;<Esc><C-o>." },
      }
    end),
    varied({
      id = "substitute",
      title = "Substitute in the file",
      keys = { ":%s" },
      help = ":substitute",
      hints = {
        ":s/old/new/ changes the first match in the line. % runs it on every line, g changes every match of a line.",
        ": % s / old / new / g <CR>",
      },
    }, function(rng)
      local pair = rng.pick({
        { "colour", "color" },
        { "centre", "center" },
        { "grey", "gray" },
        { "theatre", "theater" },
        { "metre", "meter" },
      })
      local old, new = pair[1], pair[2]
      local function text(word)
        return lines({
          ("The %s of the wall."):format(word),
          "A line with nothing to change.",
          ("One %s, two %s."):format(word, word),
          ("The last %s."):format(word),
        })
      end
      local keys = (":%%s/%s/%s/g<CR>"):format(old, new)
      return {
        goal = ('Change every "%s" in the file to "%s".'):format(old, new),
        text = text(old),
        cursor = { 1, 0 },
        target = text(new),
        par = par(keys),
        solution = { keys },
      }
    end),
    varied({
      id = "global",
      title = "Run a command on matching lines",
      keys = { ":g" },
      help = ":global",
      hints = { ":g/pattern/ runs a command on every line that matches. d deletes the line.", ": g / WORD / d <CR>" },
    }, function(rng)
      local word = rng.pick({ "DEBUG", "TRACE", "TEMP" })
      local keep = rng.sample(words, 4)
      local list, target = {}, {}
      for i, w in ipairs(keep) do
        target[#target + 1] = "keep " .. w
        list[#list + 1] = "keep " .. w
        if i % 2 == 1 or rng.int(2) == 1 then
          list[#list + 1] = ("%s value %d"):format(word, i)
        end
      end
      local keys = (":g/%s/d<CR>"):format(word)
      return {
        goal = ('Delete every line with "%s".'):format(word),
        text = lines(list),
        cursor = { 1, 0 },
        target = lines(target),
        par = par(keys),
        solution = { keys },
      }
    end),
    {
      id = "undo",
      title = "Undo and redo",
      goal = 'Three changes added the "wrong" lines. Undo all three, then redo the first one.',
      keys = { "u", "<C-r>" },
      help = "undo-redo",
      text = "right\n",
      cursor = { 1, 0 },
      -- The changes come after the file opens, so they are in its undo history.
      after = function()
        for i = 1, 3 do
          -- Setting undolevels ends the undo block, so each line is a change of its own.
          vim.bo.undolevels = vim.bo.undolevels
          vim.cmd(("normal! Gowrong %d\27"):format(i))
        end
        vim.cmd("normal! gg")
      end,
      target = "right\nwrong 1\n",
      par = 3,
      hints = { "u undoes a change, a count undoes more. Ctrl+r redoes what u undid.", "3 u <C-r>" },
      solution = { "3u<C-r>" },
    },
    varied({
      id = "paragraphs",
      title = "Paragraphs",
      goal = "Delete the second paragraph and the empty line after it.",
      keys = { "dap", "ip" },
      help = "ap",
      hints = { "ip is a paragraph, ap takes the empty line after it too.", "d a p" },
    }, function(rng)
      local w = rng.sample(words, 6)
      return {
        text = lines({
          "First " .. w[1],
          "and " .. w[2] .. ".",
          "",
          "Second " .. w[3],
          "and " .. w[4] .. ".",
          "",
          "Third " .. w[5],
          "and " .. w[6] .. ".",
        }),
        cursor = { 4, 0 },
        target = lines({ "First " .. w[1], "and " .. w[2] .. ".", "", "Third " .. w[5], "and " .. w[6] .. "." }),
        par = 3,
        solution = { "dap" },
      }
    end),
    varied({
      id = "tags",
      title = "Inside a tag",
      keys = { "cit", "at" },
      help = "it",
      hints = { "it is the text inside a tag, at the tag with its text.", "c i t new <Esc>" },
    }, function(rng)
      local old, new = unpack(rng.sample(words, 2))
      local function page(word)
        return lines({ "<ul>", ("  <li>%s</li>"):format(word), "</ul>" })
      end
      return {
        goal = ('Change the item "%s" to "%s".'):format(old, new),
        file = "page.html",
        text = page(old),
        cursor = { 2, 6 },
        target = page(new),
        par = 4 + #new,
        solution = { ("cit%s<Esc>"):format(new) },
      }
    end),
    varied({
      id = "numbers",
      title = "Add to a number",
      keys = { "<C-a>", "<C-x>" },
      help = "CTRL-A",
      hints = { "Ctrl+a adds to the next number in the line, Ctrl+x subtracts. A count gives the amount." },
    }, function(rng)
      local n, d = rng.int(100, 900), rng.int(2, 9)
      local up = rng.int(2) == 1
      local name = rng.pick({ "timeout", "port", "retries", "width" })
      return {
        goal = ("Make the number %d, without typing it."):format(up and n + d or n - d),
        text = ("%s = %d\n"):format(name, n),
        cursor = { 1, 0 },
        target = ("%s = %d\n"):format(name, up and n + d or n - d),
        par = 2,
        solution = { ("%d%s"):format(d, up and "<C-a>" or "<C-x>") },
      }
    end),
    {
      id = "functions",
      title = "Jump between functions",
      goal = "Put the cursor at the start of the third function, without changing the text.",
      keys = { "]f", "[f", "]c", "]a" },
      help = "nvim-treesitter-text-objects-move-submod",
      file = "code.lua",
      text = lines({
        "-- Three functions.",
        "local function one()",
        "  return 1",
        "end",
        "",
        "local function two()",
        "  return 2",
        "end",
        "",
        "local function three()",
        "  return 3",
        "end",
      }),
      cursor = { 1, 0 },
      check = function(ctx)
        local text = ctx.lines()
        return ctx.cursor()[1] == 10 and text[1] == "-- Three functions." and #text == 12
      end,
      par = 6,
      hints = {
        "]f goes to the start of the next function, [f to the one before. ]c is the next class, ]a the next argument.",
        "] f ] f ] f",
      },
      solution = { "]f]f]f" },
    },
    varied({
      id = "challenge",
      title = "Clean the log",
      goal = 'Delete the DEBUG lines, and start every other line with "- ".',
      keys = { ":g", ":%s" },
      challenge = true,
    }, function(rng)
      local keep = rng.sample(words, 3)
      local list = {}
      for i, w in ipairs(keep) do
        list[#list + 1] = "DEBUG step " .. i
        list[#list + 1] = "INFO " .. w
      end
      local keys = ":g/DEBUG/d<CR>:%s/^/- /<CR>"
      return {
        text = lines(list),
        cursor = { 1, 0 },
        target = lines(vim.tbl_map(function(w)
          return "- INFO " .. w
        end, keep)),
        par = par(keys),
        solution = { keys },
      }
    end),
  },
}
