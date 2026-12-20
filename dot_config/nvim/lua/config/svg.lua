-- SVG files stay editable XML; <leader>m opens the rendered image in a split
-- beside them, redrawn on each save

local function render(src, preview)
  -- snacks caches conversions by file path, so each render needs a new file
  local file = vim.fn.tempname() .. ".svg"
  vim.fn.writefile(vim.api.nvim_buf_get_lines(src, 0, -1, false), file)
  Snacks.image.placement.clean(preview)
  Snacks.image.placement.new(preview, file, { conceal = true, auto_resize = true })
end

local function close(src)
  local preview = vim.b[src].svg_preview
  vim.b[src].svg_preview = nil
  pcall(vim.api.nvim_del_augroup_by_name, "svg_preview_" .. src)
  if preview and vim.api.nvim_buf_is_valid(preview) then
    Snacks.image.placement.clean(preview)
    vim.api.nvim_buf_delete(preview, { force = true })
  end
end

local function open(src)
  local preview = vim.api.nvim_create_buf(false, true)
  vim.bo[preview].filetype = "image"
  vim.bo[preview].modifiable = false
  vim.b[src].svg_preview = preview

  local src_win = vim.api.nvim_get_current_win()
  vim.api.nvim_open_win(preview, false, { split = "right", win = src_win })
  render(src, preview)

  local group = vim.api.nvim_create_augroup("svg_preview_" .. src, { clear = true })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    buffer = src,
    callback = function() render(src, preview) end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = preview,
    callback = function() vim.schedule(function() close(src) end) end,
  })
end

local function toggle_preview()
  local src = vim.api.nvim_get_current_buf()
  if vim.b[src].svg_preview then close(src) else open(src) end
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "svg",
  callback = function(e)
    vim.keymap.set("n", "<leader>m", toggle_preview, { buffer = e.buf, desc = "Toggle SVG preview" })
  end,
})
