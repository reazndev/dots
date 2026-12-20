vim.pack.add({ "https://github.com/MeanderingProgrammer/render-markdown.nvim" })

require("render-markdown").setup({
  enabled = false,
  -- snacks draws the image itself, so the link needs no icon
  link = { image = "" },
})

-- Neovim doesn't start tree-sitter for markdown on its own, and without it
-- there is no bold, italic or list highlighting
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function() vim.treesitter.start() end,
})

-- snacks.image has no off switch once attached, so hide every image while a
-- buffer isn't in render mode
local find_visible = Snacks.image.doc.find_visible
Snacks.image.doc.find_visible = function(buf, cb)
  if not vim.b[buf].markdown_render then return cb({}) end
  find_visible(buf, cb)
end

local function toggle_render()
  local buf = vim.api.nvim_get_current_buf()
  local on = not vim.b[buf].markdown_render
  vim.b[buf].markdown_render = on
  require("render-markdown").set_buf(on)
  if on then
    Snacks.image.doc.attach(buf)
    pcall(vim.api.nvim_exec_autocmds, "BufWinEnter", { group = "snacks.image.inline." .. buf, buffer = buf })
  else
    Snacks.image.placement.clean(buf)
  end
end

vim.keymap.set("n", "<leader>m", toggle_render, { desc = "Toggle markdown render mode" })
