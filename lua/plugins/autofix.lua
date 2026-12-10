local json_repair = require("json_repair")

return {
  {
    "stevearc/conform.nvim",
    opts = function(_, options)
      options.formatters_by_ft = options.formatters_by_ft or {}
      options.formatters_by_ft["_"] = { "trim_whitespace", "trim_newlines", lsp_format = "prefer" }

      options.formatters = options.formatters or {}
      options.formatters.json_repair = json_repair.conform_formatter
      for _, filetype in ipairs({ "json", "jsonc" }) do
        local formatters = options.formatters_by_ft[filetype] or {}
        table.insert(formatters, 1, "json_repair")
        options.formatters_by_ft[filetype] = formatters
      end
    end,
  },
}
