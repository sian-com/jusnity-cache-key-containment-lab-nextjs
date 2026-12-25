// 仮想ストア：Windows のファイル置き場の代わり。メモリ上の Map だけで、実在のファイルは読み書きしない。
// Windows と同じ規則（path.win32）でパスを読み替えてから、渡された場所にそのまま置く。
// 「どこに置いてよいか」は知らない。それを決めるのは、呼び出す側（cache）の責任。
import path from 'node:path';
import { HttpError, serve, text } from './http.js';

const files = new Map();

function locate(name) {
  if (!path.win32.isAbsolute(name)) throw new HttpError(400, 'not_absolute');
  return path.win32.normalize(name);
}

// キャッシュの基準ディレクトリの外に最初からある、架空のファイル（中身は無害な目印だけ）
for (const [name, value] of [
  ['C:\\demo\\cache\\pages-old\\start.json', 'outside-marker-pages-old'],
  ['C:\\demo\\cache\\data-old\\start.json', 'outside-marker-data-old'],
  ['C:\\demo\\cache\\images-old\\start.json', 'outside-marker-images-old'],
  ['C:\\demo\\build\\note.json', 'outside-marker-build-note'],
]) {
  files.set(locate(name), value);
}

serve({
  'GET /ready': () => ({ service: 'jusnity-cache-key-lab', component: 'store' }),
  'GET /files': () => ({ files: [...files].map(([name, value]) => ({ path: name, value })) }),
  'POST /files': async ({ readBody }) => {
    const body = await readBody();
    const name = locate(text(body, 'path', 2000));
    files.set(name, text(body, 'value', 200));
    return { path: name };
  },
  'POST /files/read': async ({ readBody }) => {
    const name = locate(text(await readBody(), 'path', 2000));
    if (!files.has(name)) throw new HttpError(404, 'not_found');
    return { path: name, value: files.get(name) };
  },
});
