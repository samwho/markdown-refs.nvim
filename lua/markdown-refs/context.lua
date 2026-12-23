local M = {}
local last
local watching = {}

-- A single changedtick can also be a multi-line paste or a whole-buffer
-- replacement. Only carry a completion session across edits to its own line.
local function watch(buf)
  if watching[buf] then
    return
  end
  local function reset()
    if last and last.buf == buf then
      last = nil
    end
  end
  watching[buf] = vim.api.nvim_buf_attach(buf, false, {
    on_lines = function(_, _, _, first, old_end, new_end)
      if last and (first ~= last.row or old_end ~= first + 1 or new_end ~= old_end) then
        reset()
      end
    end,
    on_reload = reset,
    on_detach = function()
      watching[buf] = nil
      reset()
    end,
  })
end

-- Both [text] and unfinished [text][ usually parse as a shortcut_link.
-- A closing bracket (e.g. from autopairs) changes the node.
local link_nodes = {
  shortcut_link = true,
  image = true,
  collapsed_reference_link = true,
  full_reference_link = true,
}

local function is_link(buf, row, closing, masked)
  local parser = vim.treesitter.get_parser(buf, 'markdown', { error = false })
  if not parser then
    return
  end
  parser:parse({ row, row + 1 })
  local inline = parser:children().markdown_inline
  if not inline then
    return
  end

  -- Inspect the ] of the link text, not the (possibly missing) label.
  -- Requiring a Markdown inline region also excludes code blocks.
  local node = inline:named_node_for_range({ row, closing - 1, row, closing })
  if not node then
    return
  end
  -- Empty and nested link text may have no shortcut_link node.
  return link_nodes[node:type()] or (node:type() == 'inline' and masked:sub(1, closing):find('%b[]$'))
end

-- Rechecking injections can be expensive on long documents. A single
-- plain-text edit confined to the active label cannot change its opener.
local function editing_label(buf, tick, row, col, line, start)
  if not last or not last.result or last.buf ~= buf or last.row ~= row or tick ~= last.tick + 1 then
    return false
  end
  local prev = last.result
  return prev.start_col == start
    and line ~= prev.line
    and line:sub(1, start) == prev.line:sub(1, start)
    and line:sub(col + 1) == prev.line:sub(last.col + 1)
    and not line:sub(start + 1, col):find('[`\\]')
    and not prev.line:sub(start + 1, last.col):find('[`\\]')
end

local function find(buf, tick, row, col)
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or not line:find(']', 1, true) then
    return
  end

  -- Mask escapes in pairs to preserve byte offsets and backslash parity.
  local masked = line:gsub('\\.', '  ')
  local before = masked:sub(1, col)
  local closing = before:match('()%]%[[^%[%]]*$')
  local add_opener = not closing
  if add_opener then
    -- Allow URL punctuation once a search has started, but don't treat
    -- punctuation immediately after a link as part of a search.
    closing = before:match('()%]$') or before:match('()%][%w_%-][%w_%-./:#+]*$')
    if not closing or masked:sub(closing + 1, closing + 1):find('[%[(:]') then
      return
    end
    local text = before:sub(1, closing)
    if text:match('%]%[%]$') or text:match('%[%^[^%[]*%]$') or text:match('%[%[[^%[]*%]$') then
      return
    end
    if text:match('^%s*[-+*]%s+%[[ xX]%]$') or text:match('^%s*%d+[.)]%s+%[[ xX]%]$') then
      return
    end
  end

  local start = add_opener and closing or closing + 1
  local session
  if editing_label(buf, tick, row, col, line, start) then
    session = last.result.session
  elseif is_link(buf, row, closing, masked) then
    watch(buf)
    session = {}
  else
    return
  end
  if add_opener then
    return { start_col = start, end_col = col, line = line, add_opener = true, session = session }
  end

  -- Replace the whole existing label, including its ], so the cursor lands
  -- after the link. Never cross another opening bracket to find a closer.
  local close = masked:find('[%[%]]', col + 1)
  local finish = close and masked:sub(close, close) == ']' and close or col
  return { start_col = start, end_col = finish, line = line, session = session }
end

-- Blink checks sources several times per keystroke; cmp filters per entry.
-- Rows and byte columns are zero-based and the end column is exclusive.
function M.get(buf, row, col)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  if last and last.buf == buf and last.tick == tick and last.row == row and last.col == col then
    return last.result
  end

  local result = find(buf, tick, row, col)
  last = { buf = buf, tick = tick, row = row, col = col, result = result }
  return result
end

function M.current()
  local cursor = vim.api.nvim_win_get_cursor(0)
  return M.get(vim.api.nvim_get_current_buf(), cursor[1] - 1, cursor[2])
end

return M
