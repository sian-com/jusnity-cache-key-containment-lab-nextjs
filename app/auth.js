// 教材用の固定トークンで、呼び出した人の役割を決める。
import { HttpError } from './http.js';

const ROLE_OF = new Map();
for (const [role, env] of [
  ['member', 'LAB_MEMBER_TOKEN'], // 画面の利用者
  ['batch', 'LAB_BATCH_TOKEN'], // 事前生成バッチ
  ['operator', 'LAB_OPERATOR_TOKEN'], // 運用者
]) {
  const token = process.env[env];
  if (!token || ROLE_OF.has(token)) {
    console.error(`${env} must be set, and must differ from the other tokens`);
    process.exit(1);
  }
  ROLE_OF.set(token, role);
}

export function requireRole(req, allowed) {
  const [, token] = /^Bearer (\S+)$/.exec(req.headers.authorization ?? '') ?? [];
  const role = ROLE_OF.get(token);
  if (!role) throw new HttpError(401, 'unauthorized');
  if (!allowed.includes(role)) throw new HttpError(403, 'forbidden');
  return role;
}
