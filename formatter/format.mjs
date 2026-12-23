import {document} from './document.mjs'

function numbered(id) {
  return id.length > 0 && [...id].every(c => c >= '0' && c <= '9')
}

function indexDefinitions(definitions) {
  const byId = new Map()
  for (const node of definitions) {
    // CommonMark resolves duplicate labels to their first definition.
    const ref = byId.get(node.id) ?? {
      id: node.id, label: node.label, url: node.url, title: node.title,
      numeric: numbered(node.id), movable: true, nodes: [],
    }
    ref.nodes.push(node)
    ref.movable &&= node.topLevel
    byId.set(node.id, ref)
  }
  return byId
}

function plan(doc, options, reserved) {
  const byId = indexDefinitions(doc.definitions)
  const byUrl = new Map()
  const remove = new Set()
  const used = new Set()
  const uses = []

  function remember(ref) {
    if (!options.deduplicate) return
    const choices = byUrl.get(ref.url) ?? []
    choices.push(ref)
    byUrl.set(ref.url, choices)
  }

  // Prefer a human name over a number. Keep intentional named aliases and
  // distinct titles; don't turn two different tooltips into one.
  for (const ref of byId.values()) {
    if (!ref.numeric) remember(ref)
  }
  for (const ref of byId.values()) {
    if (!ref.numeric) continue
    const match = byUrl.get(ref.url)?.find(candidate => candidate.title === ref.title)
    if (match && ref.movable && ref.nodes.length === 1) {
      byId.set(ref.id, match)
      remove.add(ref.nodes[0])
    } else {
      remember(ref)
    }
  }

  for (const link of doc.links) {
    let ref
    if (link.resource) {
      if (!options.convert || link.type !== 'link' || !link.url) continue
      const choices = byUrl.get(link.url) ?? []
      ref = choices.find(candidate => candidate.title === link.title)
      if (!link.title) ref = choices.find(candidate => !candidate.numeric) ?? ref ?? choices[0]
      if (!ref) {
        ref = {numeric: true, movable: true, url: link.url, title: link.title, nodes: [], inline: link}
        remember(ref)
      }
    } else {
      ref = byId.get(link.id)
      if (!ref) throw new Error('Could not resolve a parsed reference')
    }
    used.add(ref)
    uses.push({link, ref})
  }

  // Prune only after resolving inline links and aliases: a paste can
  // reclaim an otherwise unused definition on this very save.
  const ordered = new Set(used)
  for (const ref of byId.values()) {
    if (options.prune && ref.movable && !used.has(ref)) {
      for (const node of ref.nodes) remove.add(node)
    } else {
      ordered.add(ref)
    }
  }

  let next = 1n
  for (const ref of ordered) {
    if (!ref.numeric || !ref.id) continue
    if (!ref.movable || !options.renumber) reserved.add(ref.id)
    if (!options.renumber && BigInt(ref.id) >= next) next = BigInt(ref.id) + 1n
  }
  for (const ref of ordered) {
    if (!ref.numeric || !ref.movable || (!options.renumber && ref.id)) continue
    while (reserved.has(String(next))) next++
    ref.label = String(next++)
  }
  return {ordered, uses, remove}
}

function definitionText(source, ref) {
  if (ref.inline) {
    const {resourceDestination, resourceTitle} = ref.inline
    const title = resourceTitle ? ' ' + resourceTitle.value : ''
    return ['[' + ref.label + ']: ' + resourceDestination.value + title]
  }
  return ref.nodes.map(node => {
    if (!ref.numeric || ref.label === node.label) return source.slice(node.lineStart, node.lineEnd)
    const {from, to} = node.definitionLabelString
    return source.slice(node.lineStart, from) + ref.label + source.slice(to, node.lineEnd)
  })
}

function blank(text) {
  // Non-breaking spaces are content, not Markdown blank lines.
  return [...text].every(c => c === ' ' || c === '\t' || c === '\n')
}

// Group adjacent definition lines, including multiline titles. Only consume
// separators around the removed blocks, never reformat other paragraphs.
function footer(source, remove, lines, edit) {
  const blocks = []
  for (const node of remove) {
    const last = blocks.at(-1)
    if (last && blank(source.slice(last.to, node.lineStart))) {
      last.to = node.lineEnd
    } else {
      blocks.push({from: node.lineStart, to: node.lineEnd})
    }
  }
  const tail = blocks.at(-1)
  if (tail && blank(source.slice(tail.to))) {
    blocks.pop()
    if (lines.length) {
      edit(tail.from, tail.to, lines.join('\n'))
    } else {
      // Remove the separator as well when the entire footer disappears.
      let start = tail.from
      if (start && source[start - 1] === '\n') start--
      if (start && source[start - 1] === '\n') start--
      edit(start, tail.to, '')
    }
  } else if (lines.length) {
    const separator = source.endsWith('\n\n') ? '' : source.endsWith('\n') ? '\n' : '\n\n'
    edit(source.length, source.length, separator + lines.join('\n'))
  }
  for (const {from, to} of blocks) {
    let end = to + 1
    if (source[end] === '\n' && (!from || source[from - 2] === '\n')) end++
    edit(from, end, '')
  }
}

function rewrite(source, doc, options, reserved) {
  const {uses, ordered, remove} = plan(doc, options, reserved)
  const changes = []
  function edit(from, to, text) {
    if (source.slice(from, to) !== text) changes.push({from, to, text})
  }

  for (const {link, ref} of uses) {
    if (!link.resource && link.id === ref.id && ref.label === ref.nodes[0].label) continue
    // A shortcut or collapsed reference may need a new explicit label.
    // Preserve its displayed text (including formatting) byte for byte.
    const suffix = link.resource ?? link.reference
    edit(suffix?.from ?? link.to, link.to, '[' + ref.label + ']')
  }

  const lines = []
  for (const ref of ordered) {
    if (!ref.movable) continue
    if (options.sort || ref.inline) {
      for (const node of ref.nodes) remove.add(node)
      lines.push(...definitionText(source, ref))
    } else if (ref.numeric) {
      for (const {definitionLabelString: label} of ref.nodes) edit(label.from, label.to, ref.label)
    }
  }
  footer(source, doc.definitions.filter(node => remove.has(node)), lines, edit)

  changes.sort((a, b) => a.from - b.from || a.to - b.to)
  let cursor = 0
  let output = ''
  for (const {from, to, text} of changes) {
    if (from < cursor) throw new Error('Overlapping reference edits')
    output += source.slice(cursor, from) + text
    cursor = to
  }
  return {output: output + source.slice(cursor), changes, ordered}
}

function targets(doc) {
  const definitions = indexDefinitions(doc.definitions)
  return doc.links.map(link => {
    const dest = link.resource ? link : definitions.get(link.id)
    return {type: link.type, url: dest.url, title: dest.title}
  })
}

function safe(before, after, ordered) {
  if (before.links.length !== after.links.length) return false
  // Also protect unused and shadowed definitions: no link points at them,
  // so a comparison of rendered destinations alone cannot catch their loss.
  const expected = []
  for (const ref of ordered) {
    const id = ref.numeric ? ref.label : ref.id
    for (const def of ref.inline ? [ref.inline] : ref.nodes) {
      expected.push(JSON.stringify([id, def.url, def.title]))
    }
  }
  const actual = after.definitions.map(d => JSON.stringify([d.id, d.url, d.title]))
  if (expected.sort().join('\n') !== actual.sort().join('\n')) return false
  const result = targets(after)
  return targets(before).every(({type, url, title}, i) =>
    type === result[i].type && url === result[i].url && (!title || title === result[i].title))
}

export function format(source, filetype = 'markdown', options = {}) {
  const settings = {convert: true, deduplicate: true, sort: true, renumber: true, ...options}
  const mdx = filetype === 'mdx'
  const doc = document(source, mdx)
  for (const node of doc.definitions) {
    node.lineStart = source.lastIndexOf('\n', node.from - 1) + 1
    const end = source.indexOf('\n', node.to)
    node.lineEnd = end < 0 ? source.length : end
  }

  const reserved = new Set()
  for (;;) {
    const {ordered, ...result} = rewrite(source, doc, settings, reserved)
    if (!result.changes.length) return result
    // Re-parse before applying anything. An unclosed fence, for example,
    // could swallow the entire footer. Never leave a dangling reference.
    const after = document(result.output, mdx)
    if (safe(doc, after, ordered)) return result

    // A newly assigned number can make literal [1] or [text][1] resolve.
    // Ask the parser which new identifiers would capture existing prose.
    const known = new Set(doc.definitions.map(node => node.id))
    const candidates = after.definitions.map(node => node.id).filter(id => !known.has(id))
    const size = reserved.size
    if (candidates.length) {
      for (const link of document(source, mdx, candidates).links) {
        if (link.id && !known.has(link.id)) reserved.add(link.id)
      }
    }
    if (size === reserved.size) throw new Error('Rewriting would change link targets; buffer left alone')
  }
}
