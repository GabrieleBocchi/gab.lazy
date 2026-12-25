-- Types the solution of an exercise, as a person would. The tests use it, and so does "watch".
local M = {}

-- The keys of a session skip what plugins type: these are the keys of the user.
local function feed(token)
  require("gab.dojo.session").feedkeys(vim.keycode(token), "mt", false)
end

---@alias gab.dojo.Step string|fun():string|{ wait: fun():boolean, timeout?: integer }

---@class gab.dojo.PlayOpts
---@field delay? integer ms between keys; 0 types each string step at once
---@field active? fun():boolean stop when it returns false
---@field done? fun(ok: boolean, err?: string)
---@field on_key? fun(keys: string) each key or string step, before it goes in

---@param steps gab.dojo.Step[]
---@param opts? gab.dojo.PlayOpts
function M.play(steps, opts)
  opts = opts or {}
  local delay = opts.delay or 0
  local queue = {}
  for _, step in ipairs(steps) do
    -- Without a delay, the keys of a step go in at once: Neovim never waits for the rest of a command.
    if type(step) == "string" and delay > 0 then
      vim.list_extend(queue, require("gab.dojo.util").split(step))
    else
      queue[#queue + 1] = step
    end
  end

  local i = 0
  local function finish(ok, err)
    if opts.done then
      opts.done(ok, err)
    end
  end
  local function send(keys)
    if opts.on_key then
      opts.on_key(keys)
    end
    feed(keys)
  end
  local next_step
  local function later(fn, ms)
    vim.defer_fn(function()
      if opts.active and not opts.active() then
        return finish(false, "stopped")
      end
      fn()
    end, ms)
  end
  next_step = function()
    i = i + 1
    local step = queue[i]
    if step == nil then
      return finish(true)
    end
    if type(step) == "string" then
      send(step)
      return later(next_step, delay)
    end
    if type(step) == "function" then
      send(step())
      return later(next_step, delay)
    end
    local start = vim.uv.now()
    local function poll()
      local ok, ready = pcall(step.wait)
      if ok and ready then
        return later(next_step, delay)
      end
      if vim.uv.now() - start > (step.timeout or 10000) then
        return finish(false, ("step %d did not get ready"):format(i))
      end
      later(poll, 50)
    end
    later(poll, delay)
  end
  later(next_step, delay)
end

return M
