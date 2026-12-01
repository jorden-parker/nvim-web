local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local terminal_editor = require("support.terminal_editor")

local startup_timeout_milliseconds = 10 * 60 * 1000
local edit_timeout_milliseconds = 30 * 1000

local has_finished_startup_source = [[
  return vim.v.vim_did_enter == 1 and vim.g.did_very_lazy == true
]]

local has_hunk_count_source = [[
  return #(require("gitsigns").get_hunks() or {}) == ...
]]

local has_key_mapping_source = [[
  local mode, key = ...
  local expanded_key = key:gsub("<leader>", vim.g.mapleader)
  return vim.fn.maparg(expanded_key, mode) ~= ""
]]

local function run_git_in(directory, arguments)
  local command = {
    "git",
    "-C",
    directory,
    "-c",
    "user.name=Test",
    "-c",
    "user.email=test@example.com",
    "-c",
    "commit.gpgsign=false",
  }
  local command_result = vim.system(vim.list_extend(command, arguments), { text = true }):wait()
  if command_result.code ~= 0 then
    error("git " .. table.concat(arguments, " ") .. " failed: " .. command_result.stderr)
  end
end

local function commit_lines_in(repository, file_path, lines, message)
  vim.fn.writefile(lines, file_path)
  run_git_in(repository, { "add", "." })
  run_git_in(repository, { "commit", "--quiet", "--message", message })
end

local function create_file_changed_on_a_branch_behind_its_base_branch()
  local repository = vim.fn.tempname()
  local changed_file = repository .. "/notes.txt"
  vim.fn.mkdir(repository, "p")
  run_git_in(repository, { "init", "--quiet", "--initial-branch=main" })
  commit_lines_in(repository, changed_file, { "one", "two", "three", "four", "five" }, "base")
  run_git_in(repository, { "checkout", "--quiet", "-b", "feature" })
  commit_lines_in(repository, changed_file, { "one", "two changed", "three", "four", "five" }, "branch change")
  run_git_in(repository, { "checkout", "--quiet", "main" })
  commit_lines_in(repository, changed_file, { "one", "two", "three", "four", "five changed" }, "later base change")
  run_git_in(repository, { "update-ref", "refs/remotes/origin/main", "main" })
  run_git_in(repository, { "checkout", "--quiet", "feature" })
  return repository, changed_file
end

local repository, changed_file = create_file_changed_on_a_branch_behind_its_base_branch()
local editor = terminal_editor.start(repository, changed_file)
editor.wait_until("startup finishes", has_finished_startup_source, startup_timeout_milliseconds)

checks.check("a file opened at launch marks its branch change, not a later change on the base branch", function()
  editor.wait_until("only the branch change is a hunk", has_hunk_count_source, edit_timeout_milliseconds, 1)
end)

checks.check("<leader>uB compares with the index and then with the base branch again", function()
  checks.expect_equal(editor.evaluate(has_key_mapping_source, "n", "<leader>uB"), true)
  editor.type_keys("<Space>uB")
  editor.wait_until("the committed change is no longer a hunk", has_hunk_count_source, edit_timeout_milliseconds, 0)
  editor.type_keys("<Space>uB")
  editor.wait_until("the branch change is a hunk again", has_hunk_count_source, edit_timeout_milliseconds, 1)
end)

editor.stop()
checks.finish()
