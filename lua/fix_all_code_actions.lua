local fix_all_timeout_milliseconds = 2000

local function list_fix_all_kinds(client)
  local code_action_kinds = vim.tbl_get(client.server_capabilities, "codeActionProvider", "codeActionKinds") or {}
  return vim.tbl_filter(function(kind)
    return kind == "source.fixAll" or vim.startswith(kind, "source.fixAll.")
  end, code_action_kinds)
end

local function list_fix_all_clients(buffer)
  return vim.tbl_filter(function(client)
    return #list_fix_all_kinds(client) > 0
  end, vim.lsp.get_clients({ bufnr = buffer, method = "textDocument/codeAction" }))
end

local function resolve_code_action(client, code_action, buffer)
  if code_action.edit or not client:supports_method("codeAction/resolve") then
    return code_action
  end
  local response = client:request_sync("codeAction/resolve", code_action, fix_all_timeout_milliseconds, buffer)
  return response and response.result or code_action
end

local function apply_fix_all_code_actions(buffer)
  for _, client in ipairs(list_fix_all_clients(buffer)) do
    local line_count = vim.api.nvim_buf_line_count(buffer)
    local response = client:request_sync("textDocument/codeAction", {
      textDocument = vim.lsp.util.make_text_document_params(buffer),
      range = { start = { line = 0, character = 0 }, ["end"] = { line = line_count, character = 0 } },
      context = { only = list_fix_all_kinds(client), diagnostics = {} },
    }, fix_all_timeout_milliseconds, buffer)
    for _, code_action in ipairs(response and response.result or {}) do
      local resolved_action = resolve_code_action(client, code_action, buffer)
      if resolved_action.edit then
        vim.lsp.util.apply_workspace_edit(resolved_action.edit, client.offset_encoding)
      end
    end
  end
end

local fix_all_formatter = {
  name = "fix all: lsp",
  primary = false,
  priority = 300,
  format = apply_fix_all_code_actions,
  sources = function(buffer)
    return vim.tbl_map(function(client)
      return client.name
    end, list_fix_all_clients(buffer))
  end,
}

return fix_all_formatter
