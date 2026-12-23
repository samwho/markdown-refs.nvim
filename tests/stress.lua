-- Run from the repository root: nvim --clean --headless -l tests/stress.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local api = vim.api
local buf = api.nvim_get_current_buf()
local completion = require('markdown-refs.completion')
local references = require('markdown-refs.references')

local function timed(label, fn)
  local start = vim.uv.hrtime()
  fn()
  print(('markdown-refs: %s: %.1f ms'):format(label, (vim.uv.hrtime() - start) / 1e6))
end

local n = 5000
local search = '[search]'
local lines = { search, '' }
for i = 1, n do
  table.insert(lines, ('See [post %d][%d].'):format(i, i))
  table.insert(lines, '')
end
for i = 1, n - 1 do
  table.insert(lines, ('[%d]: https://example.org/post/%d'):format(i, i))
end
table.insert(lines, ('[%d]: https://github.com/example/docs'):format(n))
vim.bo.filetype = 'markdown'
api.nvim_buf_set_lines(buf, 0, -1, false, lines)
timed('5,000 definitions, first completion', function()
  local items = completion.items(buf, 0, #search)
  assert(#items == n and items[n].label == tostring(n))
  items[n].label = 'engine annotation'
end)

local snapshot = references.get(buf)
timed('5,000 definitions, three URL filter restarts', function()
  for _, part in ipairs({ 'gthb', '.com', '/' }) do
    api.nvim_buf_set_text(buf, 0, #search, 0, #search, { part })
    search = search .. part
    local items = completion.items(buf, 0, #search, #search)
    assert(#items == 1 and items[1].label == tostring(n))
    assert(items[1].textEdit.range['end'].character == #search)
    assert(references.get(buf) == snapshot, 'reparsed definitions during a search')
  end
end)

-- A single changedtick is not proof of a single-line edit.
api.nvim_buf_set_lines(buf, 0, -1, false, { search .. 'd', '', '[new]: https://github.com/docs' })
local fresh = completion.items(buf, 0, #search + 1, #search)
assert(#fresh == 1 and fresh[1].label == 'new', 'stale results after a multi-line replacement')

-- Exercise the real Node process, UTF-16 edit ranges, and the save hook.
local path = vim.fn.tempname() .. '.md'
local function writes()
  vim.cmd.edit({ args = { path }, bang = true })
  require('markdown-refs.format').start()
  require('markdown-refs').setup({ on_change = false })
  local input, expected = {}, {}
  for i = 1, 2000 do
    input[i] = ('🚲 [route](/%d) and [again](/%d).'):format(i, i)
    expected[i] = ('🚲 [route][%d] and [again][%d].'):format(i, i)
  end
  table.insert(expected, '')
  for i = 1, 2000 do
    table.insert(expected, ('[%d]: /%d'):format(i, i))
  end

  local calls = 0
  local system = vim.system
  vim.system = function(...)
    calls = calls + 1
    return system(...)
  end
  api.nvim_buf_set_lines(0, 0, -1, false, input)
  timed('4,000 inline links, format and apply edits', vim.cmd.MarkdownRefs)
  assert(vim.deep_equal(expected, api.nvim_buf_get_lines(0, 0, -1, false)))
  timed('save after formatting', function()
    vim.cmd('silent write')
  end)
  assert(calls == 1, 'reformatted an unchanged buffer with no unused definitions')
  assert(vim.deep_equal(expected, vim.fn.readfile(path)))

  api.nvim_buf_set_lines(0, -1, -1, false, { '[spare]: /draft' })
  vim.cmd.MarkdownRefs()
  assert(api.nvim_buf_line_count(0) == #expected + 1, 'pruned before save')
  timed('save with pending pruning', function()
    vim.cmd('silent write')
  end)
  vim.system = system
  assert(vim.deep_equal(expected, vim.fn.readfile(path)), 'save skipped pending pruning')
end
local ok, err = pcall(writes)
vim.fn.delete(path)
assert(ok, err)
