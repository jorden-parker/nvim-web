local mason_tools = {}

local attempt_limit = 3
local poll_interval_milliseconds = 200
local install_timeout_milliseconds = 15 * 60 * 1000
local registry_timeout_milliseconds = 2 * 60 * 1000

function mason_tools.install_packages(registry, package_names, timeout_milliseconds)
  local attempt_counts = {}

  local function find_package(package_name)
    local is_known, tool_package = pcall(registry.get_package, package_name)
    return is_known and tool_package or nil
  end

  local function is_every_package_settled()
    local is_settled = true
    for _, package_name in ipairs(package_names) do
      local tool_package = find_package(package_name)
      if tool_package and tool_package:is_installing() then
        is_settled = false
      elseif
        tool_package
        and not tool_package:is_installed()
        and (attempt_counts[package_name] or 0) < attempt_limit
      then
        attempt_counts[package_name] = (attempt_counts[package_name] or 0) + 1
        tool_package:install()
        is_settled = false
      end
    end
    return is_settled
  end

  vim.wait(timeout_milliseconds, is_every_package_settled, poll_interval_milliseconds)

  local failed_names = {}
  for _, package_name in ipairs(package_names) do
    local tool_package = find_package(package_name)
    if not (tool_package and tool_package:is_installed()) then
      table.insert(failed_names, package_name)
    end
  end
  return failed_names
end

local function list_configured_package_names()
  local package_names = vim.deepcopy(LazyVim.opts("mason.nvim").ensure_installed or {})
  local server_packages = require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package
  for _, server_name in ipairs(require("mason-lspconfig.settings").current.ensure_installed) do
    table.insert(package_names, server_packages[server_name])
  end
  return package_names
end

local function load_registry_before_language_server_setup()
  require("lazy").load({ plugins = { "mason.nvim" } })
  local registry = require("mason-registry")
  vim.wait(registry_timeout_milliseconds, function()
    return registry.sources:is_all_installed()
  end, poll_interval_milliseconds)
  require("lazy").load({ plugins = { "nvim-lspconfig" } })
  return registry
end

local function install_configured_packages()
  local registry = load_registry_before_language_server_setup()
  return mason_tools.install_packages(registry, list_configured_package_names(), install_timeout_milliseconds)
end

function mason_tools.install_missing()
  local is_finished, failed_names = xpcall(install_configured_packages, debug.traceback)
  if not is_finished then
    io.stdout:write("\nCould not install the tools: " .. failed_names .. "\n")
    vim.cmd.cquit()
    return
  end
  for _, package_name in ipairs(failed_names) do
    io.stdout:write("\nCould not install " .. package_name .. "\n")
  end
  if #failed_names > 0 then
    vim.cmd.cquit()
  end
end

return mason_tools
