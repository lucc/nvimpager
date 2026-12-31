--- Stream input from a FIFO into a buffer.

-- Neovim defines this object but luacheck doesn't know it.  So we define a
-- shortcut and tell luacheck to ignore it.
local vim = vim      -- luacheck: ignore
local nvim = vim.api -- luacheck: ignore

local ansi2highlight = require("nvimpager/ansi2highlight")

local states = {}

--- Convert the channel line protocol into complete lines.
---
--- Neovim's on_stdout callbacks deliver partial lines as well.  The first
--- item completes the previous partial line, the last item may be a new
--- partial line and items in between are complete lines.
local LineBuffer = {}
LineBuffer.__index = LineBuffer

function LineBuffer.new()
  return setmetatable({ pending = "", crlf = nil }, LineBuffer)
end

function LineBuffer:normalize(line)
  if self.crlf == nil then
    -- Neovim's file reading detects DOS line endings from the first line.
    self.crlf = line:sub(-1) == "\r"
  end
  if self.crlf and line:sub(-1) == "\r" then
    return line:sub(1, -2)
  end
  return line
end

function LineBuffer:feed(data)
  local lines = {}
  if #data == 0 then
    return lines
  end
  if #data == 1 then
    self.pending = self.pending .. data[1]
    return lines
  end
  local first = self.pending .. data[1]
  lines[#lines + 1] = self:normalize(first)
  for index = 2, #data - 1 do
    lines[#lines + 1] = self:normalize(data[index])
  end
  self.pending = data[#data]
  return lines
end

function LineBuffer:finish()
  local lines = {}
  if self.pending ~= "" then
    lines[1] = self:normalize(self.pending)
    self.pending = ""
  end
  return lines
end

local function setup_ansi(state, lines)
  if state.ansi_setup then return end
  for _, line in ipairs(lines) do
    if line:find('\27', 1, true) then
      state.ansi_setup = true
      local buf = state.buf
      local function setup()
        ansi2highlight.setup_conceal()
        nvim.nvim_buf_set_option(0, 'synmaxcol', 0)
        nvim.nvim_win_set_option(0, 'wrap', false)
      end
      if nvim.nvim_get_current_buf() == buf then
        setup()
      else
        nvim.nvim_buf_call(buf, setup)
      end
      return
    end
  end
end

local function append_lines(state, lines)
  if #lines == 0 then return end
  local buf = state.buf
  if not nvim.nvim_buf_is_valid(buf) then return end
  if not state.got_any_line then
    nvim.nvim_buf_set_lines(buf, 0, -1, false, lines)
    state.got_any_line = true
  else
    local count = nvim.nvim_buf_line_count(buf)
    nvim.nvim_buf_set_lines(buf, count, count, false, lines)
  end
  -- The buffer should behave like a freshly read file, not like an edited one.
  nvim.nvim_buf_set_option(buf, 'modified', false)
end

--- Start streaming from fifo into buf.
---
--- @param buf integer the buffer to fill
--- @param fifo string path to the fifo
--- @param on_done function|nil called after EOF with (buf, exit_code)
--- @return integer job id (or <= 0 on failure)
local function start(buf, fifo, on_done)
  local state = {
    buf = buf,
    lines = LineBuffer.new(),
    got_any_line = false,
    ansi_setup = false,
    on_done = on_done,
    job_id = nil,
  }
  states[buf] = state
  nvim.nvim_buf_set_option(buf, 'buftype', 'nofile')
  nvim.nvim_buf_set_option(buf, 'undolevels', -1)
  nvim.nvim_buf_set_option(buf, 'readonly', false)
  nvim.nvim_buf_set_option(buf, 'modifiable', true)
  nvim.nvim_buf_set_option(buf, 'modified', false)

  local job_id = vim.fn.jobstart({'cat', fifo}, {
    stdin = 'null',
    on_stdout = function(_, data)
      if states[buf] ~= state then return end
      local lines = state.lines:feed(data)
      setup_ansi(state, lines)
      append_lines(state, lines)
    end,
    on_exit = function(_, exit_code)
      if states[buf] ~= state then return end
      local lines = state.lines:finish()
      setup_ansi(state, lines)
      append_lines(state, lines)
      states[buf] = nil
      if state.on_done then state.on_done(buf, exit_code) end
    end,
  })
  if job_id <= 0 then
    states[buf] = nil
    if on_done then on_done(buf, job_id) end
    return job_id
  end
  state.job_id = job_id
  return job_id
end

--- Check whether a buffer is still receiving streamed input.
local function is_pending(buf)
  return states[buf] ~= nil
end

--- Stop all streaming jobs without invoking their on_done callbacks.
local function stop()
  for buf, state in pairs(states) do
    states[buf] = nil
    if state.job_id and state.job_id > 0 then
      pcall(vim.fn.jobstop, state.job_id)
    end
  end
end

return {
  start = start,
  is_pending = is_pending,
  stop = stop,
  LineBuffer = LineBuffer,
  _testable = {
    LineBuffer = LineBuffer,
  },
}
