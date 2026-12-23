local context = require('markdown-refs.context')
local references = require('markdown-refs.references')

local M = {}

function M.items(buf, row, col, keyword_start)
  local ctx = context.get(buf, row, col)
  if not ctx then
    return {}
  end

  local refs = references.get(buf, ctx.session)
  -- Blink only matches the current keyword. Filter on the earlier part
  -- first, before allocating LSP items or copying them through Vimscript.
  if keyword_start and keyword_start > ctx.start_col then
    local prefix = vim.trim(ctx.line:sub(ctx.start_col + 1, keyword_start))
    if prefix ~= '' then
      local keys = {}
      for i, ref in ipairs(refs) do
        keys[i] = { index = i, text = ref.label .. ' ' .. ref.destination }
      end
      local matches = vim.fn.matchfuzzy(keys, prefix, { key = 'text' })
      for i, match in ipairs(matches) do
        matches[i] = refs[match.index]
      end
      refs = matches
    end
  end

  local items = {}
  for _, ref in ipairs(refs) do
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

  return items
end

return M
