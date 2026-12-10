local request_timeout_milliseconds = 2000
local maximum_quick_fixes_per_save = 20
local diagnostic_tracking_namespace = vim.api.nvim_create_namespace("fix_on_save_diagnostic_positions")

local function list_code_action_kinds(client)
  return vim.tbl_get(client.server_capabilities, "codeActionProvider", "codeActionKinds") or {}
end

local function list_fix_all_kinds(client)
  return vim.tbl_filter(function(kind)
    return kind == "source.fixAll" or vim.startswith(kind, "source.fixAll.")
  end, list_code_action_kinds(client))
end

local function is_linter_with_its_own_fix_all(client)
  return vim.iter(list_fix_all_kinds(client)):any(function(kind)
    return vim.startswith(kind, "source.fixAll.")
  end)
end

local function offers_quick_fixes(client)
  return vim.tbl_contains(list_code_action_kinds(client), "quickfix") and not is_linter_with_its_own_fix_all(client)
end

local function list_code_action_clients(buffer)
  return vim.lsp.get_clients({ bufnr = buffer, method = "textDocument/codeAction" })
end

local function resolve_code_action(client, code_action, buffer)
  if code_action.edit or not client:supports_method("codeAction/resolve") then
    return code_action
  end
  local response = client:request_sync("codeAction/resolve", code_action, request_timeout_milliseconds, buffer)
  return response and response.result or code_action
end

local function request_code_actions(client, buffer, range, context)
  local response = client:request_sync("textDocument/codeAction", {
    textDocument = vim.lsp.util.make_text_document_params(buffer),
    range = range,
    context = context,
  }, request_timeout_milliseconds, buffer)
  return response and response.result or {}
end

local function apply_code_action(client, code_action, buffer)
  local resolved_action = resolve_code_action(client, code_action, buffer)
  if resolved_action.edit then
    vim.lsp.util.apply_workspace_edit(resolved_action.edit, client.offset_encoding)
  end
end

local function is_from_client(diagnostic, client)
  local namespace_name = vim.diagnostic.get_namespace(diagnostic.namespace).name
  local client_namespace_name = ("nvim.lsp.%s.%d"):format(client.name, client.id)
  return namespace_name == client_namespace_name or vim.startswith(namespace_name, client_namespace_name .. ".")
end

local function is_unused_code(lsp_diagnostic)
  return vim.tbl_contains(lsp_diagnostic.tags or {}, vim.lsp.protocol.DiagnosticTag.Unnecessary)
end

local function list_fixable_errors(client, buffer)
  local fixable_errors = vim.tbl_filter(function(diagnostic)
    local lsp_diagnostic = vim.tbl_get(diagnostic, "user_data", "lsp")
    return lsp_diagnostic ~= nil and is_from_client(diagnostic, client) and not is_unused_code(lsp_diagnostic)
  end, vim.diagnostic.get(buffer, { severity = vim.diagnostic.severity.ERROR }))
  return vim.list_slice(fixable_errors, 1, maximum_quick_fixes_per_save)
end

local function track_position_of(diagnostic, buffer)
  return vim.api.nvim_buf_set_extmark(buffer, diagnostic_tracking_namespace, diagnostic.lnum, diagnostic.col, {
    end_row = diagnostic.end_lnum or diagnostic.lnum,
    end_col = diagnostic.end_col or diagnostic.col,
    strict = false,
  })
end

local function read_tracked_range(extmark_id, buffer, offset_encoding)
  local start_row, start_column, details =
    unpack(vim.api.nvim_buf_get_extmark_by_id(buffer, diagnostic_tracking_namespace, extmark_id, { details = true }))
  local function to_lsp_position(row, column)
    return { line = row, character = vim.lsp.util.character_offset(buffer, row, column, offset_encoding) }
  end
  return {
    start = to_lsp_position(start_row, start_column),
    ["end"] = to_lsp_position(details.end_row, details.end_col),
  }
end

local function apply_preferred_quick_fixes(client, buffer)
  local tracked_errors = vim.tbl_map(function(diagnostic)
    return { lsp_diagnostic = diagnostic.user_data.lsp, extmark_id = track_position_of(diagnostic, buffer) }
  end, list_fixable_errors(client, buffer))

  for _, tracked_error in ipairs(tracked_errors) do
    local current_range = read_tracked_range(tracked_error.extmark_id, buffer, client.offset_encoding)
    local current_diagnostic = vim.tbl_extend("force", tracked_error.lsp_diagnostic, { range = current_range })
    local code_actions = request_code_actions(
      client,
      buffer,
      current_range,
      { only = { "quickfix" }, diagnostics = { current_diagnostic } }
    )
    local preferred_action = vim.iter(code_actions):find(function(code_action)
      return code_action.isPreferred == true
    end)
    if preferred_action then
      apply_code_action(client, preferred_action, buffer)
    end
  end

  vim.api.nvim_buf_clear_namespace(buffer, diagnostic_tracking_namespace, 0, -1)
end

local function apply_fix_all(client, buffer)
  local line_count = vim.api.nvim_buf_line_count(buffer)
  local whole_buffer = { start = { line = 0, character = 0 }, ["end"] = { line = line_count, character = 0 } }
  for _, code_action in
    ipairs(request_code_actions(client, buffer, whole_buffer, { only = list_fix_all_kinds(client), diagnostics = {} }))
  do
    apply_code_action(client, code_action, buffer)
  end
end

local function apply_fixes_on_save(buffer)
  for _, client in ipairs(list_code_action_clients(buffer)) do
    if offers_quick_fixes(client) then
      apply_preferred_quick_fixes(client, buffer)
    end
  end
  for _, client in ipairs(list_code_action_clients(buffer)) do
    if #list_fix_all_kinds(client) > 0 then
      apply_fix_all(client, buffer)
    end
  end
end

local fix_on_save_formatter = {
  name = "fix all: lsp",
  primary = false,
  priority = 300,
  format = apply_fixes_on_save,
  sources = function(buffer)
    local fixing_clients = vim.tbl_filter(function(client)
      return offers_quick_fixes(client) or #list_fix_all_kinds(client) > 0
    end, list_code_action_clients(buffer))
    return vim.tbl_map(function(client)
      return client.name
    end, fixing_clients)
  end,
}

return fix_on_save_formatter
