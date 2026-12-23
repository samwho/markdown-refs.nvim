// Ship the parser, not a post-install script or a dependency on npm at runtime.
import {build} from 'esbuild'
import {existsSync, readFileSync, readdirSync, writeFileSync} from 'node:fs'
import {dirname, join} from 'node:path'

// micromark 4.0.3 merges adjacent data tokens with a splice per run, moving
// the remaining events each time. For long paragraphs, batch the same removals
// with the EditMap already used by its line-suffix resolver. Fail on upstream
// changes so an upgrade cannot silently apply only part of this workaround.
const batchTextEdits = {
  name: 'batch-micromark-text-edits',
  setup(build) {
    build.onLoad({filter: /[/\\]micromark[/\\]lib[/\\]initialize[/\\]text\.js$/}, ({path}) => {
      let contents = readFileSync(path, 'utf8')
      function replace(before, after) {
        if (contents.split(before).length !== 2) throw new Error('Review micromark text resolver patch')
        contents = contents.replace(before, after)
      }
      replace('let enter;', 'let enter, edits;')
      replace('events.splice(enter + 2, index - enter - 2);\n          index = enter + 2;',
        '(edits ??= new EditMap()).add(enter + 2, index - enter - 2, []);')
      replace('return extraResolver ?', 'edits?.consume(events); return extraResolver ?')
      return {contents}
    })
  },
}

const {metafile} = await build({
  plugins: [batchTextEdits],
  stdin: {resolveDir: process.cwd(), contents: `
    export {parse, postprocess, preprocess} from 'micromark'
    export {gfm} from 'micromark-extension-gfm'
    export {mdxjs} from 'micromark-extension-mdxjs'
    export {frontmatter} from 'micromark-extension-frontmatter'
    export {normalizeIdentifier} from 'micromark-util-normalize-identifier'
    export {decodeString} from 'micromark-util-decode-string'
  `},
  bundle: true,
  platform: 'node',
  target: 'node18',
  format: 'esm',
  outfile: 'parser.mjs',
  minify: true,
  metafile: true,
  banner: {js: '// Generated with npm run build. See parser.LICENSE for third-party notices.'},
})

const packages = new Set()
for (const file of Object.keys(metafile.inputs)) {
  if (file === '<stdin>') continue
  let dir = dirname(file)
  while (!existsSync(join(dir, 'package.json'))) dir = dirname(dir)
  packages.add(dir)
}
const notices = []
for (const dir of [...packages].sort()) {
  const {name, version} = JSON.parse(readFileSync(join(dir, 'package.json')))
  const file = readdirSync(dir).find(f => f.toLowerCase().startsWith('license'))
  if (name === 'format') {
    // This package publishes its MIT notice in Readme.md, not a license file.
    const readme = readFileSync(join(dir, 'Readme.md'), 'utf8')
    const mit = readFileSync('../LICENSE', 'utf8')
    notices.push(name + ' ' + version + '\n\n' + readme.slice(readme.indexOf('Copyright')) +
      '\n' + mit.slice(mit.indexOf('Permission is hereby')))
    continue
  }
  if (!file) throw new Error('Missing license for ' + name)
  notices.push(name + ' ' + version + '\n\n' + readFileSync(join(dir, file), 'utf8').trim())
}
writeFileSync('parser.LICENSE', notices.join('\n\n---\n\n') + '\n')
