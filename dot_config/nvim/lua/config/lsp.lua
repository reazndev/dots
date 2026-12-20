vim.pack.add({
  "https://github.com/neovim/nvim-lspconfig",
  "https://github.com/mason-org/mason.nvim",
  "https://github.com/mason-org/mason-lspconfig.nvim",
})

-- Teach lua_ls about the Neovim API so this config doesn't light up with warnings
vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
    },
  },
})

require("mason").setup()
-- Servers installed through :Mason are enabled automatically
require("mason-lspconfig").setup({
  ensure_installed = {
    "lua_ls",
    "rust_analyzer",
    "ts_ls",
    "eslint",
    "angularls",
    "html",
    "cssls",
    "jsonls",
    "yamlls",
    "bashls",
    "pyright",
  },
})
-- clangd comes from the system package, so Mason doesn't know about it
vim.lsp.enable("clangd")
-- jdtls lives in ~/.local/share/jdtls: Mason's registry links Eclipse snapshots that get deleted.
-- It needs Java 25, while the system default stays 21.
vim.lsp.config("jdtls", { cmd_env = { JAVA_HOME = "/usr/lib/jvm/java-25-openjdk" } })
vim.lsp.enable("jdtls")

vim.diagnostic.config({ virtual_text = true, severity_sort = true })
vim.o.completeopt = "menuone,noselect,popup,fuzzy"
vim.o.signcolumn = "yes"

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
    if client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
    end
    local map = function(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
    end
    map("gd", vim.lsp.buf.definition, "Go to definition")
    map("<leader>f", function() vim.lsp.buf.format({ async = true }) end, "Format buffer")
  end,
})
