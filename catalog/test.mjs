// node catalog/test.mjs: the catalog against stand-ins for ckmud.com and GitHub (no network)
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { handle } from './api/catalog.js'

const xml = `<?xml version="1.0"?><MudletPackage><Script>P = mud.plugin.register{
  api = 1, id = 'gumshoe', name = 'Gumshoe', version = '1.14.1',
  description = "Jaco's party mysteries."}</Script></MudletPackage>`
const seen = []
const fetcher = async (url, opts = {}) => {
  seen.push([url, opts.method || 'GET', opts.headers && opts.headers.get && opts.headers.get('authorization')])
  if (url.startsWith('https://github.com/')) {
    if (url.endsWith('/gumshoe.xml')) return new Response(xml, { headers: { 'last-modified': 'Tue, 01 Dec 2026 10:00:00 GMT' } })
    return new Response('nope', { status: 404 })
  }
  if (url === 'https://ckmud.com/plugins/api.php') {
    if (opts.method === 'POST') return Response.json({ version: 1, privateAccess: true, token: 'a'.repeat(64), plugins: [{ id: 'secret', version: '1' }] })
    return Response.json({ version: 1, privateAccess: false, plugins: [{ id: 'auto-learn', version: '1.0.14' }, { id: 'gumshoe', version: '0.1' }] })
  }
  if (url === 'https://ckmud.com/plugins/api.php?download=auto-learn') return new Response('<auto/>', { headers: { 'content-type': 'application/xml' } })
  return new Response('?', { status: 500 })
}

const base = 'https://example.test/api.php'
let r = await handle(new Request(base), fetcher)
let d = await r.json()
assert.deepEqual(d.plugins.map((p) => p.id + ' ' + p.version), ['auto-learn 1.0.14', 'gumshoe 1.14.1'])
const g = d.plugins[1]
assert.equal(g.sha256, createHash('sha256').update(xml).digest('hex'))
assert.equal(g.size, Buffer.byteLength(xml))
assert.equal(g.filename, 'gumshoe.xml'); assert.equal(g.revision, 1014001); assert.equal(g.updatedAt, Date.parse("Tue, 01 Dec 2026 10:00:00 GMT") / 1000)
assert.equal(g.description, "Jaco's party mysteries.")
console.log('ok listing: official plugins plus gumshoe from the release, ours replacing an official copy')

r = await handle(new Request(base + '?download=gumshoe'), fetcher)
assert.equal(await r.text(), xml); assert.match(r.headers.get('content-type'), /xml/)
console.log('ok download of ours: the exact release bytes')

r = await handle(new Request(base + '?download=auto-learn', { headers: { authorization: 'Bearer ' + 'b'.repeat(64) } }), fetcher)
assert.equal(await r.text(), '<auto/>')
assert.equal(seen.at(-1)[2], 'Bearer ' + 'b'.repeat(64))
console.log('ok download of an official plugin: passed through, token included')

r = await handle(new Request(base, { method: 'POST', body: JSON.stringify({ action: 'unlock', password: 'x' }), headers: { 'content-type': 'application/json' } }), fetcher)
d = await r.json()
assert.equal(d.token, 'a'.repeat(64)); assert.deepEqual(d.plugins.map((p) => p.id), ['secret', 'gumshoe'])
console.log('ok unlock: passed through, token kept, gumshoe added')

const down = async (url) => { if (url.startsWith('https://ckmud.com/')) throw new Error('down'); return fetcher(url) }
r = await handle(new Request(base), down); d = await r.json()
assert.deepEqual(d.plugins.map((p) => p.id), ['gumshoe'])
console.log('ok official catalog down: ours still listed')
