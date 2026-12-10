local repository_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = repository_root .. "/lua/?.lua;" .. repository_root .. "/tests/?.lua;" .. package.path

local checks = require("support.checks")
local json_repair = require("json_repair")

local function expect_repair(broken_text, repaired_text)
  checks.expect_equal(json_repair.repair(broken_text), repaired_text)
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

checks.check("a missing colon is added after a key", function()
  expect_repair('{ "a" 1 }', '{ "a": 1 }')
  expect_repair('{ "a" { "b": 1 } }', '{ "a": { "b": 1 } }')
end)

checks.check("doubled and leading commas are removed", function()
  expect_repair("[1,, 2]", "[1, 2]")
  expect_repair("[, 1]", "[ 1]")
  expect_repair('{ , "a": 1,, "b": 2 }', '{  "a": 1, "b": 2 }')
end)

checks.check("unquoted keys are quoted", function()
  expect_repair("{ name: 1, other_key: true }", '{ "name": 1, "other_key": true }')
  expect_repair('{ "a": 1 b: 2 }', '{ "a": 1, "b": 2 }')
end)

checks.check("single-quoted strings become double-quoted", function()
  expect_repair([[{ 'a': 'it\'s "x"' }]], [[{ "a": "it's \"x\"" }]])
end)

checks.check("curly quotes around keys and values become straight quotes", function()
  expect_repair("{ “a”: “b” }", '{ "a": "b" }')
  expect_repair('{ "said": "he said “hi”" }', '{ "said": "he said “hi”" }')
end)

checks.check("Python and JavaScript literals become JSON literals", function()
  expect_repair("[True, False, None, undefined]", "[true, false, null, null]")
end)

checks.check("a string left open at the end of its line is closed", function()
  expect_repair('{\n  "a": "hello\n  "b": 1\n}', '{\n  "a": "hello",\n  "b": 1\n}')
end)

checks.check("missing closing brackets are added at the end", function()
  expect_repair('{ "a": [1, 2', '{ "a": [1, 2]}')
  expect_repair('{\n  "a": [1\n', '{\n  "a": [1]}\n')
end)

checks.check("a closing bracket that skips an open one closes it first", function()
  expect_repair('{ "a": [1, 2 }', '{ "a": [1, 2 ]}')
end)

checks.check("extra closing brackets are removed", function()
  expect_repair('{ "a": 1 }}', '{ "a": 1 }')
  expect_repair("[1]]", "[1]")
  expect_repair('{ "a": 1 ] }', '{ "a": 1  }')
end)

checks.check("a key with no value gets null", function()
  expect_repair('{ "a": , "b": 2 }', '{ "a": null, "b": 2 }')
  expect_repair('{ "a": }', '{ "a": null}')
  expect_repair('{ "a" }', '{ "a": null }')
  expect_repair('{ "a":', '{ "a": null}')
end)

checks.check("a value missing its closing quote ends at the next comma", function()
  expect_repair('{"name": "app, "list": [1]}', '{"name": "app", "list": [1]}')
end)

checks.check("a key missing its closing quote ends at the colon", function()
  expect_repair('{"a: true, "b": null}', '{"a": true, "b": null}')
end)

checks.check("a key missing its opening quote gets one", function()
  expect_repair('{x": 1}', '{"x": 1}')
end)

checks.check("half-typed and wrongly cased literals are completed", function()
  expect_repair("[tru, fals, nul, TRUE, Null]", "[true, false, null, true, null]")
end)

checks.check("a bare word value is quoted", function()
  expect_repair('{"mode": production}', '{"mode": "production"}')
end)

checks.check("a broken number is left alone and nothing is changed", function()
  expect_repair('{"n": -1.5e "a": 1}', '{"n": -1.5e "a": 1}')
end)

checks.check("text that still does not parse after repair is left unchanged", function()
  expect_repair('{"a": 1 "nested": "x": 2}', '{"a": 1 "nested": "x": 2}')
end)

checks.finish()
