-- Drive a real insert-mode session. Pass the path to either completion engine.
local path = assert(arg[1], 'expected a path to blink.cmp or nvim-cmp')
local nvim = vim.fn.jobstart({ vim.v.progpath, '--clean', '--headless', '--embed', '-n' }, { rpc = true })
local function lua(code, ...)
  return vim.rpcrequest(nvim, 'nvim_exec_lua', code, { ... })
end

local function input(keys, condition)
  vim.rpcrequest(nvim, 'nvim_input', keys)
  local ok = vim.wait(2000, function()
    return lua('return ' .. condition)
  end, 10)
  if not ok then
    local state = lua([[
      return vim.inspect({ vim.api.nvim_get_current_line(), labels(), vim.fn.execute('messages') })
    ]])
    error(('after %s, expected %s; got %s'):format(keys, condition, state))
  end
end

local setup = [[
  local root, path = ...
  vim.opt.runtimepath:prepend(root)
  vim.opt.runtimepath:prepend(path)
  local refs = require('markdown-refs')
  local has_blink, blink = pcall(require, 'blink.cmp')
  if has_blink then
    local opts = refs.blink()
    opts.keymap = { preset = 'enter' }
    opts.fuzzy = { implementation = 'lua' }
    opts.sources.default = { 'buffer' }
    blink.setup(opts)
    function labels()
      if not blink.is_visible() then return {} end
      return vim.tbl_map(function(item) return item.label end, blink.get_items())
    end
  else
    vim.cmd('runtime plugin/cmp.lua')
    local cmp = require('cmp')
    cmp.register_source('markdown_refs', require('markdown-refs.sources.cmp'))
    cmp.register_source('other', {
      get_trigger_characters = function() return { ']', '[' } end,
      complete = function(_, _, cb) cb({ { label = 'queueing' } }) end,
    })
    cmp.setup({
      mapping = { ['<CR>'] = cmp.mapping.confirm({ select = true }) },
      sources = { { name = 'other' } },
    })
    cmp.setup.filetype('markdown', { sources = refs.cmp_sources(cmp.get_config().sources) })
    function labels()
      if not cmp.visible() then return {} end
      return vim.tbl_map(function(e) return e.completion_item.label end, cmp.get_entries())
    end
  end

  vim.bo.filetype = 'markdown'
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {
    'See [worker', '', 'queueing', '', '[queue workers]: /workers', '[queues]: /queues', '[docs]: /manual',
    '[4]: https://github.com/laravel/framework',
  })
]]
lua(setup, vim.fn.getcwd(), path)

input('A', "vim.fn.mode() == 'i'")
input('s', "vim.api.nvim_get_current_line() == 'See [workers'")
input(']', "#labels() == 4 and not vim.tbl_contains(labels(), 'queueing')")
input('d', "#labels() == 1 and labels()[1] == 'docs'")
input('<CR>', "vim.api.nvim_get_current_line() == 'See [workers][docs]'")
input(' [worker', "vim.api.nvim_get_current_line():sub(-7) == '[worker'")
input('s', "vim.api.nvim_get_current_line():sub(-8) == '[workers'")
input(']', '#labels() == 4')
input('[', "#labels() == 4 and not vim.tbl_contains(labels(), 'queueing')")
input('q', '#labels() == 2')
input('ueue', "vim.api.nvim_get_current_line() == 'See [workers][docs] [workers][queue'")
input(' ', "vim.tbl_contains(labels(), 'queue workers')")
input('w', "#labels() == 1 and labels()[1] == 'queue workers'")
input('<CR>', "vim.api.nvim_get_current_line() == 'See [workers][docs] [workers][queue workers]'")
input(' [sourc', "vim.api.nvim_get_current_line():sub(-6) == '[sourc'")
input('e', "vim.api.nvim_get_current_line():sub(-7) == '[source'")
input(']', '#labels() == 4')
-- Match GitHub/Laravel/framework by URL alone. The query must not be inserted.
input('g', "#labels() == 1 and labels()[1] == '4'")
input('l', "vim.api.nvim_get_current_line():sub(-2) == 'gl' and labels()[1] == '4'")
input('f', "vim.api.nvim_get_current_line():sub(-3) == 'glf' and labels()[1] == '4'")
input('<CR>', "vim.api.nvim_get_current_line():sub(-11) == '[source][4]'")
input(' ', "vim.api.nvim_get_current_line():sub(-1) == ' '")
input('q', "vim.api.nvim_get_current_line():sub(-1) == 'q'")
input('u', "vim.tbl_contains(labels(), 'queueing')")
vim.fn.jobstop(nvim)
print('markdown-refs: completion integration passed')
