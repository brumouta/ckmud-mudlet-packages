// The CKMud client's plugin catalog (https://ckmud.com/plugins/api.php), with our plugins added
// from the latest GitHub release of brumouta/ckmud-mudlet-packages. Point the desktop app at
// https://<this deployment>/api.php (Help → Plugin catalog) and the client offers our updates
// like any other ("New Update!"). Everything else is passed through to the official catalog:
// its plugins, downloads, and Unlock private.
import { createHash } from 'node:crypto'

const OFFICIAL = 'https://ckmud.com/plugins/api.php'
const RELEASE = 'https://github.com/brumouta/ckmud-mudlet-packages/releases/latest/download/'
const OURS = ['gumshoe']          // <id>.xml release assets, each with a mud.plugin.register{...}
const TTL = 5 * 60 * 1000         // how long a fetched release file is reused
const MAX = 3 * 1024 * 1024

let cache = { at: 0, plugins: [] } // just a cache: a cold instance fetches again

// The values written in the plugin's mud.plugin.register{...} call
function field(text, key) {
  const m = new RegExp('\\b' + key + `\\s*=\\s*(['"])((?:\\\\.|(?!\\1).)*)\\1`).exec(text)
  return m ? m[2].replace(/\\(.)/g, '$1') : null
}
function declaration(text) {
  let at = -1
  for (const m of text.matchAll(/mud\.plugin\.register\s*[{(]/g)) at = m.index
  return at < 0 ? '' : text.slice(at, at + 4000)
}
function revision(version) {
  const [a = 0, b = 0, c = 0] = String(version).split('.').map((n) => parseInt(n, 10) || 0)
  return a * 1000000 + b * 1000 + c
}

export async function ourPlugins(fetcher = fetch) {
  if (cache.plugins.length && Date.now() - cache.at < TTL) return cache.plugins
  const out = []
  for (const id of OURS) {
    try {
      const r = await fetcher(RELEASE + id + '.xml', { redirect: 'follow', cache: 'no-store' })
      if (!r.ok) continue
      const bytes = Buffer.from(await r.arrayBuffer())
      if (bytes.length < 32 || bytes.length > MAX) continue
      const decl = declaration(bytes.toString('utf8'))
      const version = (field(decl, 'version') || '0.0.0').slice(0, 40)
      const modified = Date.parse(r.headers.get('last-modified') || '')
      out.push({
        bytes,
        entry: {
          id, name: (field(decl, 'name') || id).slice(0, 100), version,
          description: (field(decl, 'description') || '').slice(0, 1500), visibility: 'public',
          sha256: createHash('sha256').update(bytes).digest('hex'), size: bytes.length,
          revision: revision(version),
          updatedAt: Math.floor((Number.isNaN(modified) ? Date.now() : modified) / 1000),
          filename: id + '.xml',
        },
      })
    } catch { /* this one is left out; the official ones still show */ }
  }
  if (out.length) cache = { at: Date.now(), plugins: out }
  return out.length ? out : cache.plugins
}

function json(status, value) {
  return new Response(JSON.stringify(value), {
    status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  })
}

// Sends the client's request on to the official catalog (its token too, never cookies)
async function official(request, search, fetcher) {
  const headers = new Headers()
  for (const name of ['authorization', 'content-type', 'accept']) {
    if (request.headers.has(name)) headers.set(name, request.headers.get(name))
  }
  const body = request.method === 'POST' ? await request.text() : undefined
  return fetcher(OFFICIAL + search, { method: request.method, headers, body, redirect: 'error', cache: 'no-store' })
}

// The official listing with our plugins in it (ours replace an official entry with the same id)
async function merged(response, mine) {
  let data
  try { data = await response.json() } catch { data = null }
  if (!response.ok && response.status !== 404 && data) return json(response.status, data)
  if (!data || !Array.isArray(data.plugins)) data = { version: 1, privateAccess: false, plugins: [] }
  const ids = new Set(mine.map((p) => p.entry.id))
  data.plugins = data.plugins.filter((p) => !ids.has(p.id)).concat(mine.map((p) => p.entry))
  return json(200, data)
}

export async function handle(request, fetcher = fetch) {
  const url = new URL(request.url)
  const id = url.searchParams.get('download')
  if (request.method === 'GET' && id !== null) {
    const mine = (await ourPlugins(fetcher)).find((p) => p.entry.id === id)
    if (mine) {
      return new Response(mine.bytes, {
        headers: { 'content-type': 'application/xml; charset=utf-8', 'cache-control': 'no-store' },
      })
    }
    try {
      const r = await official(request, url.search, fetcher)
      return new Response(r.body, {
        status: r.status,
        headers: { 'content-type': r.headers.get('content-type') || 'application/xml', 'cache-control': 'no-store' },
      })
    } catch {
      return json(502, { error: 'The official plugin catalog is unreachable.' })
    }
  }
  if (request.method !== 'GET' && request.method !== 'POST') return json(405, { error: 'Method not allowed.' })
  const mine = await ourPlugins(fetcher)
  let r
  try { r = await official(request, '', fetcher) } catch {
    if (request.method === 'POST') return json(502, { error: 'The official plugin catalog is unreachable.' })
    return merged(new Response('null', { status: 404 }), mine)
  }
  if (request.method === 'POST') {
    // lock answers no listing; unlock answers the listing plus a token
    const text = await r.text()
    let data = null
    try { data = JSON.parse(text) } catch { /* not JSON */ }
    if (!data || !Array.isArray(data.plugins)) {
      return new Response(text, { status: r.status, headers: { 'content-type': r.headers.get('content-type') || 'application/json', 'cache-control': 'no-store' } })
    }
    return merged(new Response(text, { status: r.status }), mine)
  }
  return merged(r, mine)
}

export function GET(request) { return handle(request) }
export function POST(request) { return handle(request) }
