vim.pack.add({ "https://github.com/folke/snacks.nvim" })

require("snacks").setup({
  -- Draws images inline in markdown through Ghostty's kitty graphics support
  -- Images attach only through the markdown render toggle, and replace their link text
  image = { enabled = true, doc = { enabled = false, conceal = true } },
  picker = { enabled = true },
})

vim.keymap.set("n", "<leader><space>", function() Snacks.picker.files() end, { desc = "Find files" })
