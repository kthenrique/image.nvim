const fs = require('fs')
const path = require('path')

const requestPath = process.argv[2]
const outputPath = process.argv[3]

if (!requestPath || !outputPath) {
  process.stderr.write('usage: render_svg.js <request.json> <output.svg>\n')
  process.exit(1)
}

const pathEntries = (process.env.PATH || '').split(path.delimiter)
const npmBinPath = pathEntries[0] || ''
const moduleBase = path.resolve(npmBinPath, '..')
const loadMathJax = (modulePath) => require(path.join(moduleBase, 'mathjax-full', modulePath))

const request = JSON.parse(fs.readFileSync(requestPath, 'utf8'))

const scaleDimension = (value, scale) => value.replace(/([0-9]*\.?[0-9]+)/, (match, number) => {
  return String(Number(number) * scale)
})

const parseDimension = (value) => {
  const num = parseFloat(value)
  const unit = value.replace(/[\d.]/g, '')
  return { num, unit }
}

const { mathjax } = loadMathJax('js/mathjax.js')
const { SVG } = loadMathJax('js/output/svg.js')
const { liteAdaptor } = loadMathJax('js/adaptors/liteAdaptor.js')
const { RegisterHTMLHandler } = loadMathJax('js/handlers/html.js')

const inputJax = (() => {
  if (request.notation === 'asciimath') {
    const { AsciiMath } = loadMathJax('js/input/asciimath.js')
    return new AsciiMath()
  }

  const { TeX } = loadMathJax('js/input/tex.js')
  return new TeX({ packages: ['base', 'ams', 'newcommand', 'noundefined'] })
})()

const adaptor = liteAdaptor()
RegisterHTMLHandler(adaptor)

const html = mathjax.document('', {
  InputJax: inputJax,
  OutputJax: new SVG({ fontCache: 'none' }),
})

const node = html.convert(request.formula, { display: request.display === true })
const markup = adaptor.outerHTML(node)
const svgMatch = markup.match(/<svg[\s\S]*<\/svg>/)

if (!svgMatch) {
  process.stderr.write('MathJax did not produce SVG output\n')
  process.exit(1)
}

let svg = svgMatch[0]

var pxPerEx = 8

svg = svg.replace(/\s(width|height)="([^"]+)"/g, (match, attr, value) => {
  var { num, unit } = parseDimension(value)
  if (typeof request.scale === 'number' && request.scale > 0) {
    num = num * request.scale
  }
  if (unit === 'ex') {
    num = num * pxPerEx
  }
  return ' ' + attr + '="' + Math.round(num) + '"'
})

if (request.foreground) {
  svg = svg.replace(/(fill|stroke)="currentColor"/g, `$1="${request.foreground}"`)
  svg = svg.replace('<svg ', `<svg color="${request.foreground}" `)
}

if (request.background) {
  svg = svg.replace(/(<svg[^>]*>)/, `$1<rect width="100%" height="100%" fill="${request.background}"/>`)
}

fs.writeFileSync(outputPath, svg)
