local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/lua/?.lua;" .. repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local json_missing_commas = require("json_missing_commas")

local function expect_repair(broken_text, repaired_text)
  checks.expect_equal(json_missing_commas.insert(broken_text), repaired_text)
end

checks.check("a comma is added between object members on separate lines", function()
  expect_repair('{\n  "a": 1\n  "b": 2\n}', '{\n  "a": 1,\n  "b": 2\n}')
end)

checks.check("the comma goes before a comment that follows the value", function()
  expect_repair('{\n  "a": 1 // note\n  /* x */ "b": 2\n}', '{\n  "a": 1, // note\n  /* x */ "b": 2\n}')
end)

checks.check("a comma is added between array elements", function()
  expect_repair("[1, 2 3]", "[1, 2, 3]")
  expect_repair('["x" true null]', '["x", true, null]')
end)

checks.check("a comma is added after a closing brace or bracket", function()
  expect_repair('[{ "a": 1 } { "b": [2] } [3]]', '[{ "a": 1 }, { "b": [2] }, [3]]')
  expect_repair(
    '{ "c": { "d": true "e": null } "f": [1] "g": 1 }',
    '{ "c": { "d": true, "e": null }, "f": [1], "g": 1 }'
  )
end)

checks.check("valid JSONC with comments, trailing commas and tricky strings is left alone", function()
  local valid_text =
    '{\n  // "a" "b"\n  "url": "http://x // y",\n  "quote": "say \\"hi\\" \\\\",\n  /* "c" 1 */\n  "list": [1, 2,],\n}'
  expect_repair(valid_text, valid_text)
end)

checks.check("a missing colon is not mistaken for a missing comma", function()
  expect_repair('{ "a" 1 }', '{ "a" 1 }')
end)

checks.finish()
