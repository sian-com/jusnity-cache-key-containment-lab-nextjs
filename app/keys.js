// ルート（"/" 区切り。区切りごとに URL エンコード済み）から、キャッシュのキーを作る。
import { HttpError } from './http.js';

// 値の中にあると、キーの区切りや別の意味に読まれる文字。% で始まるものは、エンコード済みの形
const RESERVED = ['/', '#', '?', '%2f', '%23', '%3f', '%5c'];

// RESERVED に当たる部分だけを URL エンコードして、ただの文字にする
export function neutralize(value) {
  let out = '';
  for (let i = 0; i < value.length; ) {
    const hit = RESERVED.find((r) => value.slice(i, i + r.length).toLowerCase() === r);
    out += hit ? encodeURIComponent(value.slice(i, i + hit.length)) : value[i];
    i += hit ? hit.length : 1;
  }
  return out;
}

export function keyFromRoute(route) {
  const segments = route.split('/').filter((s) => s !== '');
  if (segments.length === 0) throw new HttpError(400, 'bad_route');
  try {
    return segments.map((s) => neutralize(decodeURIComponent(s))).join('/');
  } catch {
    throw new HttpError(400, 'bad_route');
  }
}
