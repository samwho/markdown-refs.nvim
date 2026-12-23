local M = {}
local query
local cache
local definitions = [[
  (link_reference_definition
    (link_label) @label
    (link_destination) @destination
    (link_title)? @title)
]]

-- Keep only the latest snapshot. Never cache completion items: both engines
-- annotate them, and their replacement ranges depend on the cursor.
function M.get(buf, session)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  -- Blink can restart completion after each slash, dot or space. Typing
  -- within the same search does not change any reference definitions.
  if cache and cache.buf == buf and (cache.tick == tick or (session and cache.session == session)) then
    cache.tick = tick
    cache.session = session or cache.session
    return cache.refs
  end

  local parser = vim.treesitter.get_parser(buf, 'markdown', { error = false })
  if not parser then
    return {}
  end

  query = query or vim.treesitter.query.parse('markdown', definitions)

  local refs, seen = {}, {}
  local root = parser:parse()[1]:root()
  for _, match in query:iter_matches(root, buf) do
    local label_node = match[1][1]
    local label = vim.treesitter.get_node_text(label_node, buf):sub(2, -2)
    label = vim.trim(label):gsub('%s+', ' ')
    local key = vim.fn.tolower(label)
    if label ~= '' and not seen[key] then
      seen[key] = true
      local destination = vim.treesitter.get_node_text(match[2][1], buf)
      local title = match[3] and vim.treesitter.get_node_text(match[3][1], buf):sub(2, -2)
      table.insert(refs, {
        label = label,
        destination = destination:gsub('^<(.*)>$', '%1'),
        title = title,
        line = label_node:start() + 1,
      })
    end
  end

  cache = { buf = buf, tick = tick, session = session, refs = refs }
  return refs
end

return M
