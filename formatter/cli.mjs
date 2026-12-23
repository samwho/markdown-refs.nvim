import {readFileSync} from 'node:fs'
import {format} from './format.mjs'

// Micromark offsets and LSP UTF-16 positions both count JS code units.
// Walk forward once; edits are in source order and do not overlap.
function edits(source, changes) {
  let line = 0
  let start = 0
  let offset = 0
  function position(target) {
    while (offset < target) {
      if (source[offset++] === '\n') {
        line++
        start = offset
      }
    }
    return {line, character: target - start}
  }
  return changes.map(({from, to, text}) => ({
    range: {start: position(from), end: position(to)},
    newText: text,
  }))
}

try {
  const {source, filetype, options} = JSON.parse(readFileSync(0, 'utf8'))
  const {changes, hasUnused} = format(source, filetype, options)
  process.stdout.write(JSON.stringify({edits: edits(source, changes), hasUnused}))
} catch (error) {
  process.stderr.write(error.message)
  process.exitCode = 1
}
