local context = require('markdown-refs.context')
local references = require('markdown-refs.references')

local M = {}

function M.items(buf, row, col, keyword_start)
  local ctx = context.get(buf, row, col)
  if not ctx then
    return {}
  end

  local items = {}
  for _, ref in ipairs(references.get(buf)) do
    table.insert(items, {
      label = ref.label,
      filterText = ref.label .. ' ' .. ref.destination,
      kind = vim.lsp.protocol.CompletionItemKind.Reference,
      labelDetails = { description = ref.destination },
      documentation = ref.title and (ref.title .. '\n\n' .. ref.destination) or ref.destination,
      textEdit = {
        newText = (ctx.add_opener and '[' or '') .. ref.label .. ']',
        range = {
          start = { line = row, character = ctx.start_col },
          ['end'] = { line = row, character = ctx.end_col },
        },
      },
    })
  end

  -- Blink only matches the current keyword. Keep the portion before a
  -- space or punctuation in the search when a new keyword starts.
  if keyword_start and keyword_start > ctx.start_col then
    local prefix = vim.trim(ctx.line:sub(ctx.start_col + 1, keyword_start))
    if prefix ~= '' then
      return vim.fn.matchfuzzy(items, prefix, { key = 'filterText' })
    end
  end

  return items
end

return M
