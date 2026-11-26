return {
  {
    "mfussenegger/nvim-dap",
    keys = {
      {
        "<leader>dx",
        function()
          require("dap").clear_breakpoints()
        end,
        desc = "Clear All Breakpoints",
      },
    },
    opts = function()
      local dap = require("dap")
      local frontend_filetypes = {
        "typescript",
        "javascript",
        "typescriptreact",
        "javascriptreact",
        "vue",
        "svelte",
        "astro",
      }
      local chrome_configuration_name = "Launch Chrome against dev server"

      for _, filetype in ipairs({ "vue", "svelte", "astro" }) do
        if not dap.configurations[filetype] then
          dap.configurations[filetype] = {}
          for _, configuration in ipairs(dap.configurations.typescript or {}) do
            if configuration.request == "attach" then
              table.insert(dap.configurations[filetype], vim.deepcopy(configuration))
            end
          end
        end
      end

      for _, filetype in ipairs(frontend_filetypes) do
        dap.configurations[filetype] = dap.configurations[filetype] or {}
        local has_chrome_configuration = false
        for _, configuration in ipairs(dap.configurations[filetype]) do
          has_chrome_configuration = has_chrome_configuration or configuration.name == chrome_configuration_name
        end
        if not has_chrome_configuration then
          table.insert(dap.configurations[filetype], {
            type = "pwa-chrome",
            request = "launch",
            name = chrome_configuration_name,
            url = function()
              return vim.fn.input("Dev server URL: ", "http://localhost:5173")
            end,
            webRoot = "${workspaceFolder}",
            sourceMaps = true,
          })
        end
      end
    end,
  },
}
