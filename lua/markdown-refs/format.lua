local M = {}
local api = vim.api
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h:h')
local command = { 'node', vim.fs.joinpath(root, 'formatter', 'cli.mjs') }
local defaults = {
  enabled = true,
  on_change = true,
  on_save = true,
  prune_on_save = true,
  convert = true,
  deduplicate = true,
  sort = true,
  renumber = true,
}
local config = defaults
local formatted

function M.setup(opts)
  for key, value in pairs(opts or {}) do
    assert(defaults[key] ~= nil, 'markdown-refs: unknown setting ' .. key)
    vim.validate(key, value, 'boolean')
  end
  config = vim.tbl_extend('force', defaults, opts or {})
end

local function eligible(buf)
  if not config.enabled or not api.nvim_buf_is_loaded(buf) or vim.b[buf].markdown_refs_disable then
    return false
  end
  local bo = vim.bo[buf]
  return (bo.filetype == 'markdown' or bo.filetype == 'mdx')
    and bo.buftype == ''
    and bo.modifiable
    and not bo.readonly
end

local function warn(message)
  vim.notify_once('markdown-refs: ' .. message, vim.log.levels.WARN)
end

local function ready(buf)
  return buf == api.nvim_get_current_buf() and api.nvim_get_mode().mode == 'n' and vim.bo[buf].modified
end

local function run(buf, trigger)
  local async = trigger == 'change'
  if not eligible(buf) then
    return
  end
  if vim.fn.executable('node') ~= 1 then
    warn('Formatting requires Node.js 18+. Set enabled = false to use completion only.')
    return
  end

  local tick = api.nvim_buf_get_changedtick(buf)
  local opts = config
  local ft = vim.bo[buf].filetype
  -- An idle-time rewrite often finishes just before :write. Reuse that
  -- result only for the exact snapshot, and never skip pending pruning.
  if
    trigger == 'save'
    and formatted
    and formatted.buf == buf
    and formatted.tick == tick
    and formatted.ft == ft
    and formatted.opts == opts
  then
    return
  end

  local input = {
    source = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '\n'),
    filetype = ft,
    options = vim.tbl_extend('force', opts, { prune = trigger == 'save' and opts.prune_on_save }),
  }

  local function finish(result)
    if not eligible(buf) or opts ~= config or ft ~= vim.bo[buf].filetype then
      return
    end
    if tick ~= api.nvim_buf_get_changedtick(buf) or (async and not ready(buf)) then
      return
    end
    if result.code ~= 0 then
      -- Incomplete MDX is normal during editing. Only report errors when
      -- saving or explicitly requesting a rewrite.
      if not async then
        local message = vim.trim(result.stderr or '')
        warn(message ~= '' and message or 'Formatter timed out')
      end
      return
    end
    local response = vim.json.decode(result.stdout)
    if #response.edits > 0 then
      -- Both idle renumbering and save-time pruning belong to the user's
      -- edit. Never join a manual command, a clean write, or an undone branch.
      if trigger ~= 'manual' and buf == api.nvim_get_current_buf() and vim.bo[buf].modified then
        local undo = vim.fn.undotree()
        if undo.seq_cur > 0 and undo.seq_cur == undo.seq_last then
          vim.cmd.undojoin()
        end
      end
      vim.lsp.util.apply_text_edits(response.edits, buf, 'utf-16')
    end
    local new_tick = api.nvim_buf_get_changedtick(buf)
    vim.b[buf].markdown_refs_tick = new_tick
    if not opts.prune_on_save or not response.hasUnused then
      formatted = { buf = buf, tick = new_tick, ft = ft, opts = opts }
    end
  end

  local args = { stdin = vim.json.encode(input), timeout = 3000 }
  if async then
    vim.system(command, args, vim.schedule_wrap(finish))
  else
    finish(vim.system(command, args):wait())
  end
end

-- InsertLeave and TextChanged can report the same change. Never rewrite
-- an in-progress insert or reapply a rewrite the user just undid.
local pending = {}
local function changed(event)
  local buf = event.buf
  if not config.on_change or not eligible(buf) or not vim.bo[buf].modified then
    return
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local undo = vim.fn.undotree()
  if pending[buf] == tick or vim.b[buf].markdown_refs_tick == tick or undo.seq_cur < undo.seq_last then
    return
  end
  pending[buf] = tick
  vim.defer_fn(function()
    if pending[buf] ~= tick then
      return
    end
    pending[buf] = nil
    if config.on_change and ready(buf) and tick == api.nvim_buf_get_changedtick(buf) then
      run(buf, 'change')
    end
  end, 200)
end

function M.start()
  local group = api.nvim_create_augroup('markdown-refs', { clear = true })
  api.nvim_create_autocmd({ 'TextChanged', 'InsertLeave' }, { group = group, callback = changed })
  api.nvim_create_autocmd('BufWritePre', {
    group = group,
    callback = function(event)
      if config.on_save then
        run(event.buf, 'save')
      end
    end,
  })
  api.nvim_create_user_command('MarkdownRefs', function()
    run(api.nvim_get_current_buf(), 'manual')
  end, { desc = 'Convert Markdown links and organize reference definitions' })
end

return M
