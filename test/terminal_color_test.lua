-- Set the palette after nvimpager has loaded, as a user config would.
vim.g.terminal_color_1 = "#112233"
vim.g.terminal_color_2 = "not-a-color"
vim.g.terminal_color_9 = "LightBlue"
vim.g.terminal_color_10 = "#445566"
vim.g.terminal_color_12 = "#aabbcc"
vim.g.terminal_color_16 = "#010203"

vim.api.nvim_buf_set_lines(0, 0, -1, false, {
  "\27[31;44mnormal foreground and fallback background\27[0m",
  "\27[91;104mbright colors\27[0m",
  "\27[38;5;10;48;5;1mindexed colors\27[0m",
  "\27[32minvalid color fallback\27[0m",
  "\27[38;5;16mextended color\27[0m",
  "\27[38;2;1;2;3mRGB color\27[0m",
})
require("nvimpager/ansi2highlight").run()

local function assert_hl(name, expected)
  local hl = vim.api.nvim_get_hl(0, {name = name, create = false})
  for field, value in pairs(expected) do
    vim.fn.assert_equal(value, hl[field], name .. " " .. field)
  end
end

assert_hl("NvimPagerFG_112233_BG_blue",
          {fg = 0x112233, ctermfg = 1, bg = 0x0000ff, ctermbg = 4})
assert_hl("NvimPagerFG_add8e6_BG_aabbcc", {fg = 0xadd8e6, bg = 0xaabbcc})
assert_hl("NvimPagerFG_445566_BG_112233",
          {fg = 0x445566, ctermfg = 10, bg = 0x112233, ctermbg = 1})
assert_hl("NvimPagerFG_green_BG_", {fg = 0x008000})
assert_hl("NvimPagerFG_000000_BG_", {fg = 0x000000, ctermfg = 16})
assert_hl("NvimPagerFG_010203_BG_", {fg = 0x010203})

-- Buffer local config takes precedence over the global config.
vim.b.terminal_color_1 = "#654321"
vim.b.terminal_color_4 = "HotPink"
require("nvimpager/ansi2highlight").run()
assert_hl("NvimPagerFG_654321_BG_ff69b4",
          {fg = 0x654321, ctermfg = 1, bg = 0xff69b4, ctermbg = 4})

-- Invalid buffer local values fall back to the global config.
vim.b.terminal_color_1 = "not-a-color"
require("nvimpager/ansi2highlight").run()
assert_hl("NvimPagerFG_112233_BG_ff69b4",
          {fg = 0x112233, ctermfg = 1, bg = 0xff69b4, ctermbg = 4})

-- Invalid buffer local values fall back to the global config, and invalid
-- global values fall back to the default, in a fresh color pair.
vim.api.nvim_buf_set_lines(0, 0, -1, false, {
  "\27[32;44mfresh pair with fallback colors\27[0m",
})
vim.b.terminal_color_2 = "not-a-color"
require("nvimpager/ansi2highlight").run()
assert_hl("NvimPagerFG_green_BG_ff69b4",
          {fg = 0x008000, ctermfg = 2, bg = 0xff69b4, ctermbg = 4})

-- Buffer local config does not leak into other buffers.
vim.cmd("enew!")
vim.api.nvim_buf_set_lines(0, 0, -1, false, {
  "\27[32;44mtext in another buffer\27[0m",
})
require("nvimpager/ansi2highlight").run()
assert_hl("NvimPagerFG_green_BG_blue",
          {fg = 0x008000, ctermfg = 2, bg = 0x0000ff, ctermbg = 4})
