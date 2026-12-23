local completion = require('markdown-refs.completion')

local source = {}

function source.new()
  return setmetatable({}, { __index = source })
end

function source:get_trigger_characters()
  return { ']', '[', ' ', '.', '/', ':', '#', '+' }
end

function source:get_completions(ctx, callback)
  callback({
    items = completion.items(ctx.bufnr, ctx.cursor[1] - 1, ctx.cursor[2], ctx.bounds.start_col - 1),
    is_incomplete_forward = false,
    is_incomplete_backward = false,
  })
end

return source
