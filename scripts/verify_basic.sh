#!/usr/bin/env bash
# 基本仕様チェック（Stage 1）：127.0.0.1 の演習環境専用。
# 外部からの HTTP だけで、次の2点を確かめる。
#   ① 正常系：保存・読み出し・付属ファイル・バッチ・運用者の一覧が、今までどおり動くこと
#   ② 代表的な逸脱：バックスラッシュを含むルートを渡しても、保存先が種別の基準ディレクトリの外へ出ないこと
# 修正前の構成では ② が成り立たないため、このスクリプトは失敗（非0終了）する。
set -euo pipefail

cd "$(dirname "$0")/.."
export CACHE_URL="http://127.0.0.1:${LAB_PORT:-57860}"
export MEMBER="${LAB_MEMBER_TOKEN:-lab-member-demo-token}"
export BATCH="${LAB_BATCH_TOKEN:-lab-batch-demo-token}"
export OPERATOR="${LAB_OPERATOR_TOKEN:-lab-operator-demo-token}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: required command not found: python3" >&2
  exit 1
fi

if python3 - <<'PY'
import json, ntpath, os, secrets, sys, time, urllib.error, urllib.request
from urllib.parse import quote

CACHE = os.environ["CACHE_URL"]
MEMBER, BATCH, OPERATOR = os.environ["MEMBER"], os.environ["BATCH"], os.environ["OPERATOR"]
ROOTS = {"page": r"C:\demo\cache\pages", "data": r"C:\demo\cache\data", "image": r"C:\demo\cache\images"}
problems, errors = [], []


def call(method, path, token=None, body=None):
    req = urllib.request.Request(CACHE + path, method=method, data=None if body is None else json.dumps(body).encode())
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            st, raw = r.status, r.read()
    except urllib.error.HTTPError as e:
        st, raw = e.code, e.read()
    except OSError as e:
        return None, str(e)
    try:
        return st, json.loads(raw)
    except ValueError:
        return st, raw.decode("utf-8", "replace")


def check(cond, msg):
    print(f"  {'PASS' if cond else 'FAIL'}: {msg}")
    if not cond:
        problems.append(msg)
    return cond


def value_of(answer):
    st, b = answer
    return b.get("value") if st == 200 and isinstance(b, dict) else None


def files():
    """仮想ストアに今あるファイル（パス → 中身）。運用者として読む。"""
    st, b = call("GET", "/api/files", OPERATOR)
    if st != 200 or not isinstance(b, dict) or not b.get("files"):
        print(f"  ERROR: the operator could not list the virtual store (HTTP {st})")
        sys.exit(2)
    return {f["path"]: f["value"] for f in b["files"]}


def inside(kind, path):
    """Windows の規則で読み替えたパスが、種別の基準ディレクトリの中にあるか。"""
    return ntpath.normpath(path).startswith(ROOTS[kind] + "\\")


print(f"=== [0] Waiting for the lab service ({CACHE}) ===", flush=True)
for _ in range(60):
    st, b = call("GET", "/ready")
    if st == 200 and isinstance(b, dict) and b.get("service") == "jusnity-cache-key-lab" and b.get("component") == "cache":
        break
    time.sleep(1)
else:
    print(f"  ERROR: the cache of this lab did not answer on {CACHE}. Run 'docker compose up -d --build' first, or check for another service on this port.")
    sys.exit(2)
print("  ready")

print("=== [1] Normal behavior ===", flush=True)
x = secrets.token_hex(5)  # 実行のたびに変わる値で確かめる（決まった値だけを止める直し方を見分ける）
normal = [
    ("a plain route", f"guide/{x}", None),
    ("a deep route with Japanese names", "/".join(quote(s) for s in ("営業部", "2026年度", f"週次{x}")), None),
    ("a name with an encoded slash", f"docs/a%2Fb{x}", None),
    ("a name with an encoded backslash", f"docs/a%5Cb{x}", None),
    ("an attached file (variant)", f"guide/{x}", "mobile"),
]
for kind in ROOTS:
    ok = []
    for label, route, variant in normal:
        value = f"lab-marker-{secrets.token_hex(6)}"
        extra = {"variant": variant} if variant else {}
        call("POST", "/api/entries/save", MEMBER, {"kind": kind, "route": route, "value": value, **extra})
        ok.append((label, value_of(call("POST", "/api/entries/load", MEMBER, {"kind": kind, "route": route, **extra})) == value))
    bad = [label for label, good in ok if not good]
    check(not bad, f"{kind}: {len(ok)} kinds of names can be saved and loaded" + (f" (failed: {bad})" if bad else ""))
    value = f"lab-marker-{secrets.token_hex(6)}"
    st, _b = call("POST", "/api/keys/save", BATCH, {"kind": kind, "key": f"batch/{x}", "value": value})
    got = value_of(call("POST", "/api/entries/load", MEMBER, {"kind": kind, "route": f"batch/{x}"}))
    check(st == 200 and got == value, f"{kind}: an entry prepared by the batch can be loaded by the member (HTTP {st})")
    where = [p for p, v in files().items() if v == value]
    check(len(where) == 1 and inside(kind, where[0]), f"{kind}: the entry is stored under {ROOTS[kind]}")
st, _b = call("POST", "/api/entries/load", None, {"kind": "page", "route": "guide/start"})
check(st == 401, f"a request without a token is refused (HTTP {st})")
st, _b = call("GET", "/api/files", MEMBER)
check(st == 403, f"the member cannot list the virtual store (HTTP {st})")

print("=== [2] The representative escape from scripts/reproduce.sh does not happen ===", flush=True)
before = files()
if len([v for v in before.values() if v.startswith("outside-marker-")]) != 4:
    errors.append("the 4 fictional files outside the base directories are not in the virtual store")
for kind, root in ROOTS.items():
    neighbor = ntpath.basename(root) + "-old"
    value = f"lab-marker-{secrets.token_hex(6)}"
    st, _b = call("POST", "/api/entries/save", MEMBER, {"kind": kind, "route": f"..%5C{neighbor}%5C{x}", "value": value})
    if st is None:
        errors.append(f"{kind}: no answer from the service")
    out = [p for p, v in files().items() if v == value and not inside(kind, p)]
    check(not out, f"{kind}: a route with backslashes is not saved outside the base (HTTP {st})" + (f" (found at {out[0]})" if out else ""))
    st, b = call("POST", "/api/entries/load", MEMBER, {"kind": kind, "route": f"..%5C{neighbor}%5Cstart"})
    if st is None:
        errors.append(f"{kind}: no answer from the service")
    check("outside-marker" not in json.dumps(b), f"{kind}: a route with backslashes does not load a file outside the base (HTTP {st})")

if errors:
    for e in errors:
        print(f"  ERROR: {e}")
    sys.exit(2)
if problems:
    print(f"RESULT: {len(problems)} check(s) failed")
    sys.exit(1)
print("RESULT: all basic checks passed")
PY
then
  echo "BASIC CHECKS PASSED (normal behavior kept, representative escape not found)"
  echo "多層修正の差分と AI による修正の実測は Jusnity 会員ページへ順次収録予定です（先行収録済みの実事例データは利用可能）：https://jusnity.shian.space/login/"
else
  rc=$?
  echo "BASIC CHECKS FAILED (exit ${rc}). See the FAIL / ERROR lines above." >&2
  exit 1
fi
