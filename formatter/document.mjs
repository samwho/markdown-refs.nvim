import {
  decodeString, frontmatter, gfm, mdxjs, normalizeIdentifier, parse, postprocess, preprocess,
} from './parser.mjs'

// Keep concrete token ranges: an AST serializer would reflow unrelated prose,
// normalize escapes, and lose the author's choice of delimiters.
const fields = new Set([
  'labelText', 'reference', 'referenceString', 'resource',
  'resourceDestination', 'resourceDestinationString', 'resourceTitle', 'resourceTitleString',
  'definitionLabelString', 'definitionDestinationString', 'definitionTitleString',
])

export function document(source, mdx, extraIdentifier) {
  const extensions = [frontmatter(['yaml', 'toml']), gfm()]
  if (mdx) extensions.push(mdxjs())
  const parser = parse({extensions})
  // Micromark appends definitions and calls includes() for every potential
  // shortcut and full reference. Index the append-only array incrementally
  // instead of scanning every definition for every closing bracket.
  const ids = new Set()
  let indexed = 0
  parser.defined.includes = id => {
    while (indexed < parser.defined.length) ids.add(parser.defined[indexed++])
    return ids.has(id) || Boolean(extraIdentifier?.(id))
  }
  const chunks = preprocess()(source, 'utf8', true)
  const events = postprocess(parser.document().write(chunks))
  const definitions = []
  const links = []
  const stack = []
  let depth = 0

  for (const [event, token, context] of events) {
    const {type, start, end} = token
    const node = stack.at(-1)
    if (event === 'enter') {
      if (type === 'link' || type === 'image' || type === 'definition') {
        // A document-level definition is a direct child of "content".
        // Never pull a definition out of a list, blockquote or footnote.
        stack.push({type, from: start.offset, to: end.offset, topLevel: depth === 1})
      } else if (node && fields.has(type)) {
        node[type] = {from: start.offset, to: end.offset}
        // Only the offset is needed for suffixes. In particular, avoid
        // serializing the entire resource as well as its destination/title.
        if (type !== 'resource' && type !== 'reference') {
          node[type].value = context.sliceSerialize(token)
        }
      }
      depth++
    } else {
      depth--
      if (node?.type !== type) continue
      stack.pop()
      if (type === 'definition') {
        node.label = node.definitionLabelString.value
        node.id = normalizeIdentifier(node.label)
        node.url = decodeString(node.definitionDestinationString?.value ?? '')
        node.title = decodeString(node.definitionTitleString?.value ?? '')
        definitions.push(node)
      } else {
        if (node.resource) {
          node.url = decodeString(node.resourceDestinationString?.value ?? '')
          node.title = decodeString(node.resourceTitleString?.value ?? '')
        } else {
          node.id = normalizeIdentifier((node.referenceString ?? node.labelText).value)
        }
        // Exit order is the order of the suffixes, even for a linked image.
        links.push(node)
      }
    }
  }
  return {definitions, links}
}
