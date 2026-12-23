-- Exercise the plugin as installed, including real mode transitions and disk writes.
local path = vim.fn.tempname() .. '.md'
local nvim = vim.fn.jobstart({
  vim.v.progpath,
  '--clean',
  '--headless',
  '--embed',
  '-n',
  '--cmd',
  'set runtimepath^=' .. vim.fn.fnameescape(vim.fn.getcwd()),
}, { rpc = true })

local function lua(script, ...)
  return vim.rpcrequest(nvim, 'nvim_exec_lua', script, { ... })
end

local function input(keys)
  vim.rpcrequest(nvim, 'nvim_input', keys)
end

local function current()
  return lua('return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\\n")')
end

local function expect(text)
  if not vim.wait(3000, function()
    return current() == text
  end, 20) then
    error(('expected %q, got %q: %s'):format(text, current(), lua("return vim.fn.execute('messages')")))
  end
end

local function run()
  local before = '😄 [a][1] [c][2]\n\n[1]: a\n[2]: c'
  vim.fn.writefile(vim.split(before, '\n'), path)
  local setup = [[
    vim.cmd.edit(vim.fn.fnameescape(...))
    assert(vim.fn.exists(':MarkdownRefs') == 2)
    vim.fn.setreg('a', '[b](b) ')
    vim.api.nvim_win_set_cursor(0, {1, #'😄 [a][1] '})
  ]]
  lua(setup, path)

  input('"aP')
  local pasted = '😄 [a][1] [b](b) [c][2]\n\n[1]: a\n[2]: c'
  local after = '😄 [a][1] [b][2] [c][3]\n\n[1]: a\n[2]: b\n[3]: c'
  expect(after)
  input('u')
  expect(pasted)
  vim.wait(450)
  assert(current() == pasted, 'automatic formatting fought undo')
  input('<C-r>')
  expect(after)
  assert(table.concat(vim.fn.readfile(path), '\n') == before, 'the plugin must not save the file')

  input('A [again](b)')
  vim.wait(450)
  assert(current():find('[again](b)', 1, true), 'rewrote during insert')
  input('<Esc>')
  expect('😄 [a][1] [b][2] [c][3] [again][2]\n\n[1]: a\n[2]: b\n[3]: c')

  -- Delete the last use of the middle number. Keep it for completion
  -- while editing, then drop it from both the buffer and file on write.
  lua("vim.api.nvim_buf_set_lines(0, 0, 1, false, { '😄 [a][1] [c][3]' })")
  local draft = before .. '\n[3]: b'
  expect(draft)
  lua('vim.cmd.MarkdownRefs()')
  assert(current() == draft)
  lua('vim.cmd.write()')
  expect(before)
  assert(table.concat(vim.fn.readfile(path), '\n') == before)

  lua([[
    require('markdown-refs').setup({ prune_on_save = false })
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Draft', '', '[future]: x' })
    vim.cmd.write()
  ]])
  assert(current() == 'Draft\n\n[future]: x')
  lua([[
    require('markdown-refs').setup({ on_change = false })
    vim.cmd.write()
  ]])
  assert(current() == 'Draft' and #vim.fn.readfile(path) == 1)

  lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '🚀 [π](x) [世界](y)' })
  ]])
  vim.wait(450)
  assert(current() == '🚀 [π](x) [世界](y)')
  lua('vim.cmd.write()')
  local saved = '🚀 [π][1] [世界][2]\n\n[1]: x\n[2]: y'
  expect(saved)
  assert(table.concat(vim.fn.readfile(path), '\n') == saved)
  local tick = lua('return vim.b.changedtick')
  lua('vim.cmd.MarkdownRefs()')
  assert(tick == lua('return vim.b.changedtick'), 'no-op changed buffer')

  lua([[
    require('markdown-refs').setup({ on_change = false, on_save = false })
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[new](z)' })
    vim.cmd.write()
  ]])
  assert(current() == '[new](z)' and vim.fn.readfile(path)[1] == '[new](z)')
  lua('vim.cmd.MarkdownRefs()')
  expect('[new][1]\n\n[1]: z')

  lua([[
    local refs = require('markdown-refs')
    local function check(ft, opts, disabled)
      refs.setup(opts)
      vim.b.markdown_refs_disable = disabled
      vim.bo.filetype = ft
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[x](foo)' })
      vim.cmd.MarkdownRefs()
      assert(vim.api.nvim_get_current_line() == '[x](foo)', ft)
    end
    check('text', {})
    check('markdown', { enabled = false })
    check('markdown', {}, true)
    check('markdown', { convert = false })

    refs.setup({on_change = false})
    vim.bo.filetype = 'mdx'
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '<X text="[a](b)" />', '', '[x](url)' })
    vim.cmd.MarkdownRefs()
  ]])
  expect('<X text="[a](b)" />\n\n[x][1]\n\n[1]: url')

  -- A successful format is only good for that filetype and configuration.
  lua([[
    local refs = require('markdown-refs')
    refs.setup({on_change = false, convert = false})
    vim.bo.filetype = 'markdown'
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[doc](docs.md)' })
    vim.cmd.MarkdownRefs()
    refs.setup({on_change = false})
    vim.cmd.write()
  ]])
  expect('[doc][1]\n\n[1]: docs.md')
  lua([[
    vim.bo.filetype = 'mdx'
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '{"[doc](docs.md)"}' })
    vim.cmd.MarkdownRefs()
    vim.bo.filetype = 'markdown'
    vim.cmd.write()
  ]])
  expect('{"[doc][1]"}\n\n[1]: docs.md')

  -- Hold an asynchronous response until a newer edit and a save have landed.
  lua([[
    require('markdown-refs').setup()
    vim.bo.filetype = 'markdown'
    local system = vim.system
    vim.system = function(cmd, opts, callback)
      if not callback then return system(cmd, opts) end
      held = callback
      return {}
    end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[old](old)' })
  ]])
  local pending = vim.wait(1500, function()
    return lua('return held ~= nil')
  end, 20)
  assert(pending, 'no async request')
  lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[new](new)' })
    vim.cmd.write()
    held({code = 0, stdout = vim.json.encode({edits = {{
      range = {start = {line=0,character=0}, ['end'] = {line=0,character=1}},
      newText = 'STALE',
    }}})})
  ]])
  vim.wait(100)
  assert(current() == '[new][1]\n\n[1]: new')
end

local ok, err = pcall(run)
vim.fn.jobstop(nvim)
vim.fn.delete(path)
assert(ok, err)
print('markdown-refs: editing, undo, save, commands and stale-response tests passed')
