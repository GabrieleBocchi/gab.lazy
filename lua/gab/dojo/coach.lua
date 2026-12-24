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
---@return string?
function M.feed(c, key, mode)
  mode = mode:sub(1, 1)
  if arrows[key] and (mode == "n" or mode == "i") then
    c.last, c.count = nil, 0
    return M.set(c, "Arrows move your hand away: in normal mode, h j k l do the same.")
  end
  local id = mode .. key
  c.count = c.last == id and c.count + 1 or 1
  c.last = id
  local tip = tips[mode] and tips[mode][key]
  if tip and c.count == M.repeats then
    return M.set(c, tip)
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
