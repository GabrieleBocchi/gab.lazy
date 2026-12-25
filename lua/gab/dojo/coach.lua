-- Tips for a slow habit, like jjjj, while the user works on an exercise.
local M = {}

-- A key that repeats this many times in a row gets a tip.
M.repeats = 4

local tips = {
  n = {
    j = "Use a count, like 5j, or jump with } and {, or search with /.",
    k = "Use a count, like 5k, or jump with { and }, or search with ?.",
    h = "Jump in the line with f, t, b or 0.",
    l = "Jump in the line with f, t, w, e or $.",
    w = "Use a count, like 3w, or jump to a character with f.",
    b = "Use a count, like 3b, or jump back to a character with F.",
    e = "Use a count, like 3e, or jump to a character with f.",
    x = "Delete more at once: dw, D, or a count like 4x.",
    u = "Too far? Ctrl+r redoes what u undid.",
  },
  i = {
    ["<BS>"] = "Ctrl+w deletes the word before the cursor, Ctrl+u the line.",
  },
}

local arrows = { ["<Up>"] = true, ["<Down>"] = true, ["<Left>"] = true, ["<Right>"] = true }

---@class gab.dojo.Coach
---@field last? string
---@field count integer
---@field tip? string

---@return gab.dojo.Coach
function M.new()
  return { count = 0 }
end

-- Takes the next typed key and the mode before it; returns a new tip, or nil.
---@param c gab.dojo.Coach
---@param key string the key, as vim.fn.keytrans() writes it
---@param mode string
---@param editing boolean the key goes to a file, not to a prompt like the one of a picker
---@return string?
function M.feed(c, key, mode, editing)
  mode = mode:sub(1, 1)
  if arrows[key] and mode == "n" then
    c.last, c.count = nil, 0
    return M.set(c, "Arrows move your hand away: h j k l do the same.")
  end
  if arrows[key] and mode == "i" and editing then
    c.last, c.count = nil, 0
    return M.set(c, "Leave insert mode to move with h j k l. Then dot (.) does the same change again.")
  end
  local id = mode .. key
  c.count = c.last == id and c.count + 1 or 1
  c.last = id
  local tip = tips[mode] and tips[mode][key]
  if tip and c.count == M.repeats then
    return M.set(c, tip)
  end
end

-- What a key of the best solution does, for a user who did not type it.
M.keys = {
  ["."] = "Dot (.) repeats the last change.",
  [";"] = "Semicolon (;) repeats the last f, t, F or T. Comma (,) repeats it backwards.",
  [","] = "Comma (,) repeats the last f, t, F or T, backwards.",
  ["f"] = "f jumps to the next character that you type, t to just before it.",
  ["t"] = "t jumps to just before the next character that you type.",
  ["F"] = "F jumps back to a character that you type.",
  ["*"] = "* searches the word under the cursor. n goes to the next match.",
  ["#"] = "# searches the word under the cursor, backwards.",
  ["n"] = "n goes to the next match of the last search, N to the one before.",
  ["%"] = "% jumps to the bracket that matches the one under the cursor.",
  ["A"] = "A starts insert mode at the end of the line.",
  ["I"] = "I starts insert mode at the first character of the line.",
  ["o"] = "o opens a line below and starts insert mode, O a line above.",
  ["O"] = "O opens a line above and starts insert mode.",
  ["C"] = "C changes the text up to the end of the line.",
  ["D"] = "D deletes the text up to the end of the line.",
  ["J"] = "J joins the next line to this one.",
  ["~"] = "~ switches the case of the character under the cursor.",
  ["}"] = "} jumps to the next empty line, { to the one before.",
  ["{"] = "{ jumps to the empty line before.",
  ["@"] = "@ plays a macro: @a plays register a, @@ the last one.",
  ["&"] = "& repeats the last :s on the current line.",
  ["<C-V>"] = "Ctrl+v selects a block: I or A then types on every line.",
}

-- Not s and S: flash jumps with them in this config.
local inserts = { i = true, a = true, A = true, I = true, o = true, O = true, C = true }
local takes_char = { f = true, t = true, F = true, T = true, r = true, m = true }
takes_char["@"], takes_char['"'], takes_char["'"], takes_char["`"] = true, true, true, true
-- The first key of a command of two keys, like gJ or ]f.
local prefixes = { g = true, z = true, Z = true, ["["] = true, ["]"] = true, ["<C-W>"] = true }
local operators = { d = true, y = true, c = true, [">"] = true, ["<"] = true, ["="] = true }
-- After g, these keys are operators too, like gU.
local g_operators = { ["~"] = true, u = true, U = true, ["?"] = true, q = true, w = true }
local visual = { v = true, V = true, ["<C-V>"] = true }
local ends_visual = { d = true, y = true, c = true, x = true, p = true, P = true, J = true, ["~"] = true }
ends_visual.u, ends_visual.U, ends_visual[">"], ends_visual["<"], ends_visual["<Esc>"] = true, true, true, true, true
local ends_insert = { ["<Esc>"] = true, ["<C-C>"] = true }
local ends_cmdline = { ["<CR>"] = true, ["<Esc>"] = true, ["<C-C>"] = true }

-- The normal mode commands of a key sequence: not the text of insert mode or of the command line, not
-- the second key of a text object or of a command like gJ, and not the character after f or @.
---@param keys string[]
---@return string[]
local function commands(keys)
  local out, i = {}, 1
  local typing, pending, selecting, recording = nil, false, false, false
  while i <= #keys do
    local key = keys[i]
    if typing then
      typing = not typing[key] and typing or nil
    elseif (key == "i" or key == "a") and (selecting or pending) then
      -- A text object: i or a and the key after it.
      i = i + 1
      typing = pending == "c" and ends_insert or nil
      pending = false
    else
      out[#out + 1] = key
      local was = pending
      pending = false
      if key == "q" then
        -- The first q takes a register, the second one ends the recording.
        i = i + (recording and 0 or 1)
        recording = not recording
      elseif key == "g" and g_operators[keys[i + 1] or ""] then
        i, pending = i + 1, true
      elseif prefixes[key] or takes_char[key] then
        i = i + 1
      elseif key == "c" and selecting then
        typing = ends_insert
      elseif key == "c" and keys[i + 1] ~= "i" and keys[i + 1] ~= "a" then
        -- c takes a motion, then types text.
        i = i + (takes_char[keys[i + 1] or ""] and 2 or 1)
        typing = ends_insert
      elseif operators[key] then
        -- dd and an operator on a selection take no motion.
        pending = was ~= key and not selecting and key
      elseif visual[key] then
        selecting = true
      elseif inserts[key] then
        typing, selecting = ends_insert, false
      elseif key == ":" or key == "/" or key == "?" then
        typing, selecting = ends_cmdline, false
      end
      if ends_visual[key] then
        selecting = false
      end
    end
    i = i + 1
  end
  return out
end

-- The tip for the first command of the solution that the user did not type, if it has one.
---@param typed string[]
---@param solution string[]
---@return string?
function M.missed(typed, solution)
  -- Every typed key counts, also the text: the chars after a flash jump cannot be told from commands.
  local used = {}
  for _, key in ipairs(typed) do
    used[key] = true
  end
  for _, key in ipairs(commands(solution)) do
    if not used[key] and M.keys[key] then
      return M.keys[key]
    end
  end
end

function M.set(c, tip)
  if c.tip == tip then
    return nil
  end
  c.tip = tip
  return tip
end

return M
