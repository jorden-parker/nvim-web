local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/lua/?.lua;" .. repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local mason_tools = require("mason_tools")

local wait_timeout_milliseconds = 5000

local function create_tool_package(successful_attempt, is_installed_at_start)
  local tool_package = { install_count = 0, is_installed_now = is_installed_at_start == true }
  function tool_package:is_installed()
    return self.is_installed_now
  end
  function tool_package:is_installing()
    return false
  end
  function tool_package:install()
    self.install_count = self.install_count + 1
    self.is_installed_now = self.install_count == successful_attempt
  end
  return tool_package
end

local function create_registry(tool_packages)
  return {
    get_package = function(package_name)
      return tool_packages[package_name] or error("cannot find package " .. package_name)
    end,
  }
end

checks.check("a missing tool is installed", function()
  local tool_packages = { prettier = create_tool_package(1) }
  local failed_names =
    mason_tools.install_packages(create_registry(tool_packages), { "prettier" }, wait_timeout_milliseconds)
  checks.expect_equal(failed_names, {})
  checks.expect_equal(tool_packages.prettier.install_count, 1)
end)

checks.check("an installed tool is left alone", function()
  local tool_packages = { prettier = create_tool_package(1, true) }
  local failed_names =
    mason_tools.install_packages(create_registry(tool_packages), { "prettier" }, wait_timeout_milliseconds)
  checks.expect_equal(failed_names, {})
  checks.expect_equal(tool_packages.prettier.install_count, 0)
end)

checks.check("a tool that fails once is installed again", function()
  local tool_packages = { ["vue-language-server"] = create_tool_package(2) }
  local failed_names =
    mason_tools.install_packages(create_registry(tool_packages), { "vue-language-server" }, wait_timeout_milliseconds)
  checks.expect_equal(failed_names, {})
  checks.expect_equal(tool_packages["vue-language-server"].install_count, 2)
end)

checks.check("a tool that keeps failing is reported after three attempts", function()
  local tool_packages = { ["vue-language-server"] = create_tool_package(0), prettier = create_tool_package(1) }
  local failed_names = mason_tools.install_packages(
    create_registry(tool_packages),
    { "vue-language-server", "prettier" },
    wait_timeout_milliseconds
  )
  checks.expect_equal(failed_names, { "vue-language-server" })
  checks.expect_equal(tool_packages["vue-language-server"].install_count, 3)
end)

checks.check("a tool another installer is already installing is waited for, not started twice", function()
  local tool_package = create_tool_package(1)
  local remaining_busy_polls = 2
  function tool_package:is_installing()
    remaining_busy_polls = remaining_busy_polls - 1
    return remaining_busy_polls >= 0
  end
  function tool_package:is_installed()
    return remaining_busy_polls < 0
  end
  local failed_names =
    mason_tools.install_packages(create_registry({ biome = tool_package }), { "biome" }, wait_timeout_milliseconds)
  checks.expect_equal(failed_names, {})
  checks.expect_equal(tool_package.install_count, 0)
end)

checks.check("a tool whose files are in place is waited for until its install finishes", function()
  local tool_package = create_tool_package(1, true)
  local remaining_busy_polls = 3
  function tool_package:is_installing()
    remaining_busy_polls = remaining_busy_polls - 1
    return remaining_busy_polls > 0
  end
  mason_tools.install_packages(create_registry({ biome = tool_package }), { "biome" }, wait_timeout_milliseconds)
  checks.expect_equal(remaining_busy_polls <= 0, true)
end)

checks.check("a tool the registry does not know is reported", function()
  local failed_names = mason_tools.install_packages(create_registry({}), { "missing-tool" }, wait_timeout_milliseconds)
  checks.expect_equal(failed_names, { "missing-tool" })
end)

checks.check("a crash while installing exits with a failure instead of reporting success", function()
  local original_cquit = vim.cmd.cquit
  local has_quit_with_failure = false
  vim.cmd.cquit = function()
    has_quit_with_failure = true
  end
  local is_crash_contained = pcall(mason_tools.install_missing)
  vim.cmd.cquit = original_cquit
  checks.expect_equal({ is_crash_contained, has_quit_with_failure }, { true, true })
end)

checks.finish()
