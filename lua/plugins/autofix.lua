local json_missing_commas = require("json_missing_commas")

return {
  {
    "stevearc/conform.nvim",
    opts = function(_, options)
      options.formatters_by_ft = options.formatters_by_ft or {}
      options.formatters_by_ft["_"] = { "trim_whitespace", "trim_newlines", lsp_format = "prefer" }

      options.formatters = options.formatters or {}
      options.formatters.json_missing_commas = json_missing_commas.conform_formatter
      for _, filetype in ipairs({ "json", "jsonc" }) do
        local formatters = options.formatters_by_ft[filetype] or {}
        table.insert(formatters, 1, "json_missing_commas")
        options.formatters_by_ft[filetype] = formatters
      end
    end,
  },
}
