local json_missing_commas = {}

local punctuation = { ["{"] = true, ["}"] = true, ["["] = true, ["]"] = true, [":"] = true, [","] = true }

local function find_string_end(text, opening_quote_position)
  local position = opening_quote_position + 1
  while position <= #text do
    local character = text:sub(position, position)
    if character == "\\" then
      position = position + 2
    elseif character == '"' then
      return position
    else
      position = position + 1
    end
  end
  return #text
end

local function find_literal_end(text, start_position)
  local position = start_position
  while position < #text do
    local next_character = text:sub(position + 1, position + 1)
    if next_character:match("%s") or punctuation[next_character] or next_character == '"' or next_character == "/" then
      break
    end
    position = position + 1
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
      table.insert(tokens, { kind = character, last_position = position })
      position = position + 1
    elseif character == '"' then
      local string_end = find_string_end(text, position)
      table.insert(tokens, { kind = "string", last_position = string_end })
      position = string_end + 1
    else
      local literal_end = find_literal_end(text, position)
      table.insert(tokens, { kind = "literal", last_position = literal_end })
      position = literal_end + 1
    end
  end
  return tokens
end

local value_starts = { string = true, literal = true, ["{"] = true, ["["] = true }

local function find_missing_comma_positions(tokens)
  local containers = {}
  local last_value_position = nil
  local missing_comma_positions = {}

  for _, token in ipairs(tokens) do
    local container = containers[#containers]

    if container and container.expecting == "comma" and value_starts[token.kind] then
      table.insert(missing_comma_positions, last_value_position)
      container.expecting = container.kind == "object" and "key" or "value"
    end

    if token.kind == "{" or token.kind == "[" then
      if container then
        container.expecting = "comma"
      end
      table.insert(containers, {
        kind = token.kind == "{" and "object" or "array",
        expecting = token.kind == "{" and "key" or "value",
      })
    elseif token.kind == "}" or token.kind == "]" then
      table.remove(containers)
      last_value_position = token.last_position
    elseif token.kind == "," and container then
      container.expecting = container.kind == "object" and "key" or "value"
    elseif token.kind == ":" and container then
      container.expecting = "value"
    elseif container and token.kind == "string" and container.expecting == "key" then
      container.expecting = "colon"
    elseif container and value_starts[token.kind] then
      container.expecting = "comma"
      last_value_position = token.last_position
    end
  end

  return missing_comma_positions
end

function json_missing_commas.insert(text)
  local repaired_parts = {}
  local copied_until = 0
  for _, comma_position in ipairs(find_missing_comma_positions(scan_tokens(text))) do
    table.insert(repaired_parts, text:sub(copied_until + 1, comma_position) .. ",")
    copied_until = comma_position
  end
  table.insert(repaired_parts, text:sub(copied_until + 1))
  return table.concat(repaired_parts)
end

json_missing_commas.conform_formatter = {
  format = function(_, _, lines, callback)
    callback(nil, vim.split(json_missing_commas.insert(table.concat(lines, "\n")), "\n", { plain = true }))
  end,
}

return json_missing_commas
