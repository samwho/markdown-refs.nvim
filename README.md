# markdown-refs.nvim

Write Markdown and MDX without managing a list of links by hand. Paste an
inline link, and Neovim turns it into a reference. Type `]` after link text
to search the references already in your buffer.

**Automatic edits are on by default.** They run after a normal-mode paste,
after you leave Insert mode, and before saving. The plugin never writes a file
itself. [Turn off automatic edits][configuration] to use completion alone.

## Complete by label or URL

Type the closing `]` in `[link text]` or `![alt text]`. Filter the menu and
accept with your usual **blink.cmp** or **nvim-cmp** keys. Only references
from this buffer appear, including unsaved definitions.

![Typing the closing bracket opens Blink. Typing queu narrows the list to queues and Enter inserts the reference.](doc/demo.gif)

<details>
<summary>Search a URL when you don't remember the reference number</summary>

Type `gthb` to find the GitHub URL. Accepting inserts `[2]`, not the URL.

![Typing gthb matches the GitHub URL in Blink. The completed link reads Browse the code, with reference number 2.](doc/url.gif)

</details>

## Convert inline links

Type or paste an inline link and leave Insert mode. With `convert = true`,
the URL and any title move to a numbered definition at the bottom.

![Neovim converts an inline guide link when Insert mode ends, preserving its Quick start title.](doc/convert.gif)

<details>
<summary>Reuse an existing name instead of creating a duplicate · <code>deduplicate</code></summary>

The pasted Redis URL already has a name, `cache`. Both links now use it.
Two new links to the same destination can also share a single number.

![Pasting a second link to redis.io reuses the existing cache definition.](doc/deduplicate.gif)

</details>

## Keep references in reading order

Definitions move to the bottom in order of first use. Names keep their
spelling. Numbers start at 1 and count only numbered references.

Unused definitions stay available for completion while you edit.
**Saving removes unused named and numbered definitions** unless you set
`prune_on_save = false`.

<details>
<summary>Move named definitions into first-use order · <code>sort</code></summary>

Move Braga below Porto with `:move +1`. Here, `on_change = false` lets you
see the difference between the list and its definitions until `:w`.

![Moving Braga down one line and saving moves its definition below Porto.](doc/sort.gif)

</details>

<details>
<summary>Insert a link in the middle · <code>renumber</code></summary>

Munich becomes stop 2. Vienna and Budapest shift to 3 and 4 in both the
text and the definitions. Image references are updated too.

![Inserting Munich after Paris renumbers the later links and their definitions.](doc/renumber.gif)

</details>

<details>
<summary>Remove unused definitions on write · <code>prune_on_save</code></summary>

Delete the Emacs link with `dd`, then save. Its definition disappears and
Helix becomes number 2. This example also uses `on_change = false`.

![Deleting Emacs leaves its definition in place until a write removes it and closes the gap.](doc/prune_on_save.gif)

</details>

Definitions in blockquotes and lists stay in place. Numbers are skipped if
using them would turn literal bracketed text into a link.

## Choose when to format

<details>
<summary>Format after an edit, then undo and redo · <code>on_change</code></summary>

After a normal-mode edit or leaving Insert mode, formatting waits for
200 ms of idle time. Automatic formatting shares an undo step with your
edit. Delete a paragraph and save, then press `u` once to restore the
paragraph and its references. `Ctrl-R` redoes both. The manual
`:MarkdownRefs` command has its own undo step.

![Pasting an announcement link creates a reference. Undo removes the new line and its definition; redo restores both.](doc/on_change.gif)

</details>

<details>
<summary>Wait until you write the file · <code>on_save</code></summary>

Set `on_change = false`. Both links stay inline until you type `:w`.

![Two inline links become numbered references on write, not on leaving Insert mode.](doc/on_save.gif)

</details>

<details>
<summary>Keep completion without automatic edits · <code>enabled = false</code></summary>

Setting `enabled = false` disables formatting, not completion. Blink still
completes the image reference. Even on save, `[the docs](docs.md)` stays
inline and the unused `logo` definition stays in the file.

![Blink completes the diagram image. Saving leaves the inline docs link and unused logo definition alone.](doc/enabled.gif)

</details>

<details>
<summary>Skip a single buffer · <code>vim.b.markdown_refs_disable</code></summary>

Run `:let b:markdown_refs_disable = v:true` in the current buffer.
Other files keep their usual settings.

![A buffer-local switch keeps a newly typed third link inline after saving.](doc/buffer.gif)

</details>

## Format Markdown inside MDX

Set `on_change = false` and `on_save = false` to run `:MarkdownRefs` by
hand. Here, only the links inside the component's prose change.

![Running MarkdownRefs converts two links in JSX children but leaves attributes, expressions and inline code alone.](doc/mdx.gif)

The formatter uses [micromark][micromark] with MDX, GFM and frontmatter
extensions. It edits parser token ranges rather than serializing the document.
Code, JSX attributes, expressions and imports are not link text. Bare URLs,
autolinks and inline images stay inline.

The formatter parses the result again to check link targets and definitions
before applying edits. If parsing or validation fails, it leaves the buffer
alone. A background result is discarded if you have edited the buffer since
it started.

## Installation

- **Neovim 0.11+**. Install `samwho/markdown-refs.nvim` with your plugin manager.
- **Formatting:** Node.js 18+ on your PATH. The parser ships with the plugin.
  No npm install, network requests or language server needed.
- **Completion:** the `markdown` and `markdown_inline` Tree-sitter parsers
  (bundled with official Neovim builds) and one of the engines below.
  Completion works without Node.js.

For formatting alone, no setup call or completion engine is needed.
With lazy.nvim, add this spec:

```lua
{ 'samwho/markdown-refs.nvim', ft = { 'markdown', 'mdx' } }
```

Or with `vim.pack` (Neovim 0.12+):

```lua
vim.pack.add({ 'https://github.com/samwho/markdown-refs.nvim' })
```

## Configuration

These are the defaults. Pass just the options you want to change.

```lua
require('markdown-refs').setup({
  enabled = true,     -- false disables formatting, not completion
  on_change = true,   -- after 200 ms idle in Normal mode following edits
  on_save = true,     -- before writing the buffer
  prune_on_save = true, -- remove unused definitions only on save
  convert = true,     -- turn inline links into references
  deduplicate = true, -- reuse destinations and merge redundant numbers
  sort = true,        -- move definitions to the end, in first-use order
  renumber = true,    -- otherwise keep existing numbers and append new ones
})
```

- **Manual only:** set `on_change = false, on_save = false`, then run
  `:MarkdownRefs` when you want to organize the buffer.
- **Only on save:** set `on_change = false`.
- **Completion only:** set `enabled = false`.
- **Skip one buffer:** `:lua vim.b.markdown_refs_disable = true`.

## blink.cmp 1.x

With [lazy.nvim][lazy], add this to your Blink spec:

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

Open [the example][example] and type `]` after `[queue workers`.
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
node --test tests/*.test.mjs
nvim --clean --headless -l tests/format.lua
nvim --clean --headless -l tests/stress.lua
nvim --clean --headless -l tests/integration.lua /path/to/blink.cmp
nvim --clean --headless -l tests/integration.lua /path/to/nvim-cmp
```

The stress tests generate large Markdown and MDX buffers, including a
10,000-link paragraph and a completion search across 5,000 definitions.
Run `node --test tests/stress.test.mjs` and the `tests/stress.lua` command
above to see timings on your machine.

To rebuild the bundled parser after updating dependencies, run
`npm ci --ignore-scripts && npm run build` inside `formatter/`.

## License

[MIT][license]. Bundled parser [licenses and notices][notices].

[configuration]: #configuration
[micromark]: https://github.com/micromark/micromark
[lazy]: https://github.com/folke/lazy.nvim
[example]: tests/fixtures/example.md
[license]: LICENSE
[notices]: formatter/parser.LICENSE
