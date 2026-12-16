local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/lua/?.lua;" .. repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local terminal_editor = require("support.terminal_editor")

local fixtures_directory = repository_root .. "/tests/fixtures"
local oxc_project = fixtures_directory .. "/oxc-project"

local startup_timeout_milliseconds = 10 * 60 * 1000
local tool_install_timeout_milliseconds = 15 * 60 * 1000
local language_server_timeout_milliseconds = 90 * 1000
local edit_timeout_milliseconds = 30 * 1000
local picker_close_settle_milliseconds = 500

local expected_mason_packages = {
  "oxlint",
  "oxfmt",
  "vtsls",
  "prettier",
  "biome",
  "eslint-lsp",
  "html-lsp",
  "vue-language-server",
  "svelte-language-server",
  "astro-language-server",
  "css-lsp",
  "emmet-language-server",
  "json-lsp",
  "yaml-language-server",
  "tailwindcss-language-server",
  "marksman",
  "markdownlint-cli2",
  "js-debug-adapter",
}

local expected_treesitter_parsers = {
  "typescript",
  "tsx",
  "javascript",
  "jsdoc",
  "html",
  "css",
  "scss",
  "json",
  "json5",
  "yaml",
  "markdown",
  "markdown_inline",
  "graphql",
  "http",
  "vue",
  "svelte",
  "astro",
}

local expected_plugins = {
  "LazyVim",
  "conform.nvim",
  "nvim-lspconfig",
  "mason.nvim",
  "nvim-treesitter",
  "octo.nvim",
  "nvim-treesitter-context",
  "inc-rename.nvim",
  "diffview.nvim",
  "gitsigns.nvim",
  "claudecode.nvim",
  "nvim-dap",
  "nvim-dap-ui",
  "smear-cursor.nvim",
  "yanky.nvim",
  "dial.nvim",
  "neotest",
  "neotest-vitest",
  "neotest-jest",
  "neotest-playwright",
  "harpoon",
  "kulala.nvim",
  "ts-error-translator.nvim",
  "tsc.nvim",
  "package-info.nvim",
}

local pull_request_review_keys = {
  "<leader>pl",
  "<leader>ps",
  "<leader>pm",
  "<leader>pa",
  "<leader>pp",
  "<leader>pn",
  "<leader>po",
  "<leader>pb",
  "<leader>pk",
  "<leader>pr",
  "<leader>pR",
  "<leader>pS",
  "<leader>pD",
  "<leader>pt",
  "<leader>pv",
  "<leader>ph",
  "<leader>pf",
  "<leader>pq",
  "<leader>gp",
  "<leader>gP",
}

local claude_code_normal_mode_keys = {
  "<leader>ac",
  "<leader>af",
  "<leader>ar",
  "<leader>aC",
  "<leader>ab",
  "<leader>aa",
  "<leader>ad",
}

local claude_code_visual_mode_keys = { "<leader>as" }

local everyday_normal_mode_keys = {
  "<leader>k",
  "<leader>fy",
  "<leader>fY",
  "<leader>fj",
  "<leader>cw",
}

local everyday_insert_mode_keys = { "jj", "jk", "kk" }

local web_project_keys = {
  "<leader>cT",
  "<leader>jv",
  "<leader>ju",
  "<leader>h",
  "<leader>H",
}

local debugging_keys = {
  "<leader>db",
  "<leader>dB",
  "<leader>dx",
  "<leader>dc",
  "<leader>dC",
  "<leader>dO",
  "<leader>di",
  "<leader>do",
  "<leader>dt",
  "<leader>du",
  "<leader>de",
}

local breakpoint_lines_source = [[
  local breakpoint_lines = {}
  local breakpoints_in_buffer = require("dap.breakpoints").get()[vim.api.nvim_get_current_buf()] or {}
  for _, breakpoint in ipairs(breakpoints_in_buffer) do
    table.insert(breakpoint_lines, breakpoint.line)
  end
  table.sort(breakpoint_lines)
  return breakpoint_lines
]]

local function build_breakpoint_lines_check_source(expected_lines)
  return "return vim.deep_equal((function() "
    .. breakpoint_lines_source
    .. " end)(), "
    .. vim.inspect(expected_lines)
    .. ")"
end

local is_stopped_on_second_line_source = [[
  local session = require("dap").session()
  local stopped_frame = session and session.current_frame
  return stopped_frame ~= nil and stopped_frame.line == 2
]]

local has_no_debug_session_source = [[
  return require("dap").session() == nil
]]

local write_debug_target_source = [[
  local debug_target_path = vim.fn.stdpath("cache") .. "/debug-target.js"
  vim.fn.mkdir(vim.fn.stdpath("cache"), "p")
  vim.fn.writefile({
    'const greeting = "hello";',
    "const shout = greeting.toUpperCase();",
    "process.stdout.write(shout);",
  }, debug_target_path)
  return debug_target_path
]]

local line_backgrounds_source = [[
  local line_number_away_from_inspected_lines = 1
  vim.fn.cursor(line_number_away_from_inspected_lines, 1)
  vim.cmd("redraw!")
  local function read_background_after_end_of_line(line_number)
    local end_of_line = vim.fn.screenpos(0, line_number, vim.fn.col({ line_number, "$" }))
    return vim.fn.screenattr(end_of_line.row, end_of_line.col + 5)
  end
  local unchanged = read_background_after_end_of_line(3)
  local changed = read_background_after_end_of_line(4)
  local added = read_background_after_end_of_line(10)
  return {
    is_changed_line_highlighted = changed ~= unchanged,
    is_added_line_highlighted = added ~= unchanged,
    is_added_line_distinct_from_changed_line = added ~= changed,
  }
]]

local every_line_background_is_highlighted = {
  is_changed_line_highlighted = true,
  is_added_line_highlighted = true,
  is_added_line_distinct_from_changed_line = true,
}

local no_line_background_is_highlighted = {
  is_changed_line_highlighted = false,
  is_added_line_highlighted = false,
  is_added_line_distinct_from_changed_line = false,
}

local function wait_until_line_backgrounds_are(editor, description, expected_backgrounds, timeout_milliseconds)
  editor.wait_until(
    description,
    "return vim.deep_equal((function() " .. line_backgrounds_source .. " end)(), ...)",
    timeout_milliseconds,
    expected_backgrounds
  )
end

local is_changed_word_highlighted_source = [[
  vim.cmd("redraw!")
  local changed_line_number = 4
  local changed_column = vim.fn.getline(changed_line_number):find("4", 1, true)
  local changed_cell = vim.fn.screenpos(0, changed_line_number, changed_column)
  local unchanged_cell = vim.fn.screenpos(0, changed_line_number, changed_column - 1)
  return vim.fn.screenattr(changed_cell.row, changed_cell.col) ~= vim.fn.screenattr(unchanged_cell.row, unchanged_cell.col)
]]

local hover_window_text_source = [[
  for _, window in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(window).relative ~= "" and vim.w[window].type_hover then
      return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(window), 0, -1, false), "\n")
    end
  end
  return ""
]]

local language_server_answers_hover_source = [[
  local client = vim.lsp.get_clients({ bufnr = 0, name = "vtsls" })[1]
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  local response = client:request_sync("textDocument/hover", params, 2000, 0)
  return response ~= nil and response.result ~= nil
]]

local has_key_mapping_source = [[
  local mode, key = ...
  local expanded_key = key:gsub("<leader>", vim.g.mapleader)
  return vim.fn.maparg(expanded_key, mode) ~= ""
]]

local search_highlight_is_source = [[
  return vim.fn.mode() == "n" and (vim.v.hlsearch == 1) == ...
]]

local close_pickers_source = [[
  for _, picker in ipairs(Snacks.picker.get()) do
    picker:close()
  end
]]

local visible_problems_source = [[
  local message_from_test_terminal_without_emulator = "E1568"
  local notification_from_hiding_diff_highlights = "Disabled **Diff Highlights**"
  local problems = {}
  for _, message_line in ipairs(vim.split(vim.fn.execute("messages"), "\n", { trimempty = true })) do
    local is_error_message = message_line:match("^E%d+:") ~= nil or message_line:lower():find("error", 1, true) ~= nil
    if is_error_message and not message_line:find(message_from_test_terminal_without_emulator, 1, true) then
      table.insert(problems, message_line)
    end
  end
  for _, notification in ipairs(Snacks.notifier.get_history()) do
    local is_problem = notification.level == "error" or notification.level == "warn"
    if is_problem and notification.msg ~= notification_from_hiding_diff_highlights then
      table.insert(problems, notification.msg)
    end
  end
  return problems
]]

local has_finished_startup_source = [[
  return vim.v.vim_did_enter == 1 and vim.g.did_very_lazy == true
]]

local has_attached_client_source = [[
  return #vim.lsp.get_clients({ bufnr = 0, name = ... }) > 0
]]

local buffer_contains_source = [[
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find(..., 1, true) ~= nil
]]

local record_clipboard_source = [[
  local function record_copied_lines(lines)
    _G.recorded_clipboard_lines = lines
  end
  local function paste_recorded_lines()
    return { _G.recorded_clipboard_lines or {}, "v" }
  end
  vim.g.clipboard = {
    name = "recorder",
    copy = { ["+"] = record_copied_lines, ["*"] = record_copied_lines },
    paste = { ["+"] = paste_recorded_lines, ["*"] = paste_recorded_lines },
  }
  vim.g.loaded_clipboard_provider = nil
  vim.cmd("runtime autoload/provider/clipboard.vim")
]]

local formatter_names_source = [[
  local formatter_names = {}
  for _, formatter in ipairs(require("conform").list_formatters_to_run(0)) do
    table.insert(formatter_names, formatter.name)
  end
  return formatter_names
]]

local function start_editor_in(working_directory)
  local editor = terminal_editor.start(working_directory)
  editor.wait_until("startup finishes", has_finished_startup_source, startup_timeout_milliseconds)
  return editor
end

local function install_tooling()
  local editor = start_editor_in(oxc_project)
  editor.open_file(oxc_project .. "/src/lint-target.ts")
  editor.wait_until(
    "Mason installs every web tool",
    [[
      local registry = require("mason-registry")
      for _, package_name in ipairs(...) do
        if not registry.is_installed(package_name) then
          return false
        end
      end
      return true
    ]],
    tool_install_timeout_milliseconds,
    expected_mason_packages
  )
  editor.wait_until(
    "Tree-sitter installs every web parser",
    [[
      local installed_parsers = require("nvim-treesitter").get_installed()
      for _, parser_name in ipairs(...) do
        if not vim.tbl_contains(installed_parsers, parser_name) then
          return false
        end
      end
      return true
    ]],
    tool_install_timeout_milliseconds,
    expected_treesitter_parsers
  )
  editor.stop()
end

local function list_formatter_names_for(editor, file_path)
  editor.open_file(file_path)
  return editor.evaluate(formatter_names_source)
end

local function install_tools_without_opening_the_editor()
  local tool_install = vim
    .system({ vim.v.progpath, "--headless", "+lua require('mason_tools').install_missing()", "+qa" })
    :wait(tool_install_timeout_milliseconds)
  checks.expect_equal(tool_install.code, 0)
  local missing_packages = {}
  for _, package_name in ipairs(expected_mason_packages) do
    if not vim.uv.fs_stat(vim.fn.stdpath("data") .. "/mason/packages/" .. package_name) then
      table.insert(missing_packages, package_name)
    end
  end
  checks.expect_equal(missing_packages, {})
end

checks.check(
  "the installer's tool step installs every Mason tool before the first launch",
  install_tools_without_opening_the_editor
)
checks.check("the first launch installs plugins, Mason tools and Tree-sitter parsers", install_tooling)

local editor = start_editor_in(oxc_project)

checks.check("the editor starts without errors or warnings", function()
  checks.expect_equal(editor.evaluate(visible_problems_source), {})
end)

checks.check("every plugin is installed", function()
  local missing_plugins = editor.evaluate([[
    local missing_plugins = {}
    for _, plugin in ipairs(require("lazy").plugins()) do
      if not plugin._.installed then
        table.insert(missing_plugins, plugin.name)
      end
    end
    return missing_plugins
  ]])
  checks.expect_equal(missing_plugins, {})
end)

checks.check("the web development and review plugins are part of the config", function()
  local absent_plugins = editor.evaluate(
    [[
      local plugin_names = {}
      for _, plugin in ipairs(require("lazy").plugins()) do
        plugin_names[plugin.name] = true
      end
      local absent_plugins = {}
      for _, expected_name in ipairs(...) do
        if not plugin_names[expected_name] then
          table.insert(absent_plugins, expected_name)
        end
      end
      return absent_plugins
    ]],
    expected_plugins
  )
  checks.expect_equal(absent_plugins, {})
end)

checks.check("the pull request review keys are mapped", function()
  for _, key in ipairs(pull_request_review_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
end)

checks.check("web project keys are mapped", function()
  for _, key in ipairs(web_project_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
end)

checks.check("the Claude Code keys are mapped", function()
  for _, key in ipairs(claude_code_normal_mode_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
  for _, key in ipairs(claude_code_visual_mode_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "x", key) }, { key, true })
  end
end)

checks.check("the everyday keys are mapped", function()
  for _, key in ipairs(everyday_normal_mode_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
  for _, key in ipairs(everyday_insert_mode_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "i", key) }, { key, true })
  end
end)

checks.check("the debugging keys are mapped", function()
  for _, key in ipairs(debugging_keys) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
end)

checks.check("<leader>fy copies the file path relative to the project", function()
  editor.open_file(oxc_project .. "/src/format-target.ts")
  editor.evaluate(record_clipboard_source)
  editor.type_keys("<Space>fy")
  editor.wait_until(
    "the relative path is copied",
    [[return vim.deep_equal(_G.recorded_clipboard_lines, { "src/format-target.ts" })]],
    edit_timeout_milliseconds
  )
end)

checks.check("<leader>fY copies the absolute file path", function()
  editor.type_keys("<Space>fY")
  editor.wait_until(
    "the absolute path is copied",
    [[return vim.deep_equal(_G.recorded_clipboard_lines, { ... })]],
    edit_timeout_milliseconds,
    oxc_project .. "/src/format-target.ts"
  )
end)

checks.check("<leader>cw replaces the word under the cursor in the whole file", function()
  editor.evaluate([[vim.fn.search("greeting")]])
  editor.type_keys("<Space>cw")
  editor.wait_until("the substitute command is prepared", [[return vim.fn.mode() == "c"]], edit_timeout_milliseconds)
  editor.type_keys("<C-w>salutation<CR>")
  editor.wait_until("the word is replaced", buffer_contains_source, edit_timeout_milliseconds, "salutation")
  checks.expect_equal(editor.evaluate(buffer_contains_source, "greeting"), false)
  editor.evaluate([[vim.cmd("edit!")]])
end)

checks.check("<leader>fj opens the nearest package.json", function()
  editor.type_keys("<Space>fj")
  editor.wait_until(
    "package.json is open",
    [[return vim.api.nvim_buf_get_name(0) == ...]],
    edit_timeout_milliseconds,
    oxc_project .. "/package.json"
  )
end)

local function expect_keys_to_save_typed_text(save_keys)
  local typed_file = vim.fn.tempname() .. ".txt"
  editor.open_file(typed_file)
  editor.type_keys("isaved without escape" .. save_keys)
  local is_saved, failure_reason = pcall(
    editor.wait_until,
    "the file is written and insert mode is left",
    [[return vim.fn.mode() == "n" and vim.fn.filereadable(...) == 1 and vim.fn.readfile(...)[1] == "saved without escape"]],
    edit_timeout_milliseconds,
    typed_file
  )
  editor.type_keys("<Esc>")
  editor.evaluate("vim.cmd.bwipeout({ bang = true })")
  os.remove(typed_file)
  assert(is_saved, failure_reason)
end

checks.check("<C-s> saves while typing and returns to normal mode", function()
  expect_keys_to_save_typed_text("<C-s>")
end)

checks.check("kk saves while typing and returns to normal mode", function()
  expect_keys_to_save_typed_text("kk")
end)

checks.check("<leader>k saves in normal mode", function()
  expect_keys_to_save_typed_text("<Esc><Space>k")
end)

checks.check("search highlights clear when the cursor leaves a match and return on n", function()
  local searched_file = vim.fn.tempname() .. ".txt"
  vim.fn.writefile({ "alpha", "beta", "gamma", "beta" }, searched_file)
  editor.open_file(searched_file)
  editor.type_keys("/beta<CR>")
  editor.wait_until("the match is highlighted", search_highlight_is_source, edit_timeout_milliseconds, true)
  editor.type_keys("gg")
  editor.wait_until("the highlight clears off the match", search_highlight_is_source, edit_timeout_milliseconds, false)
  editor.type_keys("n")
  editor.wait_until(
    "the highlight returns on the next match",
    search_highlight_is_source,
    edit_timeout_milliseconds,
    true
  )
  editor.evaluate("vim.cmd.bwipeout({ bang = true })")
  os.remove(searched_file)
end)

local buffer_lines_are_source = [[
  return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), ...)
]]

local function in_scratch_python_file(lines, run)
  local scratch_file = vim.fn.tempname() .. ".py"
  vim.fn.writefile(lines, scratch_file)
  editor.open_file(scratch_file)
  local is_passing, failure_reason = pcall(run)
  editor.type_keys("<Esc>")
  editor.evaluate("vim.cmd.bwipeout({ bang = true })")
  os.remove(scratch_file)
  assert(is_passing, failure_reason)
end

local function wait_for_buffer_lines(description, expected_lines)
  editor.wait_until(description, buffer_lines_are_source, edit_timeout_milliseconds, expected_lines)
end

checks.check("J joins lines and leaves the cursor where it was", function()
  in_scratch_python_file({ "greeting = (", "    \"hello\")" }, function()
    editor.evaluate("vim.api.nvim_win_set_cursor(0, { 1, 6 })")
    editor.type_keys("J")
    wait_for_buffer_lines("the lines are joined", { "greeting = ( \"hello\")" })
    checks.expect_equal(editor.evaluate("return vim.api.nvim_win_get_cursor(0)"), { 1, 6 })
  end)
end)

checks.check("dd on a blank line keeps what was copied", function()
  in_scratch_python_file({ "copied = 1", "", "kept = 2" }, function()
    editor.type_keys("ggyyjdd")
    wait_for_buffer_lines("the blank line is deleted", { "copied = 1", "kept = 2" })
    checks.expect_equal(editor.evaluate([[return vim.fn.getreg('"')]]), "copied = 1\n")
  end)
end)

checks.check("dd on a line with text still copies it", function()
  in_scratch_python_file({ "removed = 1", "kept = 2" }, function()
    editor.type_keys("ggdd")
    wait_for_buffer_lines("the line is deleted", { "kept = 2" })
    checks.expect_equal(editor.evaluate([[return vim.fn.getreg('"')]]), "removed = 1\n")
  end)
end)

checks.check("i on an empty line starts typing at the right indent", function()
  in_scratch_python_file({ "def greet():", "", "    pass" }, function()
    editor.type_keys("2Gihello<Esc>")
    wait_for_buffer_lines("the text is indented", { "def greet():", "    hello", "    pass" })
  end)
end)

checks.check("ycc copies the line below and comments out the original", function()
  in_scratch_python_file({ "value = 1" }, function()
    editor.type_keys("ycc")
    wait_for_buffer_lines("the line is copied and commented", { "# value = 1", "value = 1" })
  end)
end)

checks.check("2ycc copies two lines and keeps what was copied before", function()
  in_scratch_python_file({ "first = 1", "second = 2", "kept = 3" }, function()
    local copied_before = editor.evaluate([[return vim.fn.getreg('"')]])
    editor.type_keys("gg2ycc")
    wait_for_buffer_lines(
      "both lines are copied and commented",
      { "# first = 1", "# second = 2", "first = 1", "second = 2", "kept = 3" }
    )
    checks.expect_equal(editor.evaluate([[return vim.fn.getreg('"')]]), copied_before)
  end)
end)

checks.check("n puts the next search match in the middle of the window", function()
  local lines = {}
  for line_number = 1, 300 do
    lines[line_number] = "filler" .. line_number .. " = 1"
  end
  in_scratch_python_file(lines, function()
    local target_line = editor.evaluate([[
      local line_just_below_the_window = vim.fn.winheight(0) + 3
      vim.api.nvim_buf_set_lines(0, line_just_below_the_window - 1, line_just_below_the_window, false, { "target = 1" })
      return line_just_below_the_window
    ]])
    editor.type_keys("/target<CR>ggn")
    editor.wait_until(
      "the match is in the middle of the window",
      [[return vim.fn.line(".") == ... and math.abs(vim.fn.winline() - vim.fn.winheight(0) / 2) <= 1]],
      edit_timeout_milliseconds,
      target_line
    )
  end)
end)

checks.check("one <Esc> closes a file picker while typing in it", function()
  editor.type_keys("<Space><Space>")
  editor.wait_until(
    "the file picker takes input",
    [[return #Snacks.picker.get({ source = "files" }) == 1 and vim.fn.mode() == "i"]],
    edit_timeout_milliseconds
  )
  editor.type_keys("<Esc>")
  local is_closed, failure_reason =
    pcall(editor.wait_until, "the file picker closes", [[return #Snacks.picker.get() == 0]], edit_timeout_milliseconds)
  editor.evaluate(close_pickers_source)
  assert(is_closed, failure_reason)
end)

checks.check("<Esc> in the file explorer's filter keeps the explorer open", function()
  editor.type_keys("<Space>e")
  editor.wait_until(
    "the explorer is focused",
    [[return vim.bo.filetype == "snacks_picker_list"]],
    edit_timeout_milliseconds
  )
  editor.type_keys("/")
  editor.wait_until(
    "the explorer filter takes input",
    [[return vim.bo.filetype == "snacks_picker_input" and vim.fn.mode() == "i"]],
    edit_timeout_milliseconds
  )
  editor.type_keys("<Esc>")
  editor.wait_until("insert mode is left", [[return vim.fn.mode() == "n"]], edit_timeout_milliseconds)
  vim.uv.sleep(picker_close_settle_milliseconds)
  local open_explorer_count = editor.evaluate([[return #Snacks.picker.get({ source = "explorer" })]])
  editor.evaluate(close_pickers_source)
  checks.expect_equal(open_explorer_count, 1)
end)

checks.check("the review plugins load without errors", function()
  editor.evaluate([[require("lazy").load({ plugins = { "octo.nvim", "diffview.nvim" } })]])
  checks.expect_equal(
    editor.evaluate([[return vim.fn.exists(":Octo") == 2 and vim.fn.exists(":DiffviewOpen") == 2]]),
    true
  )
  checks.expect_equal(editor.evaluate(visible_problems_source), {})
end)

checks.check("the Claude Code plugin loads without errors", function()
  editor.evaluate([[require("lazy").load({ plugins = { "claudecode.nvim" } })]])
  checks.expect_equal(
    editor.evaluate([[return vim.fn.exists(":ClaudeCode") == 2 and vim.fn.exists(":ClaudeCodeDiffAccept") == 2]]),
    true
  )
  checks.expect_equal(editor.evaluate(visible_problems_source), {})
end)

checks.check("Octo accepts a token that has only the default gh login scopes", function()
  editor.wait_until(
    "Octo reads the token scopes",
    [[return require("octo.gh").has_scope({ "repo" })]],
    edit_timeout_milliseconds
  )
  checks.expect_equal(editor.evaluate([[return require("octo.gh").has_scope({ "read:project", "project" })]]), false)
  checks.expect_equal(editor.evaluate(visible_problems_source), {})
end)

checks.check("oxlint reports diagnostics through its language server", function()
  editor.open_file(oxc_project .. "/src/lint-target.ts")
  editor.wait_until("oxlint attaches", has_attached_client_source, language_server_timeout_milliseconds, "oxlint")
  editor.wait_until(
    "oxlint reports the debugger statement",
    [[
      for _, diagnostic in ipairs(vim.diagnostic.get(0)) do
        if diagnostic.message:lower():find("debugger", 1, true) then
          return true
        end
      end
      return false
    ]],
    language_server_timeout_milliseconds
  )
end)

checks.check("<leader>cx applies only the safe oxlint fixes", function()
  editor.type_keys("<Space>cx")
  editor.wait_until("var becomes const", buffer_contains_source, edit_timeout_milliseconds, "const cartLabel")
  checks.expect_equal(editor.evaluate(buffer_contains_source, "productCount == 0"), true)
end)

checks.check("<leader>cX also applies the unsafe oxlint fixes", function()
  editor.type_keys("<Space>cX")
  editor.wait_until(
    "loose equality becomes strict",
    buffer_contains_source,
    edit_timeout_milliseconds,
    "productCount === 0"
  )
end)

checks.check("the TypeScript language server attaches", function()
  editor.wait_until("vtsls attaches", has_attached_client_source, language_server_timeout_milliseconds, "vtsls")
end)

checks.check("<leader>cf formats TypeScript with oxfmt and the project's oxfmt config", function()
  checks.expect_equal(list_formatter_names_for(editor, oxc_project .. "/src/format-target.ts"), { "oxfmt" })
  editor.type_keys("<Space>cf")
  editor.wait_until(
    "the buffer is formatted",
    [[return vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == "export const greeting = 'hello'"]],
    edit_timeout_milliseconds
  )
  checks.expect_equal(editor.read_buffer_lines(), {
    "export const greeting = 'hello'",
    "export function greet(visitorName: string) {",
    "  return greeting + ', ' + visitorName",
    "}",
  })
end)

checks.check("oxfmt formats CSS, HTML, JSON, YAML and Markdown in an Oxc project", function()
  local expected_formatter_names_by_path = {
    ["src/styles.css"] = { "oxfmt" },
    ["src/page.html"] = { "oxfmt" },
    ["src/settings.json"] = { "json_repair", "oxfmt" },
    ["src/content.yaml"] = { "oxfmt" },
  }
  for relative_path, expected_formatter_names in pairs(expected_formatter_names_by_path) do
    checks.expect_equal(
      { relative_path, list_formatter_names_for(editor, oxc_project .. "/" .. relative_path) },
      { relative_path, expected_formatter_names }
    )
  end
  checks.expect_equal(list_formatter_names_for(editor, oxc_project .. "/docs/notes.md")[1], "oxfmt")
end)

checks.check("oxfmt rewrites a CSS buffer", function()
  editor.open_file(oxc_project .. "/src/styles.css")
  editor.type_keys("<Space>cf")
  editor.wait_until(
    "the stylesheet is formatted",
    [[return vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == ".card {"]],
    edit_timeout_milliseconds
  )
  checks.expect_equal(editor.read_buffer_lines(), { ".card {", "  color: red;", "  margin: 0;", "}" })
end)

checks.check("a Prettier project is formatted with prettier only", function()
  checks.expect_equal(
    list_formatter_names_for(editor, fixtures_directory .. "/prettier-project/src/example.ts"),
    { "prettier" }
  )
end)

checks.check("a Biome project is formatted with biome only", function()
  checks.expect_equal(
    list_formatter_names_for(editor, fixtures_directory .. "/biome-project/src/example.ts"),
    { "biome-check" }
  )
end)

local function hover_over(symbol_name)
  editor.type_keys("<Esc>")
  editor.evaluate([[vim.fn.cursor(1, 1); vim.fn.search("const " .. ... .. "\\zs")]], symbol_name)
  editor.type_keys("hK")
  editor.wait_until(
    "the hover window opens over " .. symbol_name,
    "return (" .. "function() " .. hover_window_text_source .. " end)():find(..., 1, true) ~= nil",
    language_server_timeout_milliseconds,
    symbol_name
  )
  return editor.evaluate(hover_window_text_source)
end

local function expect_text_to_contain(text, expected_fragments)
  for _, expected_fragment in ipairs(expected_fragments) do
    if not text:find(expected_fragment, 1, true) then
      error("expected " .. vim.inspect(text) .. " to contain " .. vim.inspect(expected_fragment), 2)
    end
  end
end

checks.check("K shows the interface behind a value, labelled as an interface", function()
  editor.open_file(oxc_project .. "/src/hover-target.ts")
  editor.wait_until("vtsls attaches", has_attached_client_source, language_server_timeout_milliseconds, "vtsls")
  editor.evaluate([[vim.fn.search("const visitor\\zs")]])
  editor.type_keys("h")
  editor.wait_until(
    "vtsls answers hover requests",
    language_server_answers_hover_source,
    language_server_timeout_milliseconds
  )
  expect_text_to_contain(hover_over("visitor"), {
    "const visitor: Visitor",
    "**interface** `Visitor` — src/hover-target.ts:1",
    "interface Visitor {",
    "  visits: number",
  })
end)

checks.check("K shows a type alias, labelled with the shape of the type it names", function()
  expect_text_to_contain(hover_over("greeting"), {
    "**type alias · union** `Greeting` — src/hover-target.ts:6",
    "type Greeting = 'hello' | 'welcome back'",
  })
end)

checks.check("K on a type name says what sort of type it is", function()
  editor.evaluate([[vim.fn.cursor(1, 1); vim.fn.search("greeting: \\zsGreeting")]])
  editor.type_keys("K")
  editor.wait_until(
    "the hover window opens over the type name",
    "return (" .. "function() " .. hover_window_text_source .. " end)():find(..., 1, true) ~= nil",
    language_server_timeout_milliseconds,
    "**type alias · union** `Greeting`"
  )
end)

checks.check("K shows a declaration from the TypeScript library", function()
  expect_text_to_contain(hover_over("pageTitle"), { "**interface** `Document`", "interface Document extends" })
end)

checks.check("K shows plain hover text for a value of a primitive type", function()
  local hover_text = hover_over("visitCount")
  expect_text_to_contain(hover_text, { "const visitCount: number" })
  checks.expect_equal(hover_text:find("---", 1, true), nil)
end)

checks.check("changed and added lines are highlighted like a diff view", function()
  editor.type_keys("<Esc>")
  editor.open_file(oxc_project .. "/tsconfig.json")
  checks.expect_equal(editor.evaluate(line_backgrounds_source), no_line_background_is_highlighted)
  editor.evaluate([[
    vim.api.nvim_buf_set_lines(0, 3, 4, false, { '    "target": "ES2024",' })
    vim.api.nvim_buf_set_lines(0, 9, 9, false, { '  "exclude": ["dist"]' })
  ]])
  wait_until_line_backgrounds_are(
    editor,
    "the changed and the added line are highlighted",
    every_line_background_is_highlighted,
    edit_timeout_milliseconds
  )
end)

checks.check("the changed words inside a changed line are highlighted", function()
  editor.wait_until("the changed character stands out", is_changed_word_highlighted_source, edit_timeout_milliseconds)
end)

checks.check("<leader>uH hides and shows the diff highlights", function()
  checks.expect_equal(editor.evaluate(has_key_mapping_source, "n", "<leader>uH"), true)
  editor.type_keys("<Space>uH")
  wait_until_line_backgrounds_are(
    editor,
    "the line highlights are gone",
    no_line_background_is_highlighted,
    edit_timeout_milliseconds
  )
  checks.expect_equal(editor.evaluate(is_changed_word_highlighted_source), false)
  editor.type_keys("<Space>uH")
  wait_until_line_backgrounds_are(
    editor,
    "the line highlights are back",
    every_line_background_is_highlighted,
    edit_timeout_milliseconds
  )
  editor.wait_until("the changed character stands out", is_changed_word_highlighted_source, edit_timeout_milliseconds)
end)

checks.check("the diff highlights follow the buffer when a change is undone", function()
  editor.evaluate([[vim.cmd("edit!")]])
  wait_until_line_backgrounds_are(
    editor,
    "the line highlights are gone",
    no_line_background_is_highlighted,
    edit_timeout_milliseconds
  )
end)

checks.check("the HTML, CSS and JSON language servers attach", function()
  local servers_by_file = {
    ["src/page.html"] = "html",
    ["src/styles.css"] = "cssls",
    ["src/settings.json"] = "jsonls",
  }
  for relative_path, server_name in pairs(servers_by_file) do
    editor.open_file(oxc_project .. "/" .. relative_path)
    editor.wait_until(
      server_name .. " attaches",
      has_attached_client_source,
      language_server_timeout_milliseconds,
      server_name
    )
  end
end)

checks.check("the debugger can run JavaScript and TypeScript in Node and Chrome", function()
  checks.expect_equal(
    editor.evaluate([[
      local dap = require("dap")
      return {
        dap.adapters["pwa-node"] ~= nil,
        dap.adapters["pwa-chrome"] ~= nil,
        dap.configurations.typescript[1].name,
        dap.configurations.typescriptreact[1].name,
        dap.configurations.javascript[1].name,
      }
    ]]),
    { true, true, "Launch file", "Launch file", "Launch file" }
  )
end)

checks.check("<leader>db adds a breakpoint on the current line and removes it again", function()
  editor.open_file(editor.evaluate(write_debug_target_source))
  editor.evaluate([[vim.fn.cursor(2, 1)]])
  editor.type_keys("<Space>db")
  editor.wait_until("the breakpoint is added", build_breakpoint_lines_check_source({ 2 }), edit_timeout_milliseconds)
  editor.type_keys("<Space>db")
  editor.wait_until("the breakpoint is removed", build_breakpoint_lines_check_source({}), edit_timeout_milliseconds)
end)

checks.check("<leader>dx clears every breakpoint", function()
  editor.type_keys("<Space>db")
  editor.wait_until("the first breakpoint is added", build_breakpoint_lines_check_source({ 2 }), edit_timeout_milliseconds)
  editor.evaluate([[vim.fn.cursor(3, 1)]])
  editor.type_keys("<Space>db")
  editor.wait_until("both breakpoints are added", build_breakpoint_lines_check_source({ 2, 3 }), edit_timeout_milliseconds)
  editor.type_keys("<Space>dx")
  editor.wait_until("the breakpoints are cleared", build_breakpoint_lines_check_source({}), edit_timeout_milliseconds)
end)

checks.check("a debug session stops on a breakpoint", function()
  editor.evaluate([[vim.fn.cursor(2, 1)]])
  editor.type_keys("<Space>db")
  editor.wait_until("the breakpoint is added", build_breakpoint_lines_check_source({ 2 }), edit_timeout_milliseconds)
  editor.evaluate([[
    local dap = require("dap")
    dap.run(dap.configurations.javascript[1])
  ]])
  editor.wait_until(
    "the session stops on the breakpoint",
    is_stopped_on_second_line_source,
    language_server_timeout_milliseconds
  )
  editor.evaluate([[require("dap").terminate()]])
  editor.wait_until("the session ends", has_no_debug_session_source, edit_timeout_milliseconds)
  editor.type_keys("<Space>dx")
  editor.wait_until("the breakpoints are cleared", build_breakpoint_lines_check_source({}), edit_timeout_milliseconds)
end)

checks.check("long lines wrap at word boundaries with an indented continuation", function()
  checks.expect_equal(
    editor.evaluate([[return { vim.o.wrap, vim.o.linebreak, vim.o.breakindent, vim.o.showbreak }]]),
    { true, true, true, "↪ " }
  )
end)

checks.check("the file explorer shows hidden and git-ignored files", function()
  checks.expect_equal(
    editor.evaluate([[
      local explorer = Snacks.config.picker.sources.explorer
      return { explorer.hidden, explorer.ignored }
    ]]),
    { true, true }
  )
end)

checks.check("the colorscheme is catppuccin", function()
  checks.expect_equal(editor.evaluate([[return vim.g.colors_name:sub(1, 10)]]), "catppuccin")
end)

checks.check("yank history, test runner and smart increment keys are mapped", function()
  for _, key in ipairs({ "<leader>sy", "<leader>tt", "<leader>tr", "<C-a>" }) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
  checks.expect_equal(editor.evaluate([[return vim.fn.maparg(vim.keycode("<leader>p"), "n")]]), "")
end)

checks.check("the test runner uses vitest", function()
  checks.expect_equal(
    editor.evaluate([[
      local adapters = LazyVim.opts("neotest").adapters
      return adapters ~= nil and adapters["neotest-vitest"] ~= nil
    ]]),
    true
  )
end)

checks.check("the test runners are picked from package.json", function()
  checks.expect_equal(
    editor.evaluate([[
      local adapters = LazyVim.opts("neotest").adapters
      local jest_is_test_file = adapters["neotest-jest"].isTestFile
      local playwright_options = adapters["neotest-playwright"].options
      require("lazy").load({ plugins = { "neotest-jest", "neotest-playwright", "nvim-nio", "plenary.nvim" } })
      vim.opt.runtimepath:append(vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "neotest"))
      local function write_test_file(dependency_name)
        local project_directory = vim.fn.tempname()
        vim.fn.mkdir(project_directory .. "/src", "p")
        vim.fn.writefile({ '{ "devDependencies": { "' .. dependency_name .. '": "1" } }' }, project_directory .. "/package.json")
        local test_file = project_directory .. "/src/example.test.ts"
        vim.fn.writefile({ "" }, test_file)
        return test_file
      end
      local function run_asynchronously(callback)
        local result
        require("nio").run(function()
          result = callback()
        end)
        vim.wait(5000, function()
          return result ~= nil
        end)
        return result
      end
      local vitest_file = write_test_file("vitest")
      local jest_file = write_test_file("jest")
      local playwright_file = write_test_file("@playwright/test")
      return {
        playwright_options.persist_project_selection,
        playwright_options.enable_dynamic_test_discovery,
        run_asynchronously(function()
          return { jest_is_test_file(vitest_file), jest_is_test_file(jest_file), jest_is_test_file(playwright_file) }
        end),
        {
          playwright_options.is_test_file(vitest_file),
          playwright_options.is_test_file(jest_file),
          playwright_options.is_test_file(playwright_file),
        },
      }
    ]]),
    { true, true, { false, true, false }, { false, false, true } }
  )
end)

checks.check("<leader>cu removes unused imports in a TypeScript buffer", function()
  editor.open_file(oxc_project .. "/src/hover-target.ts")
  editor.wait_until("vtsls attaches", has_attached_client_source, language_server_timeout_milliseconds, "vtsls")
  editor.wait_until(
    "the import keys are mapped",
    [[return vim.fn.maparg(vim.g.mapleader .. "cu", "n") ~= "" and vim.fn.maparg(vim.g.mapleader .. "co", "n") ~= ""]],
    language_server_timeout_milliseconds
  )
  checks.expect_equal(
    editor.evaluate([[
      local requested_kinds
      local original_code_action = vim.lsp.buf.code_action
      vim.lsp.buf.code_action = function(options)
        requested_kinds = options.context.only
      end
      vim.fn.maparg(vim.g.mapleader .. "cu", "n", false, true).callback()
      vim.lsp.buf.code_action = original_code_action
      return requested_kinds
    ]]),
    { "source.removeUnusedImports.ts" }
  )
end)

checks.check("tailwind class helper functions are recognised alongside the extra's settings", function()
  checks.expect_equal(
    editor.evaluate([[
      local settings = vim.lsp.config.tailwindcss.settings.tailwindCSS
      return { settings.classFunctions, settings.includeLanguages.heex }
    ]]),
    { { "cva", "cx", "clsx", "cn", "tw", "twMerge" }, "html-eex" }
  )
end)

checks.check("dashes belong to words in stylesheets", function()
  for _, filetype in ipairs({ "css", "scss", "less" }) do
    checks.expect_equal(
      {
        filetype,
        editor.evaluate([[
          vim.cmd.enew()
          vim.bo.filetype = ...
          return vim.tbl_contains(vim.opt_local.iskeyword:get(), "-")
        ]], filetype),
      },
      { filetype, true }
    )
  end
end)

checks.check("JSON files are not concealed", function()
  checks.expect_equal(
    editor.evaluate([[
      vim.cmd.enew()
      vim.bo.filetype = "json"
      return vim.wo.conceallevel
    ]]),
    0
  )
end)

checks.check("the live preview plugin is installed and <leader>ol and <leader>oL are mapped", function()
  checks.expect_equal(editor.evaluate([[return require("lazy.core.config").plugins["live-preview.nvim"] ~= nil]]), true)
  for _, key in ipairs({ "<leader>ol", "<leader>oL" }) do
    checks.expect_equal({ key, editor.evaluate(has_key_mapping_source, "n", key) }, { key, true })
  end
end)

checks.check("the cursor keeps context and spelling is British English", function()
  checks.expect_equal(editor.evaluate([[return { vim.o.scrolloff, vim.o.spelllang }]]), { 8, "en_gb" })
end)

checks.check("inactive windows are dimmed", function()
  checks.expect_equal(editor.evaluate([[return require("catppuccin").options.dim_inactive.enabled]]), true)
end)

checks.check("the Chrome debug adapter and dev server configuration exist for frontend filetypes", function()
  checks.expect_equal(
    editor.evaluate([[
      local dap = require("dap")
      local missing = {}
      if not dap.adapters["pwa-chrome"] then
        table.insert(missing, "adapter")
      end
      for _, filetype in ipairs({ "typescript", "javascript", "typescriptreact", "javascriptreact", "vue", "svelte", "astro" }) do
        local has_chrome = false
        local has_launch = false
        local has_attach = false
        for _, configuration in ipairs(dap.configurations[filetype] or {}) do
          has_chrome = has_chrome or configuration.name == "Launch Chrome against dev server"
          has_launch = has_launch or configuration.name == "Launch file"
          has_attach = has_attach or configuration.name == "Attach"
        end
        local is_web_framework = filetype == "vue" or filetype == "svelte" or filetype == "astro"
        if not (has_chrome and has_attach and has_launch ~= is_web_framework) then
          table.insert(missing, filetype)
        end
      end
      return missing
    ]]),
    {}
  )
end)

local function close_and_delete_generated_file(file_path)
  editor.wait_until(
    "the language servers answer every pending request",
    [[
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        if next(client.requests) ~= nil then
          return false
        end
      end
      return true
    ]],
    edit_timeout_milliseconds
  )
  editor.open_file(oxc_project .. "/src/lint-target.ts")
  editor.evaluate("vim.cmd.bwipeout({ bang = true, args = { ... } })", file_path)
  os.remove(file_path)
end

local function copy_fixture(source_path, copy_path)
  vim.fn.writefile(vim.fn.readfile(source_path), copy_path)
  return copy_path
end

checks.check("saving applies the safe oxlint fixes", function()
  local autofix_target = copy_fixture(oxc_project .. "/src/lint-target.ts", oxc_project .. "/src/autofix-target.ts")
  local is_passing, failure_reason = pcall(function()
    editor.open_file(autofix_target)
    editor.wait_until("oxlint attaches", has_attached_client_source, language_server_timeout_milliseconds, "oxlint")
    editor.evaluate("vim.cmd.write()")
    checks.expect_equal(editor.evaluate(buffer_contains_source, "const cartLabel"), true)
    checks.expect_equal(editor.evaluate(buffer_contains_source, "productCount == 0"), true)
    checks.expect_equal(vim.fn.readfile(autofix_target)[3], "  const cartLabel = 'Cart'")
  end)
  close_and_delete_generated_file(autofix_target)
  assert(is_passing, failure_reason)
end)

checks.check("saving applies preferred TypeScript quick fixes but keeps unused code", function()
  local quick_fix_target = oxc_project .. "/src/quick-fix-target.ts"
  vim.fn.writefile({
    "export function welcome(visitorName: string) {",
    "  const unusedValue = 1",
    "  consol.log(visitorName)",
    "  if (visitorName == 'Ada') {",
    "    return describeCart(1)",
    "  }",
    "  return describeCart(2)",
    "}",
  }, quick_fix_target)
  local is_passing, failure_reason = pcall(function()
    editor.open_file(quick_fix_target)
    editor.wait_until(
      "vtsls reports the misspelling and the missing import",
      [[
        local error_count = 0
        for _, diagnostic in ipairs(vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })) do
          if diagnostic.source == "ts" then
            error_count = error_count + 1
          end
        end
        return error_count >= 3
      ]],
      language_server_timeout_milliseconds
    )
    editor.evaluate("vim.cmd.write()")
    local saved_text = table.concat(vim.fn.readfile(quick_fix_target), "\n")
    local _, import_count = saved_text:gsub("import { describeCart } from './lint%-target'", "")
    checks.expect_equal(import_count, 1)
    checks.expect_equal(saved_text:find("console.log(visitorName)", 1, true) ~= nil, true)
    checks.expect_equal(saved_text:find("const unusedValue = 1", 1, true) ~= nil, true)
    checks.expect_equal(saved_text:find("visitorName == 'Ada'", 1, true) ~= nil, true)
  end)
  close_and_delete_generated_file(quick_fix_target)
  assert(is_passing, failure_reason)
end)

checks.check("saving a file type with no formatter trims trailing whitespace and blank lines", function()
  local plain_text_file = vim.fn.tempname() .. ".txt"
  vim.fn.writefile({ "first line   ", "second line\t", "", "" }, plain_text_file)
  editor.open_file(plain_text_file)
  editor.evaluate("vim.cmd.write()")
  checks.expect_equal(editor.read_buffer_lines(), { "first line", "second line" })
  editor.evaluate("vim.cmd.bwipeout({ bang = true })")
  os.remove(plain_text_file)
end)

checks.check("saving a JSONC file with syntax errors repairs and formats it", function()
  local jsonc_file = vim.fn.tempname() .. ".jsonc"
  vim.fn.writefile({ "{", "  // note", "    mode:'dev'", '"b": [1,2 tru]', '"c": {"d": nul' }, jsonc_file)
  editor.open_file(jsonc_file)
  editor.evaluate("vim.cmd.write()")
  checks.expect_equal(
    editor.read_buffer_lines(),
    { "{", "  // note", '  "mode": "dev",', '  "b": [1, 2, true],', '  "c": { "d": null }', "}" }
  )
  editor.evaluate("vim.cmd.bwipeout({ bang = true })")
  os.remove(jsonc_file)
end)

checks.check("a JSONC file in a project with an oxfmt config keeps the project's trailing commas", function()
  local jsonc_file = oxc_project .. "/src/trailing-commas.jsonc"
  vim.fn.writefile({ "{", '  "a": 1,', '  "b": 2', "}" }, jsonc_file)
  local is_passing, failure_reason = pcall(function()
    editor.open_file(jsonc_file)
    editor.evaluate("vim.cmd.write()")
    checks.expect_equal(editor.read_buffer_lines(), { "{", '  "a": 1,', '  "b": 2,', "}" })
  end)
  close_and_delete_generated_file(jsonc_file)
  assert(is_passing, failure_reason)
end)

checks.check("no errors or warnings were shown during the session", function()
  checks.expect_equal(editor.evaluate(visible_problems_source), {})
end)

editor.stop()
checks.finish()
