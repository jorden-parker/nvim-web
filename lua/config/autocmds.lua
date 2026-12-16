vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("stylesheet_dashed_words", { clear = true }),
  pattern = { "css", "scss", "less" },
  callback = function()
    vim.opt_local.iskeyword:append("-")
  end,
})

local function clear_search_highlight_off_match()
  if vim.v.hlsearch == 0 then
    return
  end
  local is_counted, search_count = pcall(vim.fn.searchcount)
  if is_counted and search_count.exact_match == 0 then
    vim.schedule(vim.cmd.nohlsearch)
  end
end

vim.api.nvim_create_autocmd("CursorMoved", {
  group = vim.api.nvim_create_augroup("search_highlight_follows_cursor", { clear = true }),
  callback = clear_search_highlight_off_match,
})

LazyVim.format.register(require("fix_on_save"))
