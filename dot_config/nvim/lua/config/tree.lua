-- nvim-tree replaces netrw; it must be disabled before the plugin loads
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

vim.pack.add({
  "https://github.com/nvim-tree/nvim-web-devicons",
  "https://github.com/nvim-tree/nvim-tree.lua",
})

require("nvim-tree").setup({
  view = { width = 32 },
  renderer = { group_empty = true },
  update_focused_file = { enable = true },
  filters = { git_ignored = false },
  on_attach = function(bufnr)
    local api = require("nvim-tree.api")
    api.config.mappings.default_on_attach(bufnr)
    local opts = { buffer = bufnr, nowait = true }
    vim.keymap.set("n", "l", api.node.open.edit, opts)
    vim.keymap.set("n", "h", api.node.navigate.parent_close, opts)
  end,
})

vim.keymap.set("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Toggle file tree" })
vim.keymap.set("n", "<leader>E", "<cmd>NvimTreeFindFile<cr>", { desc = "Reveal file in tree" })
