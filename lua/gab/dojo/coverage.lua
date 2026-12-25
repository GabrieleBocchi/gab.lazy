-- Which keys of the config the exercises teach. tests/test_dojo.lua fails on a <leader> key that no
-- exercise teaches and that is not in M.skip.
local M = {}

-- Lua patterns on the whole key, with the reason to leave the keys out.
M.skip = {
  { "^<leader>h$", "the dojo itself" },
  { "^<leader>gS$", "Octo maps it after the git stash picker, so it searches GitHub" },
  { "^<leader>cF$", "it needs a file with an injected language, like code blocks in Markdown" },
}

---@param keys string
---@return string the keys in one spelling, with <leader> for the leader key
function M.norm(keys)
  local util = require("gab.dojo.util")
  local lead = util.tokens("<leader>")[1]
  local out = {}
  for _, token in ipairs(util.tokens(keys)) do
    out[#out + 1] = token == lead and "<leader>" or token
  end
  return table.concat(out)
end

-- The global keys and the ones of the current buffer, like the LSP keys that LazyVim maps on attach.
---@param modes string[]
---@return { mode: string, lhs: string, desc: string }[]
function M.keymaps(modes)
  local out, seen = {}, {}
  for _, mode in ipairs(modes) do
    for _, m in ipairs(vim.list_extend(vim.api.nvim_buf_get_keymap(0, mode), vim.api.nvim_get_keymap(mode))) do
      local desc = m.desc
      local skip = not desc
        or desc == ""
        or desc:find("^%+")
        or desc == "which_key_ignore"
        or desc:find("^which%-key%-trigger")
        or m.lhs:find("^<Plug>")
      if not skip then
        local lhs = M.norm(m.lhs)
        local id = mode .. lhs
        if not seen[id] then
          seen[id] = true
          out[#out + 1] = { mode = mode, lhs = lhs, desc = desc }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    return a.lhs == b.lhs and a.mode < b.mode or a.lhs < b.lhs
  end)
  return out
end

---@return table<string, gab.dojo.Exercise[]> exercises by key
function M.taught()
  local dojo = require("gab.dojo")
  local out = {}
  for _, id in ipairs(dojo.ids()) do
    local ex = dojo.get(id)
    local seen = {}
    for _, key in ipairs(vim.list_extend(vim.list_slice(ex.keys), ex.maps or {})) do
      key = M.norm((key:gsub("^%a:", "")))
      if not seen[key] then
        seen[key] = true
        out[key] = out[key] or {}
        table.insert(out[key], ex)
      end
    end
  end
  return out
end

---@return string? why the dojo leaves the key out
function M.skipped(lhs)
  for _, rule in ipairs(M.skip) do
    if lhs:find(rule[1]) then
      return rule[2]
    end
  end
end

-- The <leader> keys in normal mode that no exercise teaches and that M.skip does not list.
function M.missing()
  local taught = M.taught()
  local out = {}
  for _, km in ipairs(M.keymaps({ "n" })) do
    if vim.startswith(km.lhs, "<leader>") and not taught[km.lhs] and not M.skipped(km.lhs) then
      out[#out + 1] = km.lhs .. "  " .. km.desc
    end
  end
  return out
end

return M
