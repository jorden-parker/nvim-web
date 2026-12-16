local set_keymap = vim.keymap.set

local function copy_to_clipboard(text)
  vim.fn.setreg("+", text)
  vim.notify("Copied " .. text)
end

local function copy_relative_file_path()
  copy_to_clipboard(vim.fn.expand("%:."))
end

local function copy_absolute_file_path()
  copy_to_clipboard(vim.fn.expand("%:p"))
end

local function open_nearest_package_manifest()
  local buffer_directory = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
  local manifest_path = vim.fs.find("package.json", { upward = true, path = buffer_directory })[1]
  if not manifest_path then
    vim.notify("No package.json found above this file", vim.log.levels.WARN)
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(manifest_path))
end

local function join_lines_keeping_cursor()
  local cursor_position = vim.api.nvim_win_get_cursor(0)
  vim.cmd.normal({ args = { vim.v.count1 .. "J" }, bang = true })
  vim.api.nvim_win_set_cursor(0, cursor_position)
end

local function current_line_is_blank()
  return vim.api.nvim_get_current_line():match("^%s*$") ~= nil
end

local function delete_line_keeping_copied_text()
  return vim.v.count == 0 and current_line_is_blank() and '"_dd' or "dd"
end

local function insert_at_indent_on_blank_line(insert_key)
  return function()
    local is_editable_blank_line = vim.v.count == 0
      and vim.bo.buftype == ""
      and vim.bo.modifiable
      and current_line_is_blank()
    return is_editable_blank_line and '"_cc' or insert_key
  end
end

local function copy_lines_below_and_comment_out_originals()
  local cursor_line, cursor_column = unpack(vim.api.nvim_win_get_cursor(0))
  local last_line = math.min(cursor_line + vim.v.count1 - 1, vim.api.nvim_buf_line_count(0))
  local copied_lines = vim.api.nvim_buf_get_lines(0, cursor_line - 1, last_line, false)
  vim.api.nvim_buf_set_lines(0, last_line, last_line, false, copied_lines)
  vim.cmd.normal(#copied_lines .. "gcc")
  vim.api.nvim_win_set_cursor(0, { last_line + 1, cursor_column })
end

local replace_word_under_cursor =[[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]]

set_keymap("i", "jj", "<Esc>", { desc = "Exit Insert Mode" })
set_keymap("i", "jk", "<Esc>", { desc = "Exit Insert Mode" })
set_keymap("i", "kk", "<Cmd>write<CR><Esc>", { desc = "Save File and Exit Insert Mode" })
set_keymap("n", "<leader>k", "<Cmd>write<CR>", { desc = "Save File" })
set_keymap("n", "<leader>fy", copy_relative_file_path, { desc = "Copy Relative File Path" })
set_keymap("n", "<leader>fY", copy_absolute_file_path, { desc = "Copy Absolute File Path" })
set_keymap("n", "<leader>fj", open_nearest_package_manifest, { desc = "Open Nearest package.json" })
set_keymap("n", "<leader>cw", replace_word_under_cursor, { desc = "Replace Word Under Cursor in File" })
set_keymap("n", "J", join_lines_keeping_cursor, { desc = "Join Lines" })
set_keymap("n", "n", "'Nn'[v:searchforward].'zzzv'", { expr = true, desc = "Next Search Result" })
set_keymap("n", "N", "'nN'[v:searchforward].'zzzv'", { expr = true, desc = "Prev Search Result" })
set_keymap("n", "dd", delete_line_keeping_copied_text, { expr = true, desc = "Delete Line" })
for _, insert_key in ipairs({ "i", "a", "A" }) do
  set_keymap("n", insert_key, insert_at_indent_on_blank_line(insert_key), { expr = true })
end
set_keymap("n", "ycc", copy_lines_below_and_comment_out_originals, { desc = "Copy Line and Comment Out the Original" })
