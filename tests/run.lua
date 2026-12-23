-- Run from the repository root: nvim --clean --headless -l tests/run.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())

local api = vim.api
local plugin = require('markdown-refs')
local references = require('markdown-refs.references')
local context = require('markdown-refs.context')
local completion = require('markdown-refs.completion')
local blink = require('markdown-refs.sources.blink').new()
local cmp = require('markdown-refs.sources.cmp')
local checks = 0

local function eq(expected, actual, description)
  if not vim.deep_equal(expected, actual) then
    error(('%s: expected %s, got %s'):format(description, vim.inspect(expected), vim.inspect(actual)), 2)
  end
  checks = checks + 1
end

local buf = api.nvim_get_current_buf()
vim.bo.filetype = 'markdown'
local function lines(text)
  api.nvim_buf_set_lines(buf, 0, -1, false, text)
end

lines({
  '[One]: <a b> "A title"',
  '[ONE]: ignored',
  '[multi   Word]:',
  '  ../other.md',
  "  'Another title'",
  '[multi Word]: ignored',
  '[Über]: #intro',
  '[ÜBER]: ignored',
  '[a\\]b]: https://example.com',
  '',
  '> [quote]: url',
  '',
  '[wrapped',
  'label]: destination',
  '',
  '    [indented]: code',
  '',
  '```markdown',
  '[fenced]: example',
  '```',
  '',
  '[not a definition](link)',
})
local defs = references.get(buf)
eq({
  { label = 'One', destination = 'a b', title = 'A title', line = 1 },
  { label = 'multi Word', destination = '../other.md', title = 'Another title', line = 3 },
  { label = 'Über', destination = '#intro', line = 7 },
  { label = 'a\\]b', destination = 'https://example.com', line = 9 },
  { label = 'quote', destination = 'url', line = 11 },
  { label = 'wrapped label', destination = 'destination', line = 13 },
}, defs, 'read definitions in order, ignoring code and duplicates')
eq(true, defs == references.get(buf), 'cache repeated requests')
api.nvim_buf_set_lines(buf, 0, 1, false, { '[one]: new' })
eq('new', references.get(buf)[1].destination, 'unsaved edit')
api.nvim_buf_set_lines(buf, 0, 1, false, {})
eq('ignored', references.get(buf)[1].destination, 'deleting first definition exposes second')
lines({})
eq({}, references.get(buf), 'empty buffer')

-- | marks the insert cursor. All offsets are UTF-8 bytes.
local function at(text)
  local offset = assert(text:find('|', 1, true)) - 1
  local line = text:gsub('|', '')
  lines({ '[above]: one', '', line, '', '[below]: two "Preview"' })
  return offset, line
end

for _, text in ipairs({
  '[|',
  '[[|',
  '[link](|',
  '[link]|(url)',
  '[link]|[ref]',
  '[link] |',
  '[link].|',
  '[link]/|',
  '[link]:|',
  '[link][]|',
  '![link][]|',
  '![link][done]|',
  '[link][done]a|',
  'not a link]|',
  '\\[escaped]|',
  '[escaped\\]|',
  '`[code]|`',
  '    [code]|',
  '- [ ]|',
  '1. [x]|',
  '[^note]|',
  '[[wiki]|',
  '[[wiki]]|',
  '[link] [|',
  '[link][done]|',
  '[link][done][|',
  'stray ][|',
  '[link][unescaped [|',
  '\\[escaped][|',
  '[escaped\\][|',
  '`[code][|`',
  '    [code][|',
  '[label]: <[link][|>',
  'Example ``[code][|``',
  '[link](foo "a [title][|")',
}) do
  local col = at(text)
  eq(nil, context.get(buf, 2, col), text)
end

for _, fence in ipairs({ '~~~', '```', '```markdown' }) do
  lines({ fence, '[link][', fence:sub(1, 3) })
  eq(nil, context.get(buf, 1, 7), 'ignore ' .. fence)
end

for _, pair in ipairs({
  { '[link]|', '[link][below]' },
  { '![alt]|', '![alt][below]' },
  { '😄 [日本語]| and [next]', '😄 [日本語][below] and [next]' },
  { '[**link**]be|', '[**link**][below]' },
  { '[link]1|', '[link][below]' },
  { '[link]| with a later ]', '[link][below] with a later ]' },
  { '[link][|', '[link][below]' },
  { '[**formatted**][be|', '[**formatted**][below]' },
  { '![alt][|]', '![alt][below]' },
  { '[link][b|efore] after', '[link][below] after' },
  { '[link][| and [another](link)', '[link][below] and [another](link)' },
  { '[link][some ref|]', '[link][below]' },
  { '[link][a\\]b|]', '[link][below]' },
  { '[one][above] [two][|', '[one][above] [two][below]' },
  { '[link\\]][|', '[link\\]][below]' },
  { '[][|', '[][below]' },
  { '[nested [link]][|', '[nested [link]][below]' },
  { '😄 [日本語][別|]!', '😄 [日本語][below]!' },
  { '[text `]`][|', '[text `]`][below]' },
}) do
  local col, line = at(pair[1])
  local items = completion.items(buf, 2, col)
  eq(2, #items, pair[1])
  local edit = items[2].textEdit
  local result = line:sub(1, edit.range.start.character)
    .. edit.newText
    .. line:sub(edit.range['end'].character + 1)
  eq(pair[2], result, pair[1])
  eq('two', items[2].labelDetails.description, 'menu preview')
  eq('Preview\n\ntwo', items[2].documentation, 'documentation')
end

-- Insert and backspace inside a label, then change the surrounding syntax.
local col = at('[link][|')
eq(7, context.get(buf, 2, col).start_col, 'open')
api.nvim_buf_set_text(buf, 2, col, 2, col, { 'b' })
eq(8, context.get(buf, 2, col + 1).end_col, 'typed')
api.nvim_buf_set_text(buf, 2, col, 2, col + 1, {})
eq(7, context.get(buf, 2, col).end_col, 'backspace')
api.nvim_buf_set_lines(buf, 1, 2, false, { '```' })
eq(nil, context.get(buf, 2, col), 'opener moved into a code block')

-- Check both source contracts without requiring a completion engine.
col = at('[link][b|]')
api.nvim_win_set_cursor(0, { 3, col })
eq({ 'markdown_refs' }, plugin.blink_sources(), 'only references')
local blink_response, cmp_response
blink:get_completions({ bufnr = buf, cursor = { 3, col }, bounds = { start_col = 8 } }, function(response)
  blink_response = response
end)
local ctx = { bufnr = buf, cursor = { row = 3, col = col + 1 } }
cmp:complete({ context = ctx }, function(response)
  cmp_response = response
end)
eq(2, #blink_response.items, 'return both items before keyword filtering')
eq(blink_response.items, cmp_response.items, 'engines agree on byte offsets')
eq('utf-8', cmp:get_position_encoding_kind(), 'cmp encoding')
local function keep(entry)
  return entry.keep
end
local original = { { name = 'other', entry_filter = keep } }
local sources = plugin.cmp_sources(original)
eq(false, sources[2].entry_filter({ keep = true }, ctx), 'hide other sources')
eq(true, original[1].entry_filter({ keep = true }, ctx), 'do not mutate user configuration')
api.nvim_win_set_cursor(0, { 3, 2 })
ctx.cursor.col = 3
eq({ inherit_defaults = true }, plugin.blink_sources(), 'restore defaults')
eq(true, sources[2].entry_filter({ keep = true }, ctx), 'other sources restored')
eq(false, sources[2].entry_filter({ keep = false }, ctx), 'preserve user filter')

lines({ '[link][two w', '', '[no match]: a', '[two words]: b' })
local items = completion.items(buf, 0, 12, 11)
eq(1, #items, 'retain previous word when Blink starts a new keyword')
eq('two words]', items[1].textEdit.newText, 'multi-word completion')

-- When Blink restarts its keyword after a slash, narrow the list using
-- the preceding URL fragment without losing the replacement range.
local url = 'https://github.com/laravel/framework'
for _, opener in ipairs({ '[link]', '[link][' }) do
  local prefix = opener .. 'gthb.com/'
  local line = prefix .. 'lar'
  lines({ line, '', '[4]: ' .. url, '[5]: https://example.com/laravel' })
  local matches = completion.items(buf, 0, #line, #prefix)
  eq(1, #matches, 'match previous URL fragment')
  local item = matches[1]
  eq('4', item.label, 'show only the reference label')
  eq('4 ' .. url, item.filterText, 'search label and destination')
  local edit = item.textEdit
  eq('[link][4]', line:sub(1, edit.range.start.character) .. edit.newText, 'insert only the label')
  eq(#line, edit.range['end'].character, 'replace the entire search')
end

lines({ '[link][' })
eq({}, completion.items(buf, 0, 7), 'no definitions')
local opts = plugin.blink({ 'markdown', 'mdx' })
local blocked = opts.completion.trigger.show_on_blocked_trigger_characters
eq(nil, opts.sources.per_filetype.lua, 'unrelated filetype')
lines({ '[link][]' })
api.nvim_win_set_cursor(0, { 1, 7 })
eq({ 'markdown_refs' }, opts.sources.per_filetype.markdown(), 'no fallback for empty results')
eq(false, vim.tbl_contains(blocked(), ' '), 'allow spaces in a label')
vim.bo.filetype = 'mdx'
eq({ 'markdown_refs' }, opts.sources.per_filetype.mdx(), 'optional MDX')
api.nvim_win_set_cursor(0, { 1, 1 })
eq(true, vim.tbl_contains(blocked(), ' '), 'block spaces in prose')

print(('markdown-refs: %d checks passed'):format(checks))
