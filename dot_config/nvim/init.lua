vim.g.mapleader = " "

vim.cmd.colorscheme("warm-islands")
vim.opt.clipboard:append("unnamedplus")
vim.o.number = true
vim.o.relativenumber = true

require("config.tree")
require("config.lsp")
require("config.snacks")
require("config.markdown")
require("config.svg")

-- Prose files: `=` wraps to textwidth instead of re-indenting
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "text" },
  callback = function()
    vim.opt_local.textwidth = 100
    -- The sign column would push 100-column lines past the window edge
    vim.opt_local.signcolumn = "no"
    vim.keymap.set({ "n", "x" }, "=", "gw", { buffer = true })
  end,
})
