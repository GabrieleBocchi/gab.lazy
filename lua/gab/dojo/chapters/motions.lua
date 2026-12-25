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

-- The shortest :s/old/new/ that makes the change: the part of the word that changes, with as much of the
-- word around it as it needs to match only there.
local function shortest_change(word, new, text, target)
  local best
  for i = 1, #word do
    for j = i - 1, #word do
      local before, after = word:sub(1, i - 1), word:sub(j + 1)
      local pattern = word:sub(i, j)
      if pattern ~= "" and vim.startswith(new, before) and vim.endswith(new, after) and #before + #after <= #new then
        local replacement = new:sub(#before + 1, #new - #after)
        local changed = text:gsub(vim.pesc(pattern), (replacement:gsub("%%", "%%%%")))
        if changed == target and (not best or #pattern + #replacement < #best[1] + #best[2]) then
          best = { pattern, replacement }
        end
      end
    end
  end
  return best[1], best[2]
end

-- The shortest pattern that matches every line to delete and no other line, with smartcase.
local function shortest_match(drop, keep)
  local first = drop[1]
  for len = 1, #first do
    for i = 1, #first - len + 1 do
      local pattern = first:sub(i, i + len - 1)
      local plain = pattern:match("^[%w ]+$")
      local function has(line)
        if pattern:lower() == pattern then
          return line:lower():find(pattern, 1, true) ~= nil
        end
        return line:find(pattern, 1, true) ~= nil
      end
      if plain and vim.iter(drop):all(has) and not vim.iter(keep):any(has) then
        return pattern
      end
    end
  end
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
        'A delete puts its text in the unnamed register, but "0 keeps the last yank. In visual mode, p replaces '
          .. "the selection.",
        'y e j d d v e " 0 p',
      },
    }, function(rng)
      -- A long word: typing it again costs more than the register.
      local fruit = rng.pick({ "blueberry", "pineapple", "raspberry", "blackberry", "strawberry", "watermelon" })
      local junk = rng.pick({ "junk", "noise", "trash", "clutter" })
      return {
        goal = ('Delete the line "%s", then replace TODO with the word after "fruit:" on line 1.'):format(junk),
        text = lines({ "fruit: " .. fruit, junk, "I like TODO a lot." }),
        cursor = { 1, 7 },
        target = lines({ "fruit: " .. fruit, ("I like %s a lot."):format(fruit) }),
        -- The cursor keeps its column after dd: it is on TODO.
        par = 10,
        solution = { 'yejddve"0p' },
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
        "<C-v> G I - <Space> <Esc>",
      },
    }, function(rng)
      local list = rng.sample(words, rng.int(3, 6))
      return {
        text = lines(list),
        cursor = { 1, 0 },
        target = lines(vim.tbl_map(function(w)
          return "- " .. w
        end, list)),
        par = 6,
        solution = { "<C-v>GI- <Esc>" },
      }
    end),
    varied({
      id = "marks",
      title = "Marks",
      keys = { "m", "'", "`", "''" },
      help = "mark-motions",
      hints = {
        "ma puts mark a on the cursor. 'a jumps back to its line, `a to its exact place. '' jumps back after a jump.",
        "G y y ' ' p",
      },
    }, function(rng)
      -- A copy: the lines after the cursor moved below the last one would be a move too.
      local list = rng.sample(words, 8)
      local row = rng.int(2, 4)
      local target = vim.deepcopy(list)
      table.insert(target, row + 1, list[8])
      return {
        goal = ("Copy the last line, %s, to below the line of the cursor."):format(list[8]),
        text = lines(list),
        cursor = { row, 0 },
        target = lines(target),
        par = 6,
        solution = { "Gyy''p" },
      }
    end),
    varied({
      id = "jumps",
      title = "Jump back",
      keys = { "<C-o>", "<C-i>" },
      help = "CTRL-O",
      hints = {
        "A search is a jump. Ctrl+o goes back to where you were before it, Ctrl+i goes forward again. Only the "
          .. "line with missing has an m.",
        "/ m <CR> y y <C-o> p",
      },
    }, function(rng)
      local here, there = rng.int(5, 7), rng.int(10, 12)
      local list = {}
      for i = 1, 12 do
        list[i] = i == there and "let missing = 0" or ("let %s = %d"):format(string.char(96 + i), i)
      end
      local target = vim.deepcopy(list)
      table.insert(target, here + 1, list[there])
      return {
        goal = 'Copy the line with "missing" below this line: search for it, then jump back with Ctrl+o.',
        text = lines(list),
        cursor = { here, 0 },
        target = lines(target),
        par = 7,
        solution = { "/m<CR>yy<C-o>p" },
      }
    end),
    varied({
      id = "substitute",
      title = "Substitute in the file",
      keys = { ":%s" },
      help = ":substitute",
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
      local pattern, replacement = shortest_change(old, new, text(old), text(new))
      local keys = (":%%s/%s/%s/g<CR>"):format(pattern, replacement)
      return {
        goal = ('Change every "%s" in the file to "%s".'):format(old, new),
        text = text(old),
        cursor = { 1, 0 },
        target = text(new),
        par = par(keys),
        solution = { keys },
        hints = {
          ":s/old/new/ changes the first match in the line. % runs it on every line, g changes every match "
            .. ("of a line. Only the part that changes is enough: %s."):format(pattern),
          table.concat(util.split(keys:gsub("<CR>$", "")), " ") .. " <CR>",
        },
      }
    end),
    varied({
      id = "global",
      title = "Run a command on matching lines",
      keys = { ":g" },
      help = ":global",
    }, function(rng)
      local word = rng.pick({ "DEBUG", "TRACE", "TEMP" })
      -- Five lines to delete, none next to another: dd and . on each would cost more than :g.
      local keep = rng.sample(words, 6)
      local list, target, drop = {}, {}, {}
      local skip = rng.int(2, 6)
      for i, w in ipairs(keep) do
        target[#target + 1] = "keep " .. w
        list[#list + 1] = "keep " .. w
        if i ~= skip then
          drop[#drop + 1] = ("%s value %d"):format(word, i)
          list[#list + 1] = drop[#drop]
        end
      end
      local pattern = shortest_match(drop, target)
      local keys = (":g/%s/d<CR>"):format(pattern)
      return {
        goal = ('Delete every line with "%s".'):format(word),
        text = lines(list),
        cursor = { 1, 0 },
        target = lines(target),
        par = par(keys),
        solution = { keys },
        hints = {
          ":g/pattern/ runs a command on every line that matches. d deletes the line. A pattern that only "
            .. ("these lines have is enough: %s."):format(pattern),
          table.concat(util.split(keys:gsub("<CR>$", "")), " ") .. " <CR>",
        },
      }
    end),
    {
      id = "undo",
      title = "Undo and redo",
      goal = 'Three changes added the "wrong" lines. Bring the text back to how it was after the first change.',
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
      par = 2,
      hints = { "u undoes a change, a count undoes more. Ctrl+r redoes what u undid.", "2 u" },
      solution = { "2u" },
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
      -- Two words, so cw is not enough. The new word starts and ends with other letters than the old words.
      local old, new
      repeat
        old = rng.pick({ "ripe", "green", "big", "sweet" }) .. " " .. rng.pick(words)
        new = rng.pick(words)
      until not vim.iter(vim.split(old, " ")):any(function(w)
          return w:sub(1, 1) == new:sub(1, 1) or w:sub(-1) == new:sub(-1)
        end)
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
        "  local n = 1",
        "  n = n * 2",
        "  return n",
        "end",
        "",
        "local function two()",
        "  local n = 2",
        "  n = n * 2",
        "  return n",
        "end",
        "",
        "local function three()",
        "  local n = 3",
        "  n = n * 2",
        "  return n",
        "end",
      }),
      cursor = { 1, 0 },
      check = function(ctx)
        local text = ctx.lines()
        return ctx.cursor()[1] == 14 and text[1] == "-- Three functions." and #text == 18
      end,
      -- 13j, 14G and G[f are as short: the functions are long, so a count of lines is no shorter.
      par = 3,
      hints = {
        "]f goes to the start of the next function, [f to the one before. A count jumps more functions. ]c is "
          .. "the next class, ]a the next argument.",
        "3 ] f",
      },
      solution = { "3]f" },
    },
    {
      id = "match",
      title = "Matching brackets",
      goal = "Delete the arguments of compute, with the parentheses: result = compute + offset",
      keys = { "%", "d%" },
      help = "%",
      text = "result = compute(a, (b + c) * 2) + offset\n",
      cursor = { 1, 0 },
      target = "result = compute + offset\n",
      par = 3,
      hints = {
        "% jumps to the matching bracket. Before a bracket, it jumps to the match of the next one on the "
          .. "line. d% deletes to the match.",
        "% d %",
      },
      solution = { "%d%" },
    },
    {
      id = "case",
      title = "Change the case",
      goal = "Make the name a constant: SERVER_PORT.",
      keys = { "gU", "gu", "g~" },
      help = "gU",
      text = "local Server_Port = 8080\n",
      cursor = { 1, 9 },
      target = "local SERVER_PORT = 8080\n",
      par = 4,
      hints = {
        "gU makes the text of a motion or a text object upper case, gu lower case, and g~ switches it. "
          .. "gUU, guu and g~~ work on the line.",
        "g U i w",
      },
      solution = { "gUiw" },
    },
    varied({
      id = "challenge",
      title = "Clean the log",
      goal = 'Delete the DEBUG lines, and start every other line with "- ".',
      keys = { ":g", "<C-v>", "I" },
      challenge = true,
    }, function(rng)
      -- Four DEBUG lines, none next to another: dd and . on each would cost more than :g.
      local keep = rng.sample(words, 5)
      local skip = rng.int(1, 5)
      local list = {}
      for i, w in ipairs(keep) do
        list[#list + 1] = "INFO " .. w
        if i ~= skip then
          list[#list + 1] = "DEBUG step " .. i
        end
      end
      local keys = "<C-v>GI- <Esc>:g/D/d<CR>"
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
