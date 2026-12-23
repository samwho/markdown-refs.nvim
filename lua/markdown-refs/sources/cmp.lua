local completion = require('markdown-refs.completion')
local context = require('markdown-refs.context')

local source = {}

function source:is_available()
  return context.current() ~= nil
end

function source:get_trigger_characters()
  return { ']', '[' }
end

function source:get_keyword_pattern()
  -- Keep spaces and punctuation in the label being matched.
  return [=[[^][]\+]=]
end

function source:get_position_encoding_kind()
  return 'utf-8'
end

function source:complete(params, callback)
  local ctx = params.context
  callback({ items = completion.items(ctx.bufnr, ctx.cursor.row - 1, ctx.cursor.col - 1) })
end

return source
