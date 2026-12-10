local json_repair = {}

local punctuation = { ["{"] = true, ["}"] = true, ["["] = true, ["]"] = true, [":"] = true, [","] = true }
local curly_quotes = { ["“"] = true, ["”"] = true, ["‘"] = true, ["’"] = true }
local curly_quote_length = #"“"
local value_starts = { string = true, literal = true, ["{"] = true, ["["] = true }
local literal_replacements =
  { ["true"] = "true", ["false"] = "false", ["null"] = "null", none = "null", undefined = "null" }
local json_literals = { "true", "false", "null" }
local shortest_literal_prefix_length = 2

local function find_curly_quote_at(text, position)
  local candidate = text:sub(position, position + curly_quote_length - 1)
  return curly_quotes[candidate] and candidate or nil
end

local function is_string_delimiter_at(text, position)
  local character = text:sub(position, position)
  return character == '"' or character == "'" or find_curly_quote_at(text, position) ~= nil
end

local function scan_string(text, first_position)
  local opening_quote = find_curly_quote_at(text, first_position) or text:sub(first_position, first_position)
  local is_curly = curly_quotes[opening_quote] ~= nil
  local position = first_position + #opening_quote
  while position <= #text do
    local character = text:sub(position, position)
    if character == "\\" then
      position = position + 2
    elseif character == "\n" then
      break
    elseif is_curly and find_curly_quote_at(text, position) then
      return {
        content_first = first_position + #opening_quote,
        content_last = position - 1,
        last = position + curly_quote_length - 1,
        is_closed = true,
        quote = opening_quote,
      }
    elseif not is_curly and character == opening_quote then
      local is_followed_by_word = text:sub(position + 1):match("^[ \t]*[%w_]") ~= nil
      local first_delimiter = is_followed_by_word and text:sub(first_position + 1, position - 1):find("[,:]")
      if first_delimiter then
        local content_last = first_position + first_delimiter - 1
        while content_last > first_position and text:sub(content_last, content_last):match("%s") do
          content_last = content_last - 1
        end
        return {
          content_first = first_position + 1,
          content_last = content_last,
          last = content_last,
          is_closed = false,
          quote = opening_quote,
        }
      end
      return {
        content_first = first_position + 1,
        content_last = position - 1,
        last = position,
        is_closed = true,
        quote = opening_quote,
      }
    else
      position = position + 1
    end
  end
  local content_last = math.min(position, #text + 1) - 1
  return {
    content_first = first_position + #opening_quote,
    content_last = content_last,
    last = content_last,
    is_closed = false,
    quote = opening_quote,
  }
end

local function find_literal_end(text, first_position)
  local position = first_position
  while position < #text do
    local next_position = position + 1
    local next_character = text:sub(next_position, next_position)
    if
      next_character:match("%s")
      or punctuation[next_character]
      or next_character == "/"
      or is_string_delimiter_at(text, next_position)
    then
      break
    end
    position = next_position
  end
  return position
end

local function scan_tokens(text)
  local tokens = {}
  local position = 1
  while position <= #text do
    local character = text:sub(position, position)
    local two_characters = text:sub(position, position + 1)
    if character:match("%s") then
      position = position + 1
    elseif two_characters == "//" then
      position = (text:find("\n", position, true) or #text) + 1
    elseif two_characters == "/*" then
      local _, comment_end = text:find("*/", position + 2, true)
      position = (comment_end or #text) + 1
    elseif punctuation[character] then
      table.insert(tokens, { kind = character, first = position, last = position })
      position = position + 1
    elseif is_string_delimiter_at(text, position) then
      local string_token = scan_string(text, position)
      string_token.kind = "string"
      string_token.first = position
      table.insert(tokens, string_token)
      position = string_token.last + 1
    else
      local literal_end = find_literal_end(text, position)
      if text:sub(literal_end + 1):match('^"%s*:') then
        table.insert(
          tokens,
          {
            kind = "string",
            first = position,
            last = literal_end + 1,
            quote = '"',
            is_closed = true,
            is_missing_opening_quote = true,
          }
        )
        position = literal_end + 2
      else
        table.insert(
          tokens,
          { kind = "literal", first = position, last = literal_end, text = text:sub(position, literal_end) }
        )
        position = literal_end + 1
      end
    end
  end
  return tokens
end

local function convert_to_double_quoted_content(content, quote)
  local converted_characters = {}
  local position = 1
  while position <= #content do
    local character = content:sub(position, position)
    local next_character = content:sub(position + 1, position + 1)
    if character == "\\" and next_character == "'" and quote == "'" then
      table.insert(converted_characters, "'")
      position = position + 2
    elseif character == "\\" then
      table.insert(converted_characters, character .. next_character)
      position = position + 2
    elseif character == '"' then
      table.insert(converted_characters, '\\"')
      position = position + 1
    else
      table.insert(converted_characters, character)
      position = position + 1
    end
  end
  return table.concat(converted_characters)
end

local function find_literal_replacement(literal_text)
  local lowered_text = literal_text:lower()
  if literal_replacements[lowered_text] then
    return literal_replacements[lowered_text]
  end
  if #lowered_text >= shortest_literal_prefix_length then
    for _, json_literal in ipairs(json_literals) do
      if vim.startswith(json_literal, lowered_text) then
        return json_literal
      end
    end
  end
  if literal_text:match("^%a") then
    return '"' .. literal_text .. '"'
  end
  return literal_text
end

local function find_repair_edits(text, tokens)
  local edits = {}
  local function replace_range(first, last, replacement)
    table.insert(edits, { first = first, last = last, text = replacement, order = #edits })
  end
  local function insert_after(position, insertion)
    replace_range(position + 1, position, insertion)
  end
  local function insert_before(position, insertion)
    replace_range(position, position - 1, insertion)
  end
  local function delete_token(token)
    replace_range(token.first, token.last, "")
  end

  local function repair_string(token)
    if token.is_missing_opening_quote then
      insert_before(token.first, '"')
      return
    end
    if token.quote == '"' then
      if not token.is_closed then
        insert_after(token.last, '"')
      end
      return
    end
    local content = text:sub(token.content_first, token.content_last)
    replace_range(token.first, token.last, '"' .. convert_to_double_quoted_content(content, token.quote) .. '"')
  end

  local function repair_key(token)
    if token.kind == "string" then
      repair_string(token)
    else
      replace_range(token.first, token.last, '"' .. token.text .. '"')
    end
  end

  local function repair_value(token)
    if token.kind == "string" then
      repair_string(token)
    elseif token.kind == "literal" then
      local replacement = find_literal_replacement(token.text)
      if replacement ~= token.text then
        replace_range(token.first, token.last, replacement)
      end
    end
  end

  local containers = {}
  local last_value_position = nil
  local last_token_position = 0

  local function expect_next_member(container)
    container.expecting = container.kind == "object" and "key" or "value"
  end

  local function fill_missing_value_before(container, position)
    if container.kind ~= "object" then
      return
    end
    if container.expecting == "value" then
      insert_before(position, "null")
    elseif container.expecting == "colon" then
      insert_after(container.key_last, ": null")
    end
  end

  local function close_container_with(token)
    local closing_kind = token.kind == "}" and "object" or "array"
    local matching_index = nil
    for index = #containers, 1, -1 do
      if containers[index].kind == closing_kind then
        matching_index = index
        break
      end
    end
    if not matching_index then
      delete_token(token)
      return
    end
    while #containers > matching_index do
      local unclosed_container = table.remove(containers)
      fill_missing_value_before(unclosed_container, token.first)
      insert_before(token.first, unclosed_container.kind == "object" and "}" or "]")
    end
    fill_missing_value_before(containers[#containers], token.first)
    table.remove(containers)
    last_value_position = token.last
  end

  for _, token in ipairs(tokens) do
    local container = containers[#containers]

    if token.kind == "}" or token.kind == "]" then
      close_container_with(token)
      local parent_container = containers[#containers]
      if parent_container then
        parent_container.expecting = "comma"
      end
    elseif token.kind == "," then
      if container and container.expecting == "comma" then
        expect_next_member(container)
      elseif container and container.kind == "object" and container.expecting ~= "key" then
        fill_missing_value_before(container, token.first)
        expect_next_member(container)
      elseif container then
        delete_token(token)
      end
    elseif token.kind == ":" then
      if container and container.kind == "object" and container.expecting == "colon" then
        container.expecting = "value"
      elseif container then
        delete_token(token)
      end
    elseif value_starts[token.kind] then
      if container and container.expecting == "comma" then
        insert_after(last_value_position, ",")
        expect_next_member(container)
      end
      if container and container.kind == "object" and container.expecting == "colon" then
        insert_after(container.key_last, ":")
        container.expecting = "value"
      end

      if container and container.expecting == "key" and (token.kind == "string" or token.kind == "literal") then
        repair_key(token)
        container.expecting = "colon"
        container.key_last = token.last
      else
        repair_value(token)
        if container then
          container.expecting = "comma"
        end
        if token.kind == "{" or token.kind == "[" then
          table.insert(containers, {
            kind = token.kind == "{" and "object" or "array",
            expecting = token.kind == "{" and "key" or "value",
          })
        else
          last_value_position = token.last
        end
      end
    end

    last_token_position = token.last
  end

  for index = #containers, 1, -1 do
    local unclosed_container = containers[index]
    if unclosed_container.kind == "object" and unclosed_container.expecting == "value" then
      insert_after(last_token_position, " null")
    elseif unclosed_container.kind == "object" and unclosed_container.expecting == "colon" then
      insert_after(unclosed_container.key_last, ": null")
    end
    insert_after(last_token_position, unclosed_container.kind == "object" and "}" or "]")
  end

  table.sort(edits, function(first_edit, second_edit)
    if first_edit.first ~= second_edit.first then
      return first_edit.first < second_edit.first
    end
    return first_edit.order < second_edit.order
  end)
  return edits
end

local function parses_as_jsonc(text)
  local tokens = scan_tokens(text)
  local json_parts = {}
  for index, token in ipairs(tokens) do
    local next_token = tokens[index + 1]
    local is_trailing_comma = token.kind == "," and next_token and (next_token.kind == "}" or next_token.kind == "]")
    if not is_trailing_comma then
      table.insert(json_parts, text:sub(token.first, token.last))
    end
  end
  return pcall(vim.json.decode, table.concat(json_parts, " "))
end

function json_repair.repair(text)
  local edits = find_repair_edits(text, scan_tokens(text))
  if #edits == 0 then
    return text
  end
  local repaired_parts = {}
  local copied_until = 0
  for _, edit in ipairs(edits) do
    table.insert(repaired_parts, text:sub(copied_until + 1, edit.first - 1) .. edit.text)
    copied_until = edit.last
  end
  table.insert(repaired_parts, text:sub(copied_until + 1))
  local repaired_text = table.concat(repaired_parts)
  return parses_as_jsonc(repaired_text) and repaired_text or text
end

json_repair.conform_formatter = {
  format = function(_, _, lines, callback)
    callback(nil, vim.split(json_repair.repair(table.concat(lines, "\n")), "\n", { plain = true }))
  end,
}

return json_repair
