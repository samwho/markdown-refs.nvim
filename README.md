# markdown-refs.nvim

Type the `]` in `[link text]` to complete a Markdown reference from
the current buffer. Works with **blink.cmp** and **nvim-cmp**.

![Closing the link text opens the reference menu. Typing qu narrows it to queues, and accepting inserts both brackets.](doc/demo.gif)

- Fuzzy-search labels and URLs. For `[4]: https://github.com/laravel/framework`,
  type `github` or `framework` and accept to insert `[4]`.
- Shows labels and destinations, including unsaved definitions below the cursor.
- Uses your existing completion menu, matching and keybindings. Inside a
  reference, other sources stay hidden even when nothing matches.
- Handles image references, spaces in labels and existing closing brackets.
- Ignores code blocks and inline code. No language server, disk scan or network access.

## Requirements

Neovim 0.11+ with the `markdown` and `markdown_inline` Tree-sitter parsers
(included in official Neovim builds). Choose **one** completion engine below.

## blink.cmp 1.x

With [lazy.nvim](https://github.com/folke/lazy.nvim), add this to your Blink spec:

```lua
{
  'saghen/blink.cmp',
  version = '1.*',
  dependencies = { 'samwho/markdown-refs.nvim' },
  opts = function(_, opts)
    return vim.tbl_deep_extend('force', opts, require('markdown-refs').blink())
  end,
}
```

With `vim.pack` (Neovim 0.12+), load the plugin before calling Blink's
`setup`. Merge the options into your existing setup rather than calling it twice.

```lua
vim.pack.add({
  { src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1.*') },
  'https://github.com/samwho/markdown-refs.nvim',
})

local opts = {} -- your Blink options
local refs = require('markdown-refs').blink()
require('blink.cmp').setup(vim.tbl_deep_extend('force', opts, refs))
```

Pass `{ 'markdown', 'mdx' }` to `blink()` to enable both filetypes. Only
enable it for buffers that use the Markdown parser.

The helper sets `sources.providers.markdown_refs`, the selected
`sources.per_filetype` entries and `completion.trigger.show_on_blocked_trigger_characters`.
It keeps Blink's default blocklist except for spaces inside a label. If you
already customize these options, see `:help markdown-refs-blink`.

## nvim-cmp

Install `samwho/markdown-refs.nvim` alongside `hrsh7th/nvim-cmp`. After your
usual `cmp.setup(...)`:

```lua
local cmp = require('cmp')
cmp.register_source('markdown_refs', require('markdown-refs.sources.cmp'))
cmp.setup.filetype('markdown', {
  sources = require('markdown-refs').cmp_sources(cmp.get_config().sources),
})
```

For MDX too, replace `'markdown'` with `{ 'markdown', 'mdx' }`. If you already
have Markdown-specific sources, pass that list to `cmp_sources` instead.

Matching follows your completion engine's settings. To let nvim-cmp match
`gthb` against `github.com` or search across punctuation, optionally add
`matching = { disallow_partial_fuzzy_matching = false, disallow_symbol_nonprefix_matching = false }`
to the filetype options above. This affects all Markdown sources.

## Try it

Open [the example](tests/fixtures/example.md) and type `]` after `[queue workers`.
Type `qu` and accept `queues` with your usual completion key. The result is
`[queue workers][queues]`. You can also type the second `[` yourself and keep
filtering. Typing `(` instead dismisses the menu for an inline link.

Definitions must be recognized as Markdown definitions, not part of a
paragraph. Leave a blank line before a block of definitions. Matching duplicate
labels ignores case and repeated whitespace; the first definition wins.
The label you're completing must be on one line.

## Tests

Run from the repository root. The first command needs only Neovim. The
integration tests start a clean child Neovim with a local checkout of the
specified completion engine.

```sh
nvim --clean --headless -l tests/run.lua
nvim --clean --headless -l tests/integration.lua /path/to/blink.cmp
nvim --clean --headless -l tests/integration.lua /path/to/nvim-cmp
```

## License

[MIT](LICENSE)
