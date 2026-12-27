// Reads files out of a public container image without needing Docker.
// Layers are cached in .cache/layers by digest, so an unchanged game is never downloaded twice.
import fs from 'node:fs'; import path from 'node:path'; import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';

const ACCEPT = ['application/vnd.oci.image.index.v1+json', 'application/vnd.docker.distribution.manifest.list.v2+json',
  'application/vnd.oci.image.manifest.v1+json', 'application/vnd.docker.distribution.manifest.v2+json'].join(',');

export async function resolveImage(ref) {
  const m = /^(ghcr\.io)\/([^:@]+)(?::([^@]+))?(?:@(sha256:[0-9a-f]{64}))?$/.exec(ref);
  if (!m) throw new Error(`not a ghcr.io image reference: ${ref}`);
  const [, host, repo, tag = 'latest', pinned] = m;
  const t = await fetch(`https://${host}/token?scope=repository:${repo}:pull`);
  if (!t.ok) throw new Error(`${ref}: the registry refused access (${t.status}). Is the package public?`);
  const headers = { Authorization: `Bearer ${(await t.json()).token}`, Accept: ACCEPT };
  const get = async (p) => {
    const r = await fetch(`https://${host}/v2/${repo}/${p}`, { headers });
    if (!r.ok) throw new Error(`${ref}: registry answered ${r.status}. Is the package published and public?`);
    return r;
  };
  let r = await get(`manifests/${pinned ?? tag}`);
  const digest = pinned ?? r.headers.get('docker-content-digest');
  let man = await r.json();
  if (man.manifests) {
    const pick = man.manifests.find((x) => x.platform?.os === 'linux' && x.platform?.architecture === 'amd64') ?? man.manifests[0];
    man = await (await get(`manifests/${pick.digest}`)).json();
  }
  return { ref, digest, layers: man.layers, get };
}

// Every version a package has published.
export async function listTags(from) { const img = await resolveImage(`${from}:latest`).catch(() => null), repo = from.replace(/^ghcr\.io\//, ''); if (img) return (await (await img.get('tags/list?n=1000')).json()).tags ?? [];
  const t = await fetch(`https://ghcr.io/token?scope=repository:${repo}:pull`); if (!t.ok) throw new Error(`${from}: the registry refused access (${t.status}). Is the package public?`);
  const r = await fetch(`https://ghcr.io/v2/${repo}/tags/list?n=1000`, { headers: { Authorization: `Bearer ${(await t.json()).token}` } }); if (!r.ok) throw new Error(`${from}: registry answered ${r.status}. Is the package published and public?`); return (await r.json()).tags ?? []; }

export async function extractImage(img, wanted, outDir, cacheDir) {
  fs.mkdirSync(cacheDir, { recursive: true }); fs.mkdirSync(outDir, { recursive: true });
  const prefix = wanted.replace(/^\/|\/$/g, '');
  for (const layer of img.layers) {
    if (/zstd/.test(layer.mediaType)) throw new Error(`${img.ref}: zstd layers are not supported, publish with gzip`);
    const file = path.join(cacheDir, layer.digest.replace(':', '-') + '.tgz');
    if (!fs.existsSync(file)) {
      const buf = Buffer.from(await (await img.get(`blobs/${layer.digest}`)).arrayBuffer());
      const sum = 'sha256:' + createHash('sha256').update(buf).digest('hex');
      if (sum !== layer.digest) throw new Error(`${img.ref}: layer ${layer.digest} arrived damaged`);
      fs.writeFileSync(file + '.part', buf); fs.renameSync(file + '.part', file);
    }
    // Relative names keep GNU tar on Windows from reading "E:" as a host name.
    const rel = path.relative(cacheDir, file);
    const names = execFileSync('tar', ['-tzf', rel], { cwd: cacheDir, encoding: 'utf8', maxBuffer: 1 << 26 })
      .split(/\r?\n/).filter((n) => n.replace(/^\.\//, '').startsWith(prefix + '/') && !n.endsWith('/'));
    if (!names.length) continue;
    const list = path.join(cacheDir, 'names.txt'); fs.writeFileSync(list, names.join('\n') + '\n');
    execFileSync('tar', ['-xzf', rel, '-C', path.relative(cacheDir, outDir).replaceAll('\\', '/'), '-T', 'names.txt'], { cwd: cacheDir });
    for (const n of names) { // a layer can also delete files that an earlier layer added
      const b = path.basename(n);
      if (b.startsWith('.wh.')) { const d = path.join(outDir, path.dirname(n)); fs.rmSync(path.join(d, b), { force: true }); fs.rmSync(path.join(d, b.slice(4)), { recursive: true, force: true }); }
    }
  }
  const found = path.join(outDir, prefix);
  if (!fs.existsSync(found)) throw new Error(`${img.ref}: no files under ${wanted}`);
  return found;
}
