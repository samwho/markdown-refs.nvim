// Ship the parser, not a post-install script or a dependency on npm at runtime.
import {build} from 'esbuild'
import {existsSync, readFileSync, readdirSync, writeFileSync} from 'node:fs'
import {dirname, join} from 'node:path'

const {metafile} = await build({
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
