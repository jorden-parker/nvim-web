return {
  {
    "stevearc/conform.nvim",
    opts = function(_, options)
      options.formatters_by_ft = options.formatters_by_ft or {}
      options.formatters_by_ft["_"] = { "trim_whitespace", "trim_newlines", lsp_format = "prefer" }
    end,
  },
}
