vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("stylesheet_dashed_words", { clear = true }),
  pattern = { "css", "scss", "less" },
  callback = function()
    vim.opt_local.iskeyword:append("-")
  end,
})

LazyVim.format.register(require("fix_all_code_actions"))
