local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/lua/?.lua;" .. repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local project_tooling = require("project_tooling")

local function create_project(files)
  local project_directory = vim.uv.fs_realpath(vim.fn.tempname() .. "-project") or (vim.fn.tempname() .. "-project")
  for relative_path, content in pairs(files) do
    local absolute_path = vim.fs.joinpath(project_directory, relative_path)
    vim.fn.mkdir(vim.fs.dirname(absolute_path), "p")
    vim.fn.writefile(vim.split(content, "\n"), absolute_path)
  end
  vim.fn.mkdir(project_directory, "p")
  return vim.uv.fs_realpath(project_directory)
end

checks.check("oxfmt is the formatter when no project config exists", function()
  local project_directory = create_project({ ["src/example.ts"] = "" })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory .. "/src"), "oxfmt")
end)

checks.check("an oxfmt config file selects oxfmt", function()
  local project_directory = create_project({ [".oxfmtrc.json"] = "{}", [".prettierrc"] = "{}" })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory), "oxfmt")
end)

checks.check("a prettier config file selects prettier", function()
  local project_directory = create_project({ ["prettier.config.mjs"] = "export default {}", ["src/example.ts"] = "" })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory .. "/src"), "prettier")
end)

checks.check("a biome config file selects biome-check", function()
  local project_directory = create_project({ ["biome.jsonc"] = "{}" })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory), "biome-check")
end)

checks.check("an oxfmt dependency in package.json selects oxfmt", function()
  local project_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "oxfmt": "^0.78.0", "prettier": "^3.0.0" } }',
  })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory), "oxfmt")
end)

checks.check("a prettier key in package.json selects prettier", function()
  local project_directory = create_project({ ["package.json"] = '{ "prettier": { "semi": false } }' })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory), "prettier")
end)

checks.check("the nearest config wins over one further up", function()
  local project_directory = create_project({
    [".prettierrc"] = "{}",
    ["packages/storefront/.oxfmtrc.json"] = "{}",
    ["packages/storefront/src/example.ts"] = "",
    ["packages/legacy/src/example.ts"] = "",
  })
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory .. "/packages/storefront/src"), "oxfmt")
  checks.expect_equal(project_tooling.choose_formatter_for(project_directory .. "/packages/legacy/src"), "prettier")
end)

checks.check("a project with no formatter config or dependency has no project formatter", function()
  local project_directory = create_project({ ["package.json"] = '{ "name": "plain" }', ["src/example.ts"] = "" })
  checks.expect_equal(project_tooling.has_project_formatter(project_directory .. "/src"), false)
end)

checks.check("a formatter config file or dependency gives a project formatter", function()
  local oxfmt_directory = create_project({ [".oxfmtrc.json"] = "{}" })
  local prettier_directory = create_project({ ["package.json"] = '{ "devDependencies": { "prettier": "3" } }' })
  local biome_directory = create_project({ ["biome.json"] = "{}", ["src/example.ts"] = "" })
  checks.expect_equal(project_tooling.has_project_formatter(oxfmt_directory), true)
  checks.expect_equal(project_tooling.has_project_formatter(prettier_directory), true)
  checks.expect_equal(project_tooling.has_project_formatter(biome_directory .. "/src"), true)
end)

checks.check("the oxlint root is the repository-level config in a monorepo", function()
  local project_directory = create_project({
    [".git/HEAD"] = "ref: refs/heads/main",
    [".oxlintrc.json"] = "{}",
    ["packages/storefront/.oxlintrc.json"] = "{}",
    ["packages/storefront/src/example.ts"] = "",
  })
  checks.expect_equal(
    project_tooling.find_oxlint_root(project_directory .. "/packages/storefront/src/example.ts"),
    project_directory
  )
end)

checks.check("the oxlint root is the nearest config when the repository root has none", function()
  local project_directory = create_project({
    [".git/HEAD"] = "ref: refs/heads/main",
    ["packages/storefront/oxlint.config.ts"] = "export default {}",
    ["packages/storefront/src/example.ts"] = "",
  })
  checks.expect_equal(
    project_tooling.find_oxlint_root(project_directory .. "/packages/storefront/src/example.ts"),
    project_directory .. "/packages/storefront"
  )
end)

checks.check("the oxlint root falls back to a package.json that depends on oxlint", function()
  local project_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "oxlint": "^1.93.0" } }',
    ["src/example.ts"] = "",
  })
  checks.expect_equal(project_tooling.find_oxlint_root(project_directory .. "/src/example.ts"), project_directory)
end)

checks.check("there is no oxlint root in a project that does not use oxlint", function()
  local project_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "eslint": "^9.0.0" } }',
    ["src/example.ts"] = "",
  })
  checks.expect_equal(project_tooling.find_oxlint_root(project_directory .. "/src/example.ts"), nil)
end)

checks.check("a package depends on the runner listed in its package.json", function()
  local vitest_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "vitest": "^3.0.0" } }',
    ["src/example.test.ts"] = "",
  })
  local jest_directory = create_project({
    ["package.json"] = '{ "dependencies": { "jest": "^30.0.0" } }',
    ["src/example.test.ts"] = "",
  })
  local playwright_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "@playwright/test": "^1.50.0" } }',
    ["e2e/example.spec.ts"] = "",
  })
  checks.expect_equal(project_tooling.depends_on(vitest_directory .. "/src/example.test.ts", "vitest"), true)
  checks.expect_equal(project_tooling.depends_on(vitest_directory .. "/src/example.test.ts", "jest"), false)
  checks.expect_equal(project_tooling.depends_on(jest_directory .. "/src/example.test.ts", "jest"), true)
  checks.expect_equal(project_tooling.depends_on(jest_directory .. "/src/example.test.ts", "vitest"), false)
  checks.expect_equal(project_tooling.depends_on(playwright_directory .. "/e2e/example.spec.ts", "@playwright/test"), true)
  checks.expect_equal(project_tooling.depends_on(playwright_directory .. "/e2e/example.spec.ts", "jest"), false)
end)

checks.check("depends_on accepts peer dependencies, alternative names and tolerates null fields", function()
  local peer_directory = create_project({
    ["package.json"] = '{ "peerDependencies": { "jest": "^30.0.0" } }',
    ["src/example.test.ts"] = "",
  })
  local optional_directory = create_project({
    ["package.json"] = '{ "optionalDependencies": { "jest": "^30.0.0" } }',
    ["src/example.test.ts"] = "",
  })
  local null_directory = create_project({
    ["package.json"] = '{ "dependencies": null, "devDependencies": null, "workspaces": null }',
    ["src/example.test.ts"] = "",
  })
  local playwright_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "playwright": "^1.50.0" } }',
    ["e2e/example.spec.ts"] = "",
  })
  checks.expect_equal(project_tooling.depends_on(peer_directory .. "/src/example.test.ts", "jest"), true)
  checks.expect_equal(project_tooling.depends_on(optional_directory .. "/src/example.test.ts", "jest"), true)
  checks.expect_equal(project_tooling.depends_on(null_directory .. "/src/example.test.ts", "jest"), false)
  checks.expect_equal(
    project_tooling.depends_on(playwright_directory .. "/e2e/example.spec.ts", { "@playwright/test", "playwright" }),
    true
  )
  checks.expect_equal(project_tooling.depends_on(playwright_directory .. "/e2e/example.spec.ts", "@playwright/test"), false)
end)

checks.check("a file outside any package does not depend on a runner", function()
  local project_directory = create_project({ ["src/example.test.ts"] = "" })
  checks.expect_equal(project_tooling.depends_on(project_directory .. "/src/example.test.ts", "jest"), false)
end)

checks.check("a package inside a monorepo depends on the runner declared at the workspace root", function()
  local monorepo_directory = create_project({
    ["package.json"] = '{ "workspaces": ["packages/*"], "devDependencies": { "jest": "^30.0.0" } }',
    ["packages/app/package.json"] = '{ "name": "app" }',
    ["packages/app/src/example.test.ts"] = "",
  })
  local pnpm_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "jest": "^30.0.0" } }',
    ["pnpm-workspace.yaml"] = "packages:\n  - 'packages/*'",
    ["packages/app/package.json"] = '{ "name": "app" }',
    ["packages/app/src/example.test.ts"] = "",
  })
  local plain_directory = create_project({
    ["package.json"] = '{ "name": "plain" }',
    ["src/example.test.ts"] = "",
  })
  checks.expect_equal(project_tooling.depends_on(monorepo_directory .. "/packages/app/src/example.test.ts", "jest"), true)
  checks.expect_equal(project_tooling.depends_on(pnpm_directory .. "/packages/app/src/example.test.ts", "jest"), true)
  checks.expect_equal(project_tooling.depends_on(plain_directory .. "/src/example.test.ts", "jest"), false)
end)

checks.check("the search for a runner stops at the monorepo root", function()
  local outer_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "jest": "^30.0.0" } }',
    ["workspace/package.json"] = '{ "workspaces": ["packages/*"] }',
    ["workspace/packages/app/package.json"] = '{ "name": "app" }',
    ["workspace/packages/app/example.test.ts"] = "",
  })
  checks.expect_equal(project_tooling.depends_on(outer_directory .. "/workspace/packages/app/example.test.ts", "jest"), false)
end)

checks.check("the search for a runner stops at a repository root", function()
  local outer_directory = create_project({
    ["package.json"] = '{ "devDependencies": { "jest": "^30.0.0" } }',
    ["repository/.git/HEAD"] = "",
    ["repository/src/example.test.ts"] = "",
  })
  checks.expect_equal(project_tooling.depends_on(outer_directory .. "/repository/src/example.test.ts", "jest"), false)
end)

checks.finish()
