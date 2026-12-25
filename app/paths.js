// キーから、保存先のパスを計算する。このサービスは Windows で動く想定なので、
// コンテナ（Linux）の上でも、Windows の規則（path.win32）で計算する。
import path from 'node:path';

const { win32 } = path;

// 種別ごとの基準ディレクトリ。その種別の項目は、必ずこの中に置く
export const ROOTS = {
  page: 'C:\\demo\\cache\\pages',
  data: 'C:\\demo\\cache\\data',
  image: 'C:\\demo\\cache\\images',
};

const EXT = '.json';

export function entryPath(kind, key) {
  return win32.join(ROOTS[kind], key + EXT);
}

// 付属ファイル（表示の種類ごとの控え）：本体と同じ場所に「本体の名前.variant.json」で置く
export function variantPath(entryFile, variant) {
  return `${entryFile.slice(0, -EXT.length)}.${variant}${EXT}`;
}
