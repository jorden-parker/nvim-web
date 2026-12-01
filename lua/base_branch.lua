local base_branch = {}

local fallback_base_branch = "origin/main"

local function read_git_output(arguments, repository_directory)
  local command = vim.list_extend({ "git" }, arguments)
  local command_result = vim.system(command, { text = true, cwd = repository_directory }):wait()
  local output = vim.trim(command_result.stdout or "")
  if command_result.code == 0 and output ~= "" then
    return output
  end
  return nil
end

function base_branch.resolve(repository_directory)
  return read_git_output({ "rev-parse", "--abbrev-ref", "origin/HEAD" }, repository_directory) or fallback_base_branch
end

function base_branch.find_merge_base(repository_directory)
  local arguments = { "merge-base", base_branch.resolve(repository_directory), "HEAD" }
  return read_git_output(arguments, repository_directory)
end

return base_branch
