local api = vim.api
local ansi = require("nvimpager/ansi2highlight")

-- Inspect the actual buffer highlights, rather than only the parser state.
local function foreground_at(row, col)
  for _, mark in ipairs(api.nvim_buf_get_extmarks(0, -1, 0, -1,
                                                {details = true})) do
    local start_row, start_col, detail = mark[2], mark[3], mark[4]
    if detail.hl_group and detail.end_row
      and (row > start_row or row == start_row and col >= start_col)
      and (row < detail.end_row or row == detail.end_row and col < detail.end_col)
    then
      return api.nvim_get_hl(0, {name = detail.hl_group, link = false}).fg or -1
    end
  end
  return -1
end

local function show(lines)
  vim.cmd("enew!")
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  ansi.run()
end

-- A stream may end while a color is active, without a trailing SGR reset.
show({"prefix \27[31mred", "still red"})
vim.fn.assert_equal(0xff0000, foreground_at(0, #"prefix \27[31m"),
                    "color after final SGR on first line")
vim.fn.assert_equal(0xff0000, foreground_at(1, #"still re"),
                    "color continues to the end of the buffer")

-- A later escape changes the active color, and a reset still ends that color.
show({"\27[31mred\27[32mgreen\27[0mplain"})
vim.fn.assert_equal(0xff0000, foreground_at(0, #"\27[31m"), "red span")
vim.fn.assert_equal(0x008000, foreground_at(0, #"\27[31mred\27[32m"),
                    "green span")
vim.fn.assert_notequal(0x008000, foreground_at(0, #"\27[31mred\27[32mgreen\27[0m"),
                       "reset before plain text")

-- Processing a second buffer starts at its own first line, not the previous
-- buffer's last escape position.
show({"\27[34mone", "two", "three\27[0m"})
show({"prefix \27[31mred"})
vim.fn.assert_equal(0xff0000, foreground_at(0, #"prefix \27[31m"),
                    "final color in the next buffer")
vim.fn.assert_notequal(0xff0000, foreground_at(0, 0),
                       "prefix of the next buffer remains uncolored")
