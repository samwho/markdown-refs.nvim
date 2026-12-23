local context = require('markdown-refs.context')
local M = {}

function M.setup(opts)
  require('markdown-refs.format').setup(opts)
end

function M.in_reference()
  return context.current() ~= nil
end

-- For blink.cmp's sources.per_filetype. Select before requesting items so
-- even an empty result never falls back to unrelated sources.
function M.blink_sources()
  if M.in_reference() then
    return { 'markdown_refs' }
  end
  return { inherit_defaults = true }
end

-- Merge this into the user's Blink options before calling blink.cmp.setup.
function M.blink(filetypes)
  local per_filetype = {}
  for _, ft in ipairs(filetypes or { 'markdown' }) do
    per_filetype[ft] = M.blink_sources
  end

  -- Blink blocks space by default. Allow it only while typing a label.
  local function blocked()
    if per_filetype[vim.bo.filetype] and M.in_reference() then
      return { '\n', '\t' }
    end
    return { ' ', '\n', '\t' }
  end

  return {
    sources = {
      per_filetype = per_filetype,
      providers = { markdown_refs = { name = 'References', module = 'markdown-refs.sources.blink' } },
    },
    completion = { trigger = { show_on_blocked_trigger_characters = blocked } },
  }
end

-- nvim-cmp uses a static source list. Scope filters to this filetype's copy
-- and preserve any filters that were already configured.
function M.cmp_sources(sources)
  local result = { { name = 'markdown_refs' } }
  for _, source in ipairs(sources) do
    local filter = source.entry_filter
    local function outside(entry, ctx)
      if context.get(ctx.bufnr, ctx.cursor.row - 1, ctx.cursor.col - 1) then
        return false
      end
      return not filter or filter(entry, ctx)
    end
    table.insert(result, vim.tbl_extend('force', source, { entry_filter = outside }))
  end
  return result
end

return M
