vim.cmd.colorscheme("default")
vim.g.colors_name = "warm-islands"

local colors = {
  Statement = "#e6b099",
  Constant = "#c6afe0",
  Type = "#e5c890",
  PreProc = "#c6afe0",
}

for group, color in pairs(colors) do
  local highlight = vim.api.nvim_get_hl(0, { name = group, link = false })
  highlight.fg = tonumber(color:sub(2), 16)
  vim.api.nvim_set_hl(0, group, highlight)
end
