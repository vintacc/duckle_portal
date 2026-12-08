#!/usr/bin/env bash
# Modified by Ethica System for DataPlatform
# End-to-end check of the web backend's workspace_git_* commands, schema autodetect and the
# server policy, through the HTTP API. Needs git, curl and a duckdb CLI.
#   RUNNER=target/release/duckle-runner DUCKLE_DUCKDB_BIN=$(command -v duckdb) scripts/dp-web-check.sh
set -u
RUNNER=${RUNNER:-target/release/duckle-runner}
DUCKDB=${DUCKLE_DUCKDB_BIN:-$(command -v duckdb)}
PORT=${PORT:-18080}; PORT2=$((PORT + 1))
T=$(mktemp -d); TOKEN=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
PIDS=""; FAIL=0
trap 'kill $PIDS 2>/dev/null; rm -rf "$T"' EXIT
ok()   { printf 'PASS  %s\n' "$1"; }
bad()  { printf 'FAIL  %s\n      %s\n' "$1" "$2"; FAIL=1; }
# check <name> <haystack> <needle>: the needle must appear in the haystack.
has()  { case "$2" in *"$3"*) ok "$1";; *) bad "$1" "wanted '$3' in: $2";; esac; }
lacks(){ case "$2" in *"$3"*) bad "$1" "did not want '$3' in: $2";; *) ok "$1";; esac; }
# api <port> <bearer> <path> <json>: prints "<http code> <body>".
api()  { curl -s -o "$T/body" -w '%{http_code}' -X POST -H "Authorization: Bearer $2" \
           -H 'Content-Type: application/json' -d "$4" "http://127.0.0.1:$1$3"; printf ' '; cat "$T/body"; }
g()    { git -C "$1" -c user.name=t -c user.email=t@t "${@:2}"; }

# --- fixture: a bare remote, the server's workspace cloned from it, one pipeline + one CSV
git init -q --bare -b main "$T/remote.git"
git clone -q "$T/remote.git" "$T/ws" 2>/dev/null
mkdir -p "$T/ws/pipelines" "$T/ws/data" "$T/dist"
echo '{"nodes":[],"edges":[]}' > "$T/ws/pipelines/p.json"
printf 'id,name,score\n1,ann,9.5\n2,bob,7.25\n' > "$T/ws/data/people.csv"
g "$T/ws" add -A; g "$T/ws" commit -qm init; g "$T/ws" push -q -u origin main
git config --global --get user.email >/dev/null || { git config --global user.email dp@example.invalid; git config --global user.name dp; }
# a second repo the client will try to point the server at
git init -q -b decoy "$T/other"; g "$T/other" commit -q --allow-empty -m decoy

start() { # start <port> [env...]
  env "${@:2}" DUCKLE_DUCKDB_BIN="$DUCKDB" "$RUNNER" web --dist "$T/dist" --host 127.0.0.1 --port "$1" \
    --workspace "$T/ws" --token "$TOKEN" >"$T/runner$1.log" 2>&1 &
  PIDS="$PIDS $!"
  for _ in $(seq 50); do curl -s -o /dev/null "http://127.0.0.1:$1/" && return 0; sleep 0.2; done
  echo "runner on $1 did not start:"; cat "$T/runner$1.log"; exit 2
}
start "$PORT"

# --- git
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_status '{}')
has "git status: initialized, branch main" "$r" '"branch":"main"'
echo "edit" > "$T/ws/notes.txt"
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_status '{}'); has "git status: sees the edited file" "$r" notes.txt
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_commit '{"message":"web commit"}'); has "git commit" "$r" '200 '
has "commit is in the workspace log" "$(g "$T/ws" log --oneline)" 'web commit'
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_push '{}'); has "git push" "$r" '200 '
has "push reached the bare repo" "$(git --git-dir="$T/remote.git" log --oneline main)" 'web commit'
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_branches '{}'); has "git branches" "$r" '"main"'
git clone -q "$T/remote.git" "$T/ws2"; echo "more" > "$T/ws2/from-elsewhere.txt"
g "$T/ws2" add -A; g "$T/ws2" commit -qm elsewhere; g "$T/ws2" push -q
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_pull '{}'); has "git pull" "$r" '200 '
[ -f "$T/ws/from-elsewhere.txt" ] && ok "pull brought the remote file" || bad "pull brought the remote file" "missing"

# --- .git is never writable from the editor (hooks would run commands on the server)
r=$(api $PORT "$TOKEN" /api/fs/write "{\"path\":\"$T/ws/.git/hooks/post-commit\",\"content\":\"#!/bin/sh\"}")
has "write into .git refused" "$r" '403'
[ ! -e "$T/ws/.git/hooks/post-commit" ] && ok "no hook written" || bad "no hook written" "file exists"
r=$(api $PORT "$TOKEN" /api/fs/write "{\"path\":\"$T/ws/notes2.txt\",\"content\":\"x\"}")
has "normal write still works" "$r" '200'

# --- autodetect: the editor on the web calls /api/inspect (frontend/src/tauri-bridge.ts)
r=$(api $PORT "$TOKEN" /api/inspect "{\"format\":\"csv\",\"options\":{\"path\":\"$T/ws/data/people.csv\",\"hasHeader\":true,\"delimiter\":\",\"}}")
has "autodetect csv (/api/inspect)" "$r" '"name"'; echo "      $r" | cut -c1-300
r=$(api $PORT "$TOKEN" /api/cmd/autodetect_schema '{}'); echo "      autodetect_schema via /api/cmd: ${r%% *} (expected 404: not implemented, /api/inspect serves it)"

# --- a client-sent workspace_path is ignored
r=$(api $PORT "$TOKEN" /api/cmd/workspace_git_status "{\"workspacePath\":\"$T/other\"}")
has "workspacePath ignored on status (still main)" "$r" '"branch":"main"'; lacks "decoy branch not reported" "$r" decoy
api $PORT "$TOKEN" /api/cmd/workspace_git_commit "{\"workspacePath\":\"$T/other\",\"message\":\"must not land\"}" >/dev/null
lacks "workspacePath ignored on commit (decoy repo untouched)" "$(g "$T/other" log --oneline)" 'must not land'

# --- roles: an operator key may commit but not rewire the repo
OPKEY=$("$RUNNER" console key-add op --role operator --workspace "$T/ws" 2>&1 | grep -o 'dk_[A-Za-z0-9_-]*\|duckle_[A-Za-z0-9_-]*' | head -1)
if [ -z "$OPKEY" ]; then bad "operator key" "could not mint one: $("$RUNNER" console key-add op2 --role operator --workspace "$T/ws" 2>&1 | head -3)"; else
  r=$(api $PORT "$OPKEY" /api/cmd/workspace_git_status '{}');  has "operator: status allowed" "$r" '200 '
  r=$(api $PORT "$OPKEY" /api/cmd/workspace_git_init '{}');    has "operator: init refused" "$r" '403 '
  r=$(api $PORT "$OPKEY" /api/cmd/workspace_git_remote_set '{"url":"https://x/y.git"}'); has "operator: remote_set refused" "$r" '403 '
  r=$(api $PORT "$OPKEY" /api/cmd/workspace_git_branch_checkout '{"name":"x"}'); has "operator: branch_checkout refused" "$r" '403 '
fi
r=$(api $PORT "" /api/cmd/workspace_git_status '{}'); has "no credential: refused" "$r" '401 '

# --- policy: the same code.shell pipeline runs on a server with no policy, and is refused with one
PIPE="{\"pipeline\":{\"nodes\":[{\"id\":\"sh\",\"position\":{\"x\":0,\"y\":0},\"data\":{\"label\":\"sh\",\"componentId\":\"code.shell\",\"properties\":{\"command\":\"echo hi\"}}},{\"id\":\"k\",\"position\":{\"x\":0,\"y\":0},\"data\":{\"label\":\"k\",\"componentId\":\"snk.csv\",\"properties\":{\"path\":\"$T/out.csv\",\"hasHeader\":true}}}],\"edges\":[{\"id\":\"e\",\"source\":\"sh\",\"target\":\"k\",\"data\":{\"connectionType\":\"main\"}}]}}"
r=$(api $PORT "$TOKEN" /api/cmd/run_pipeline "$PIPE"); has "no policy: code.shell runs" "$r" '"status":"ok"'
printf 'mode: enforce\ncomponents:\n  deny:\n    - code.shell\n' > "$T/policy.yaml"
start "$PORT2" DUCKLE_POLICY_FILE="$T/policy.yaml"
rm -f "$T/out.csv"
r=$(api $PORT2 "$TOKEN" /api/cmd/run_pipeline "$PIPE"); has "policy deny: code.shell refused" "$r" 'policy'
has "policy deny: status is error" "$r" '"status":"error"'
[ -f "$T/out.csv" ] && bad "policy deny: nothing written" "out.csv exists" || ok "policy deny: nothing written"
echo "      $r" | cut -c1-400

[ $FAIL = 0 ] && echo "ALL OK" || echo "FAILED"
exit $FAIL
