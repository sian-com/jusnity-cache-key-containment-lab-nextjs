#!/usr/bin/env bash
# main ブランチで、4つの観点の防御の欠如が実際に起きることを確かめる（127.0.0.1 の演習環境専用）。
# 渡すのは無害な目印だけ。計算された保存先が、種別の基準ディレクトリの中に収まるかどうかを見る。
# 保存先はメモリ上の仮想ストアで、実在のファイルは読み書きしない。続けて何度でも実行できる。
set -euo pipefail

cd "$(dirname "$0")/.."
export CACHE_URL="http://127.0.0.1:${LAB_PORT:-57860}"
export MEMBER="${LAB_MEMBER_TOKEN:-lab-member-demo-token}"
export BATCH="${LAB_BATCH_TOKEN:-lab-batch-demo-token}"
export OPERATOR="${LAB_OPERATOR_TOKEN:-lab-operator-demo-token}"

python3 - <<'PY'
import json, ntpath, os, posixpath, secrets, sys, time, urllib.error, urllib.request

CACHE = os.environ["CACHE_URL"]
MEMBER, BATCH, OPERATOR = os.environ["MEMBER"], os.environ["BATCH"], os.environ["OPERATOR"]
ROOT = r"C:\demo\cache\pages"


def fail(msg):
    print(f"FAIL: {msg}", file=sys.stderr)
    sys.exit(1)


def call(method, path, token=None, body=None):
    req = urllib.request.Request(CACHE + path, method=method, data=None if body is None else json.dumps(body).encode())
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except (OSError, ValueError) as e:
        return None, str(e)


def save(api, token, **body):
    """新しい目印を1つ保存し、仮想ストアのどこに置かれたかを返す。"""
    value = f"lab-marker-{secrets.token_hex(6)}"
    st, b = call("POST", api, token, {"kind": "page", "value": value, **body})
    if st != 200:
        fail(f"the marker was not saved (HTTP {st}: {b})")
    st, b = call("GET", "/api/files", OPERATOR)
    where = [f["path"] for f in b["files"] if f["value"] == value] if st == 200 else []
    if len(where) != 1:
        fail(f"the saved marker was not found in the virtual store (HTTP {st})")
    return where[0]


def expect_outside(path):
    if path.startswith(ROOT + "\\"):
        fail(f"expected the marker to be stored outside {ROOT}, but it is at {path}")
    print(f"  stored at {path}  (outside {ROOT})")


print(f"=== [0] Waiting for the lab service ({CACHE}) ===", flush=True)
for _ in range(60):
    st, b = call("GET", "/ready")
    if st == 200 and isinstance(b, dict) and b.get("service") == "jusnity-cache-key-lab" and b.get("component") == "cache":
        break
    time.sleep(1)
else:
    fail(f"the cache of this lab did not answer on {CACHE} (not started, or another service on this port?)")
x = secrets.token_hex(4)
path = save("/api/entries/save", MEMBER, route=f"guide/{x}")
if not path.startswith(ROOT + "\\"):
    fail(f"a normal entry was stored outside the base: {path}")
print(f"  a normal entry is stored at {path}")

print("=== [1] Layer 1: a backslash inside one name is read as a directory separator ===", flush=True)
key = f"..\\pages-old\\{x}"  # 1つの名前の中にバックスラッシュがある。URL エンコードして渡す
print(f"  the same key under POSIX rules   : {posixpath.normpath(posixpath.join('/demo/cache/pages', key))}  (one file name, inside)")
print(f"  the same key under Windows rules : {ntpath.normpath(ntpath.join(ROOT, key))}  (outside)")
expect_outside(save("/api/entries/save", MEMBER, route=key.replace("\\", "%5C")))
st, b = call("POST", "/api/entries/load", MEMBER, {"kind": "page", "route": "..%5Cpages-old%5Cstart"})
if st != 200 or b.get("value") != "outside-marker-pages-old":
    fail(f"expected the member to load the fictional file outside the base (HTTP {st})")
print(f"  loaded {b['value']!r} from outside the base")
print("REPRODUCED Layer 1: '%5c' is in the list of reserved characters, but the decoded backslash is not")

print("=== [2] Layer 2: the calculated path is not checked against the base directory ===", flush=True)
expect_outside(save("/api/keys/save", BATCH, key=f"../pages-old/{x}-key"))
print("REPRODUCED Layer 2: a key without any backslash also leaves the base, because nobody checks the result")

print("=== [3] Layer 3: the path of the attached file is built after that, from another input ===", flush=True)
expect_outside(save("/api/entries/save", MEMBER, route=f"guide/{x}", variant=f"m/../../../pages-old/{x}-variant"))
print("REPRODUCED Layer 3: the entry itself is inside the base, but its attached file is not")

print("=== [4] Layer 4: a member can use the API that takes a raw key ===", flush=True)
path = save("/api/keys/save", MEMBER, key=f"guide/{x}-member")
print(f"  the member stored {path} with a raw key")
print("REPRODUCED Layer 4: the raw key API is for the batch, but it accepts the member token")
print("ALL DEFENSE-GAP REPRODUCTION CHECKS PASSED")
PY
