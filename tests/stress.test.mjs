import assert from 'node:assert/strict'
import test from 'node:test'
import {format} from '../formatter/format.mjs'

function lines(n, line, separator = '\n') {
  return Array.from({length: n}, (_, i) => line(i + 1)).join(separator)
}

// Node's test runner reports elapsed times. Assert on the full output rather
// than imposing machine-specific timing thresholds on shared CI runners.
test('10,000 references in one soft-wrapped paragraph are already canonical', () => {
  const body = lines(10000, i => `Read about [post ${i}][${i}] and other things.`)
  const defs = lines(10000, i => `[${i}]: https://example.org/posts/${i}`)
  const source = body + '\n\n' + defs
  const result = format(source)
  assert.equal(result.changes.length, 0)
  assert.ok(result.output === source)
  assert.equal(result.hasUnused, false)
})

test('reverse 2,000 links and images, reuse pasted destinations and prune on save', () => {
  const n = 2000
  const body = lines(n, i => {
    const id = n + 1 - i
    return `🚲 [route][${id}] ![map][${id}] [again](/routes/${id})`
  }, '\n\n')
  const defs = lines(n, i => `[${i}]: /routes/${i}`)
  const spare = lines(n, i => `[future-${i}]: /drafts/${i}`)
  const expected = lines(n, i => `🚲 [route][${i}] ![map][${i}] [again][${i}]`, '\n\n') +
    '\n\n' + lines(n, i => `[${i}]: /routes/${n + 1 - i}`)
  const draft = format(body + '\n\n' + defs + '\n' + spare)
  assert.ok(draft.output === expected + '\n' + spare)
  assert.equal(draft.hasUnused, true)
  const saved = format(draft.output, 'markdown', {prune: true})
  assert.ok(saved.output === expected)
  assert.equal(saved.hasUnused, false)
  assert.equal(format(saved.output).changes.length, 0)
})

test('MDX: 2,000 distinct titles at one URL, each used twice', () => {
  const n = 2000
  function component(suffix) {
    return `<Note title="[ignore](prop)">\n  [read]${suffix} [again]${suffix}\n</Note>`
  }
  const source = lines(n, i => component(`(/docs "Part ${i}")`), '\n\n')
  const expected = lines(n, i => component(`[${i}]`), '\n\n') +
    '\n\n' + lines(n, i => `[${i}]: /docs "Part ${i}"`)
  const result = format(source, 'mdx')
  assert.ok(result.output === expected)
  assert.equal(result.changes.length, 2 * n + 1)
  assert.equal(format(result.output, 'mdx').changes.length, 0)
})

test('skip 1,000 consecutive literal numbers without capturing prose or code', () => {
  const prose = lines(1000, i => i % 2 ? `[${i}]` : `[missing][${i}]`, '\n\n')
  const prefix = '> [2000]: /pinned\n\n' + prose + '\n\n`[1001]` '
  const result = format(prefix + '[real](/real)')
  assert.ok(result.output === prefix + '[real][1001]\n\n[1001]: /real')
  assert.equal(format(result.output).changes.length, 0)
})
