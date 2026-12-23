import assert from 'node:assert/strict'
import test from 'node:test'
import {format} from '../formatter/format.mjs'

function check(name, input, expected = input, options = {}, filetype = 'markdown') {
  test(name, () => {
    const result = format(input, filetype, options)
    assert.equal(result.output, expected)
    assert.deepEqual(format(result.output, filetype, options).changes, [], 'second format must be a no-op')
    // Replay the exact ranges Neovim receives, independently of the renderer.
    let replay = input
    for (const {from, to, text} of result.changes.reverse()) {
      replay = replay.slice(0, from) + text + replay.slice(to)
    }
    assert.equal(replay, expected)
  })
}

check('plain text', 'No links.\n\n')
check('a single paste', '[reference](https://withalink.com)', '[reference][1]\n\n[1]: https://withalink.com')
check('a link with an empty label', '[](url)', '[][1]\n\n[1]: url')
check('an empty target stays editable', '[unfinished]() and [missing](https://')
check('formatted text, escaped closing bracket, nested parentheses and title',
  '🚲 [**read** \\] `code`](https://example.org/a_(b) "Title")!',
  '🚲 [**read** \\] `code`][1]!\n\n[1]: https://example.org/a_(b) "Title"')
check('spaces, multiline labels and fragments',
  '[split\ntext](<relative path.md>) [jump](#intro)',
  '[split\ntext][1] [jump][2]\n\n[1]: <relative path.md>\n[2]: #intro')
check('a URL already has a name, including in an earlier block',
  '[My Site]: https://example.org\n\n[visit](https://example.org)',
  '[visit][My Site]\n\n[My Site]: https://example.org')
check('a title on an existing named reference is reused',
  '[read](docs)\n\n[guide]: docs "Guide"', '[read][guide]\n\n[guide]: docs "Guide"')
check('two inline links share one number',
  '[first](a) next [second](a)', '[first][1] next [second][1]\n\n[1]: a')
check('reuse already numbered references',
  '[link](a) [same][8]\n\n[8]: a', '[link][1] [same][1]\n\n[1]: a')
check('a paste can reuse a titled numeric reference',
  '[read](guide)\n\n[1]: guide "Title"', '[read][1]\n\n[1]: guide "Title"')
check('entity encoding, angle syntax and escaped destinations compare by Markdown value',
  '[one](<a?x&amp;y>) [two](a?x&y) [three](foo\\(a\\)) [four](foo(a))',
  '[one][1] [two][1] [three][2] [four][2]\n\n[1]: <a?x&amp;y>\n[2]: foo\\(a\\)')
check('different titles are not silently lost',
  '[one](a "first") [two](a "second") [three](a \'first\')',
  '[one][1] [two][2] [three][1]\n\n[1]: a "first"\n[2]: a "second"')
check('prefer named references over numbered duplicates, keep named aliases',
  '[one][9] [two](a) [three][alias]\n\n[9]: a\n[site]: a\n[alias]: a',
  '[one][site] [two][site] [three][alias]\n\n[site]: a\n[alias]: a')
check('untitled paste prefers the first name even over an exact title match',
  '[new](doc)\n\n[first]: doc "Guide"\n[second]: doc\n[1]: doc',
  '[new][first]\n\n[first]: doc "Guide"\n[second]: doc')
check('untitled paste prefers an exact match among numbered definitions',
  '[new](doc)\n\n[1]: doc "Guide"\n[2]: doc',
  '[new][1]\n\n[1]: doc\n[2]: doc "Guide"')
check('existing duplicate numbers collapse without losing repeated uses',
  '[b][2] [a][1] [c][3]\n\n[1]: abc\n[2]: abc\n[3]: def',
  '[b][1] [a][1] [c][2]\n\n[1]: abc\n[2]: def')
check('insert between links: renumber all later uses, including images',
  '[a][1] [b](middle) [c][2] ![img][2] [c][2]\n\n[1]: first\n[2]: last',
  '[a][1] [b][2] [c][3] ![img][3] [c][3]\n\n[1]: first\n[2]: middle\n[3]: last')
check('simultaneous swaps, scattered definitions and unused tail',
  '[2]: two\n\n[b][2] [a][1] [b][2]\n\n[unused]: spare\n[1]: one',
  '[b][1] [a][2] [b][1]\n\n[1]: two\n[2]: one\n[unused]: spare')
check('mixed definitions sort together, names do not consume numbers',
  '[b][Beta] [a][7] [z][Z] [c](third) [d][7]\n\n[7]: first\n[Z]: last\n[Beta]: beta',
  '[b][Beta] [a][1] [z][Z] [c][2] [d][1]\n\n[Beta]: beta\n[1]: first\n[Z]: last\n[2]: third')
check('case-fold and normalize only for lookup, preserve spelling and multiline definitions',
  '[one][my   SITE] [two][b]\n\n[b]: /b\n  [My site]:\n    <my url>\n    "title"',
  '[one][my   SITE] [two][b]\n\n  [My site]:\n    <my url>\n    "title"\n[b]: /b')
check('shortcut and collapsed references keep their visible text',
  '[8] [8][] ![5][] [named]\n\n[named]: /n\n[5]: /img\n[8]: /a',
  '[8][1] [8][1] ![5][2] [named]\n\n[1]: /a\n[2]: /img\n[named]: /n')
check('escaped reference label', '[new](url)\n\n[hi\\]there]: url', '[new][hi\\]there]\n\n[hi\\]there]: url')
check('avoid capturing literal numbers and unresolved links',
  '[1] [unknown][2] [a](x)', '[1] [unknown][2] [a][3]\n\n[3]: x')
check('respect duplicate label precedence',
  '[b] [a]\n\n[a]: first\n[A]: shadowed\n[b]: /b',
  '[b] [a]\n\n[b]: /b\n[a]: first\n[A]: shadowed')
check('container definitions stay put and reserve their number',
  '> [1]: nested\n\n[first](other) [second][1]', '> [1]: nested\n\n[first][2] [second][1]\n\n[2]: other')
check('linked image, bare URL, autolink and standalone image',
  '[![alt](image.png)](home) <https://example.org> https://example.org ![alt](pic)',
  '[![alt](image.png)][1] <https://example.org> https://example.org ![alt](pic)\n\n[1]: home')
check('no formatting inside code, HTML blocks, comments, frontmatter or escaped syntax',
  '---\nvalue: "[no](x)"\n---\n\n`[no](a)` \\[no](b)\n\n    [no](c)\n\n~~~md\n[no](d)\n[8]: x\n~~~\n\n<!-- [no](e) -->\n\n<div>\n[no](f)\n</div>')
check('only real references change, never lookalikes in code',
  '`[code][2]` [x][2]\n\n```\n[2]: y\n```\n\n[2]: x',
  '`[code][2]` [x][1]\n\n```\n[2]: y\n```\n\n[1]: x')
check('GFM footnotes, task markers and tables',
  '- [x] [example](a)[^note]\n\n| links |\n|---|\n| [doc](b) |\n\n[^note]: footnote',
  '- [x] [example][1][^note]\n\n| links |\n|---|\n| [doc][2] |\n\n[^note]: footnote\n\n[1]: a\n[2]: b')
const mdx = `---
title: "[not](frontmatter)"
---

import {X} from './component'

export const message = "[not](esm)"

<X text="[not](attr)" value={"[not](js)"}>
  [real](guide)
  {"[not](expression)"}
</X>

{/** [not](comment) */}
`
check('MDX: convert prose in JSX, not JS, props, frontmatter or comments', mdx,
  mdx.replace('[real](guide)', '[real][1]') + '\n[1]: guide', {}, 'mdx')
check('MDX: do not renumber inside expressions, props or imports',
  '<X value="[a][2]" />\n\n{"[a][2]"} [use][2]\n\n[2]: doc',
  '<X value="[a][2]" />\n\n{"[a][2]"} [use][1]\n\n[1]: doc', {}, 'mdx')

const save = {prune: true}
check('save trims unused names and numbers, closing gaps in every remaining use',
  '[a][1] [c][3] ![again][3]\n\n[1]: first\n[2]: https://google.com\n[spare]: unused\n[3]: last',
  '[a][1] [c][2] ![again][2]\n\n[1]: first\n[2]: last', save)
check('save removes the separator when the last definition goes away',
  'A paragraph.\n\n[gone]:\n  <a b>\n  "title"', 'A paragraph.', save)
check('save trims a definitions-only buffer', '[one]: x\n[2]: y', '', save)
check('save keeps a name reclaimed by a paste and implicit references',
  '[new](x) [shortcut] ![pic][]\n\n[gone]: y\n[pic]: img\n[site]: x\n[shortcut]: z',
  '[new][site] [shortcut] ![pic][]\n\n[site]: x\n[shortcut]: z\n[pic]: img', save)
check('code and JSX strings are not uses; container definitions stay put',
  '<X text="[a][2]" />\n\n`[b][3]`\n\n> [local]: x\n\n[2]: y\n[3]: z',
  '<X text="[a][2]" />\n\n`[b][3]`\n\n> [local]: x', save, 'mdx')
check('pruning works independently of sorting and renumbering',
  '[drop]: unused\n\n[c][3]\n\n[3]: keep\n[4]: unused',
  '[c][3]\n\n[3]: keep', {...save, sort: false, renumber: false})
check('pruning off retains unused references', 'Body\n\n[unused]: url', undefined, {prune: false})

check('disable conversion', '[a](one) [b][8]\n\n[8]: two',
  '[a](one) [b][1]\n\n[1]: two', {convert: false})
check('disable deduplication', '[a](same) [b](same)\n\n[full]: same',
  '[a][1] [b][2]\n\n[1]: same\n[2]: same\n[full]: same', {deduplicate: false})
check('disable renumbering', '[a](new) [b][8] [c][3]\n\n[3]: three\n[8]: eight',
  '[a][9] [b][8] [c][3]\n\n[9]: new\n[8]: eight\n[3]: three', {renumber: false})
check('disable sorting', '[a]: one\n\n[b] [a] [x](three)\n\n[b]: two',
  '[a]: one\n\n[b] [a] [x][1]\n\n[b]: two\n\n[1]: three', {sort: false})
check('all transformations off', '[x](a) [a][9]\n\n[b]: b\n[9]: a', undefined,
  {sort: false, renumber: false, convert: false, deduplicate: false})

test('fail closed on broken MDX or an unreachable footer', () => {
  assert.throws(() => format('[x](a)\n\n{unclosed', 'mdx'))
  for (const input of ['[x](a)', '[not-used]: a']) {
    assert.throws(() => format(input + '\n\n```\ncode'), /buffer left alone/)
  }
})

test('all permutations of five numeric labels preserve targets', () => {
  function* orders(xs) {
    if (!xs.length) yield []
    for (const x of xs) {
      for (const tail of orders(xs.filter(n => n !== x))) yield [x, ...tail]
    }
  }
  const numbers = [1, 2, 3, 4, 5]
  const definitions = numbers.map(i => `[${i}]: /${i}`).join('\n')
  for (const order of orders(numbers)) {
    const body = order.map(i => `[target-${i}][${i}]`).join(' ')
    const expected = order.map((id, i) => `[target-${id}][${i+1}]`).join(' ') + '\n\n' +
      order.map((id, i) => `[${i+1}]: /${id}`).join('\n')
    assert.equal(format(body + '\n\n' + definitions).output, expected)
  }
})
