return {
  {
    "nvim-neotest/neotest",
    dependencies = {
      "marilari88/neotest-vitest",
      "nvim-neotest/neotest-jest",
      "thenbe/neotest-playwright",
    },
    opts = {
      adapters = {
        ["neotest-vitest"] = {},
        ["neotest-jest"] = {
          isTestFile = function(file_path)
            return require("neotest-jest.jest-util").defaultIsTestFile(file_path)
              and require("project_tooling").depends_on(file_path, { "jest" })
          end,
        },
        ["neotest-playwright"] = {
          options = {
            persist_project_selection = true,
            enable_dynamic_test_discovery = true,
            is_test_file = function(file_path)
              return require("neotest-playwright.discover").isTestFile(file_path)
                and require("project_tooling").depends_on(file_path, { "@playwright/test", "playwright" })
            end,
          },
        },
      },
    },
  },
}
