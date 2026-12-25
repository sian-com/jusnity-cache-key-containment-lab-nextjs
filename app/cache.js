// 架空のキャッシュ保存サービス。受け取った目印（value）を、仮想ストアへ保存する・仮想ストアから読む。
import { requireRole } from './auth.js';
import { HttpError, serve, text } from './http.js';
import { keyFromRoute } from './keys.js';
import { entryPath, ROOTS, variantPath } from './paths.js';

const STORE = process.env.STORE_URL;

async function store(method, path, body) {
  const r = await fetch(STORE + path, {
    method,
    headers: { 'Content-Type': 'application/json' },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(5000),
  });
  if (r.status === 404) return null;
  if (!r.ok) throw new HttpError(502, 'store_error');
  return r.json();
}

function kindOf(body) {
  if (!Object.hasOwn(ROOTS, body.kind)) throw new HttpError(400, 'bad_kind');
  return body.kind;
}

// 保存と読み出しは、必ずこの1か所で保存先を決める
function fileOf(kind, key, variant) {
  const file = entryPath(kind, key);
  return variant === undefined ? file : variantPath(file, variant);
}

const variantOf = (body) => (body.variant === undefined ? undefined : text(body, 'variant', 200));

async function save(kind, key, variant, value) {
  await store('POST', '/files', { path: fileOf(kind, key, variant), value });
  return { saved: true, kind, key };
}

async function load(kind, key, variant) {
  const found = await store('POST', '/files/read', { path: fileOf(kind, key, variant) });
  if (!found) throw new HttpError(404, 'not_found');
  return { kind, key, value: found.value };
}

// 起動時に、架空の項目を1つずつ入れておく
for (const kind of Object.keys(ROOTS)) await save(kind, keyFromRoute('guide/start'), undefined, `demo-${kind}-start`);

serve({
  'GET /ready': async () => {
    const s = await store('GET', '/ready');
    if (s?.component !== 'store') throw new HttpError(503, 'store_not_ready');
    return { service: 'jusnity-cache-key-lab', component: 'cache', seed: 'cache-key-v1' };
  },

  // 画面の利用者：ルートで指定する。キーはこのサービスが作る
  'POST /api/entries/save': async ({ req, readBody }) => {
    requireRole(req, ['member']);
    const body = await readBody();
    return save(kindOf(body), keyFromRoute(text(body, 'route', 500)), variantOf(body), text(body, 'value', 200));
  },
  'POST /api/entries/load': async ({ req, readBody }) => {
    requireRole(req, ['member']);
    const body = await readBody();
    return load(kindOf(body), keyFromRoute(text(body, 'route', 500)), variantOf(body));
  },

  // 事前生成バッチ：組み立て済みのキーをそのまま指定する
  'POST /api/keys/save': async ({ req, readBody }) => {
    requireRole(req, ['batch', 'member']);
    const body = await readBody();
    return save(kindOf(body), text(body, 'key', 500), variantOf(body), text(body, 'value', 200));
  },
  'POST /api/keys/load': async ({ req, readBody }) => {
    requireRole(req, ['batch', 'member']);
    const body = await readBody();
    return load(kindOf(body), text(body, 'key', 500), variantOf(body));
  },

  // 運用者：仮想ストアに今あるファイルの一覧（保存先の確認用）
  'GET /api/files': async ({ req }) => {
    requireRole(req, ['operator']);
    return store('GET', '/files');
  },
});
