// JSON だけを扱う小さな HTTP サーバー（外部のライブラリは使わない）。
import http from 'node:http';

export class HttpError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

const MAX_BODY = 10_000;

async function readJson(req) {
  let raw = '';
  req.setEncoding('utf8');
  for await (const chunk of req) {
    raw += chunk;
    if (raw.length > MAX_BODY) throw new HttpError(413, 'too_large');
  }
  let body = null;
  try {
    body = JSON.parse(raw);
  } catch {
    // 下でまとめて 400 にする
  }
  if (typeof body !== 'object' || body === null || Array.isArray(body)) throw new HttpError(400, 'bad_json');
  return body;
}

// routes は { 'POST /path': async ({ req, url, readBody }) => 応答 }
export function serve(routes) {
  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://lab.invalid');
    let status = 200;
    let payload;
    try {
      const handler = routes[`${req.method} ${url.pathname}`];
      if (!handler) throw new HttpError(404, 'no_route');
      payload = await handler({ req, url, readBody: () => readJson(req) });
    } catch (e) {
      status = e instanceof HttpError ? e.status : 500;
      payload = { error: e instanceof HttpError ? e.code : 'internal_error' };
      if (status === 500) console.error(`${req.method} ${url.pathname}: ${e.message}`);
    }
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify(payload));
  });
  server.listen(8000, '0.0.0.0');
}

export function text(body, name, max) {
  const value = body[name];
  if (typeof value !== 'string' || value.length === 0 || value.length > max) throw new HttpError(400, `bad_${name}`);
  return value;
}
