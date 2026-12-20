# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034 # run.sh sets the inputs and cleanup reads the pids

write_legacy_config() {
  cat >"$state/config.yaml" <<EOF
host: 127.0.0.1
port: $api_port
auth-dir: $state/auth
api-keys:
  - $ikey
remote-management:
  allow-remote: true
  secret-key: $mkey
  disable-control-panel: false
  disable-auto-update-panel: true
debug: false
logging-to-file: true
usage-statistics-enabled: false
management: null
# Test only: trust loopback forwarded headers so a request can pose as a tailnet client.
trusted-proxies:
  - 127.0.0.1
openai-compatibility:
  - name: dummy
    base-url: http://127.0.0.1:$upstream_port/v1
    api-key-entries:
      - api-key: dummy-upstream-key
    models:
      - name: up
        alias: $model
EOF
  chmod 600 "$state/config.yaml"
}

start_cpa() {
  (cd "$state" && MANAGEMENT_STATIC_PATH=$panel exec setsid "$cpa" --config "$state/config.yaml") \
    >"$out/cpa-$1.log" 2>&1 &
  cpa_pid=$!
  if ! wait_http "http://127.0.0.1:$api_port/healthz"; then
    fail "CPA ($1) did not start; see $out/cpa-$1.log"
    return 1
  fi
}

stop_cpa() {
  stop_pid "$cpa_pid"
  cpa_pid=
}

run_pre_start() {
  PATH=$unit_path CLIPROXY_CONFIG=$1 CLIPROXY_MANAGEMENT_KEY=$mkey "$pre_start" >"$out/$2.log" 2>&1
}

yq_is() {
  local want=$1
  shift
  [[ $("$yq" "$@") == "$want" ]]
}

fresh_config_checks() {
  local fresh=$run/fresh/config.yaml
  section "preStart on a missing config"
  mkdir -p "$run/fresh"
  check "preStart writes a fresh config (exit 0)" run_pre_start "$fresh" pre-start-fresh
  check "fresh config: management allow-remote is false" yq_is false '.management."allow-remote"' "$fresh"
  check "fresh config: file logging is off" yq_is false '.observability.logs."logging-to-file"' "$fresh"
  check "fresh config: routing is round-robin" yq_is round-robin '.routing.strategy' "$fresh"
  prod_api_port=$("$yq" '.server.port' "$fresh")
}

same_config_values() {
  local actual=$1 expected=$2
  "$yq" -o=json -I=0 'sort_keys(..)' "$actual" >"$out/config-actual.json" &&
    "$yq" -o=json -I=0 'sort_keys(..)' "$expected" >"$out/config-expected.json" &&
    cmp -s "$out/config-actual.json" "$out/config-expected.json"
}

timestamped_backup() {
  [[ $1 =~ \.pre-v8\.[0-9]{8}T[0-9]{6}\.[0-9]{9}Z$ ]]
}

pre_start_fails() { ! run_pre_start "$@"; }

migration_fixture_checks() {
  local config=$run/migration/config.yaml backup
  local -a backups
  section "legacy migration preserves operator values"
  mkdir -p "$run/migration"
  cp "$here/legacy.yaml" "$config"
  check "legacy fixture migrates (exit 0)" run_pre_start "$config" pre-start-fixture
  check "all operator values match the expected v8 config" same_config_values "$config" "$here/v8.yaml"
  check "unknown setting retained as a comment" grep -q '^# obsolete-operator-setting: preserved-in-comments$' "$config"
  backups=("$config".pre-v8.*)
  check "one timestamped backup exists" test "${#backups[@]}" -eq 1
  backup=${backups[0]}
  check "backup has a UTC timestamp" timestamped_backup "$backup"
  check "backup preserves the original bytes" cmp -s "$here/legacy.yaml" "$backup"
  check "backup is private" test "$(stat -c %a "$backup")" = 600
  check "migrated config is private" test "$(stat -c %a "$config")" = 600
  cp "$config" "$run/migration/once.yaml"
  check "second preStart succeeds" run_pre_start "$config" pre-start-fixture-again
  check "second preStart leaves the config byte-for-byte unchanged" cmp -s "$config" "$run/migration/once.yaml"
  backups=("$config".pre-v8.*)
  check "second preStart creates no extra backup" test "${#backups[@]}" -eq 1
  check "second preStart leaves the backup intact" cmp -s "$here/legacy.yaml" "$backup"

  section "legacy migration tolerates what CPA tolerates"
  config=$run/tolerant/config.yaml
  mkdir -p "$run/tolerant"
  cp "$here/legacy.yaml" "$config"
  "$yq" -i '."claude-api-key" = [null] + ."claude-api-key" | ."claude-api-key"[1]."retired-setting" = true' "$config"
  check "null list entry and unknown nested field migrate (exit 0)" run_pre_start "$config" pre-start-tolerant
  check "the credential beside them survives" yq_is dummy-claude-key '."api-keys".claude[].keys[]."api-key"' "$config"

  section "a config that cannot convert leaves no backup"
  config=$run/broken/config.yaml
  mkdir -p "$run/broken"
  printf 'api-keys: [dummy]\nport: {not: a-port}\n' > "$config"
  cp "$config" "$run/broken.yaml"
  check "preStart fails on an unconvertible config" pre_start_fails "$config" pre-start-broken
  check "the unconvertible config is untouched" cmp -s "$run/broken.yaml" "$config"
  backups=("$config".pre-v8.*)
  check "no backup is written for it" test ! -e "${backups[0]}"

  section "preStart on a v8 config"
  config=$run/v8/config.yaml
  mkdir -p "$run/v8"
  cp "$here/v8.yaml" "$config"
  check "v8 fixture passes preStart (exit 0)" run_pre_start "$config" pre-start-v8
  check "v8 fixture values are unchanged" same_config_values "$config" "$here/v8.yaml"
  backups=("$config".pre-v8.*)
  check "v8 fixture creates no backup" test ! -e "${backups[0]}"

  section "migration failure preserves the original"
  config=$run/no-backup/config.yaml
  mkdir -p "$run/no-backup"
  cp "$here/legacy.yaml" "$config"
  chmod 500 "$run/no-backup"
  check "preStart fails when the backup cannot be written" pre_start_fails "$config" pre-start-no-backup
  check "backup failure leaves the original bytes untouched" cmp -s "$here/legacy.yaml" "$config"
  chmod 700 "$run/no-backup"
  "$yq" -i '."config-version" = 9' "$config"
  cp "$config" "$run/unsupported.yaml"
  check "preStart refuses an unsupported config version" pre_start_fails "$config" pre-start-unsupported
  check "unsupported version is left untouched" cmp -s "$run/unsupported.yaml" "$config"
}

legacy_config_checks() {
  local config=$state/config.yaml
  section "preStart on a legacy config"
  write_legacy_config
  "$yq" -i 'del(.management)' "$config"
  if start_cpa control; then
    curl -s -o /dev/null -H "Authorization: Bearer $mkey" "http://127.0.0.1:$api_port/v0/management/config"
    stop_cpa
    check "control: without preStart, file logging writes main.log" has_main_log "$state"
  fi
  rm -rf "$state/logs" "$state/auth/logs"
  write_legacy_config

  check "preStart migrates the legacy config (exit 0)" run_pre_start "$config" pre-start-legacy
  local -a backups=("$config".pre-v8.*)
  check "timestamped pre-v8 backup written" test -e "${backups[0]}"
  check "legacy config: management allow-remote is false" yq_is false '.management."allow-remote"' "$config"
  check "legacy config: top-level logging-to-file removed" yq_is false 'has("logging-to-file")' "$config"
  check "legacy config: observability file logging is off" yq_is false '.observability.logs."logging-to-file"' "$config"
}

direct_checks() {
  local api=http://127.0.0.1:$api_port
  section "CPA direct (loopback, as sera calls it)"
  start_cpa main || return 1
  expect_http 403 "forwarded tailnet client refused by allow-remote=false" -H "Authorization: Bearer $mkey" -H "X-Forwarded-For: 100.64.0.9" "$api/v0/management/auth-files"
  expect_http 200 "loopback GET /v0/management/auth-files" -H "Authorization: Bearer $mkey" "$api/v0/management/auth-files"
  expect_http "200 400" "loopback POST /v0/management/api-call (key accepted)" -X POST -H "Authorization: Bearer $mkey" -H "Content-Type: application/json" -d "{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$upstream_port/v1/models\"}" "$api/v0/management/api-call"
  expect_http 200 "loopback GET /management.html" "$api/management.html"
  ws_upgrade "$api/v1/tunnel?$tunnel_query"
  check "CPA itself upgrades /v1/tunnel with the inference key" grep -q "^HTTP/1.1 101" "$out/ws-headers"
  expect_http "400 422 500 502 503" "CPA itself routes POST /v1/decisions with the inference key" -X POST -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d '{}' "$api/v1/decisions"
}

write_nginx_conf() {
  local conf=$run/nginx/nginx.conf listen port spare
  local -a edits=(-e "s/127\.0\.0\.1:$prod_api_port;/127.0.0.1:$api_port;/g")
  mkdir -p "$run/nginx/logs" "$run/nginx/tmp"
  while read -r listen; do
    if [[ ! $listen =~ ^listen\ 127\.0\.0\.1:([0-9]+)(\ default_server)?\;$ ]]; then
      fail "nginx.conf has a listen the test cannot remap: $listen"
      return 1
    fi
    port=${BASH_REMATCH[1]}
    case $port in
    "$front_port") spare=$test_front_port ;;
    "$admin_port") spare=$test_admin_port ;;
    *) spare=$(free_ports 1) ;;
    esac
    edits+=(-e "s/listen 127\.0\.0\.1:$port\b/listen 127.0.0.1:$spare/")
  done < <(grep -oE 'listen [^;]+;' "$nginx_conf" | sort -u)
  edits+=(
    -e "s#^pid .*#pid $run/nginx/nginx.pid;#"
    -e "s#^http {#http {\n    client_body_temp_path $run/nginx/tmp/body;\n    proxy_temp_path $run/nginx/tmp/proxy;\n    fastcgi_temp_path $run/nginx/tmp/fastcgi;\n    uwsgi_temp_path $run/nginx/tmp/uwsgi;\n    scgi_temp_path $run/nginx/tmp/scgi;#"
  )
  sed "${edits[@]}" "$nginx_conf" >"$conf"
  diff "$nginx_conf" "$conf" >"$out/nginx-conf.diff"
  return 0
}

start_nginx() {
  local conf=$run/nginx/nginx.conf
  section "nginx fronts"
  check "fronts proxy to the port preStart gives CPA ($prod_api_port)" grep -q "proxy_pass http://127.0.0.1:$prod_api_port;" "$nginx_conf"
  write_nginx_conf || return 1
  check "nginx -t accepts the generated config" "$nginx" -t -q -p "$run/nginx" -e stderr -c "$conf"
  "$nginx" -p "$run/nginx" -e stderr -c "$conf" >"$out/nginx.log" 2>&1 &
  nginx_pid=$!
  check "nginx serves the models front" wait_http "http://127.0.0.1:$test_front_port/healthz"
}

ws_upgrade() {
  curl -s --path-as-is -D "$out/ws-headers" -o /dev/null --max-time 3 -H "Authorization: Bearer $ikey" \
    -H "OpenAI-Beta: responses_websockets=2026-02-06" -H "Connection: Upgrade" -H "Upgrade: websocket" \
    -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
    -H "Sec-WebSocket-Extensions: permessage-deflate; client_max_window_bits" "$1"
}

stream_check() {
  local name=$1 path=$2 rc
  "$python" -I "$here/stream_probe.py" "$test_front_port" "$path" "$model" "$ikey" >"$out/stream-$name.txt" 2>&1
  rc=$?
  if ((rc == 0)); then pass "$name SSE streams incrementally on $path"; else fail "$name SSE on $path (exit $rc; see $out/stream-$name.txt)"; fi
}

ws_turn_check() {
  local url=$1 name=$2 rc
  "$python" -I "$here/ws_probe.py" "$url" "$ikey" "$model" >"$out/ws-turn-$name.txt" 2>&1
  rc=$?
  if ((rc == 0)); then pass "websocket turn streams incrementally ($url)"; else fail "websocket turn on $url (exit $rc; see $out/ws-turn-$name.txt)"; fi
}

models_front_checks() {
  local f=http://127.0.0.1:$test_front_port path
  section "models front (prod $front_port)"
  expect_http 200 "GET /healthz" "$f/healthz"
  expect_http 200 "GET /v1/models with key" -H "Authorization: Bearer $ikey" "$f/v1/models"
  expect_http 401 "GET /v1/models without key (CPA auth answers)" "$f/v1/models"
  expect_http 200 "POST /v1/messages/count_tokens" -H "x-api-key: $ikey" -H "anthropic-version: 2023-06-01" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}" "$f/v1/messages/count_tokens"
  expect_http 200 "GET /v1beta/models" -H "x-goog-api-key: $ikey" "$f/v1beta/models"
  expect_http 200 "POST /v1/chat/completions (non-stream)" -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}" "$f/v1/chat/completions"
  expect_http "200 400 404 500 502 503" "POST /backend-api/codex/responses reaches CPA" -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"input\":\"hi\"}" "$f/backend-api/codex/responses"
  check "codex route answered by CPA, not nginx" body_lacks "<center>nginx</center>"

  stream_check openai /v1/chat/completions
  stream_check claude /v1/messages

  for path in /v1/responses /backend-api/codex/responses; do
    ws_upgrade "$f$path"
    check "websocket upgrade 101 on $path" grep -q "^HTTP/1.1 101" "$out/ws-headers"
    ws_turn_check "ws://127.0.0.1:$test_front_port$path" "${path//\//_}"
  done

  for path in \
    /v0/management/auth-files \
    /v0/management/config \
    /v0/management/api-call \
    /v0/management/oauth-callback \
    /v8/management/config \
    /v8/management/credentials \
    /v8/management/oauth/callback \
    /v0/resource/plugins/x \
    /management.html \
    / \
    /keep-alive \
    /anthropic/callback \
    /codex/callback \
    /callback \
    /v1/../v0/management/auth-files \
    /v1/%2e%2e/v0/management/auth-files \
    /v1/..%2fv0/management/auth-files \
    /v1/%2E%2E%2Fv0/management/auth-files \
    /v1beta/models/../../v0/management/auth-files \
    //v0/management/auth-files \
    /V0/management/auth-files \
    /v1/%2e%2e/%2e%2e/v0/management/config \
    "/v1/models/..;/../v0/management/auth-files" \
    /healthz/../v0/management/auth-files; do
    expect_http "400 401 404" "refuses $path" -H "Authorization: Bearer $mkey" "$f$path"
    check "no management data for $path" body_lacks '"files"'
  done
  for path in /v1/tunnel /v1/tunnel/ /v1//tunnel /v1/./tunnel /v1/%74unnel /v1/x/../tunnel; do
    ws_upgrade "$f$path?$tunnel_query"
    check "refuses the websocket tunnel on $path" grep -q "^HTTP/1.1 404" "$out/ws-headers"
    expect_http 404 "nginx itself answers GET $path" -H "Authorization: Bearer $ikey" "$f$path?$tunnel_query"
    check "nginx 404 page for $path" body_has "<center>nginx</center>"
  done
  for path in /v1/decisions /v1/decisions/ /v1//decisions /v1/./decisions /v1/%64ecisions /v1/x/../decisions; do
    expect_http 404 "nginx itself answers POST $path" -X POST -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d '{}' "$f$path"
    check "nginx 404 page for $path" body_has "<center>nginx</center>"
  done
  for path in /v1/files /v1/files/ /v1//files /v1/./files /v1/%66iles /v1/x/../files; do
    expect_http 404 "nginx itself answers POST $path" -X POST -H "Authorization: Bearer $ikey" -F "purpose=user_data" -F "file=@$here/README.md" "$f$path"
    check "nginx 404 page for POST $path" body_has "<center>nginx</center>"
  done
  for path in /v1/files/file-test /v1//files/file-test /v1/%66iles/file-test; do
    expect_http 404 "nginx itself answers DELETE $path" -X DELETE -H "Authorization: Bearer $ikey" "$f$path"
    check "nginx 404 page for DELETE $path" body_has "<center>nginx</center>"
  done
  expect_http "400 404" "refuses POST /v0/management/api-call" -X POST -H "Authorization: Bearer $mkey" -H "Content-Type: application/json" -d '{}' "$f/v0/management/api-call"
  expect_http "400 404" "refuses PUT /v0/management/config.yaml" -X PUT -H "Authorization: Bearer $mkey" --data-binary 'x: 1' "$f/v0/management/config.yaml"
}

admin_front_checks() {
  local a=http://127.0.0.1:$test_admin_port path method
  section "admin front (prod $admin_port)"
  curl -s -o /dev/null -D "$out/root-headers" "$a/"
  check "GET / returns 302" grep -q "^HTTP/1.1 302" "$out/root-headers"
  check "GET / redirects to relative /management.html" grep -q -i "^location: /management.html" "$out/root-headers"
  curl -s -L -o "$out/panel.html" "$a/"
  check "dashboard served intact (matches the pinned panel)" cmp -s "$out/panel.html" "$panel/management.html"

  expect_http 200 "GET /v8/management/config (dashboard API base)" -H "Authorization: Bearer $mkey" "$a/v8/management/config"
  expect_http 200 "GET /v0/management/config (dashboard legacy probe)" -H "Authorization: Bearer $mkey" "$a/v0/management/config"
  expect_http 200 "GET /v8/management/credentials" -H "Authorization: Bearer $mkey" "$a/v8/management/credentials"
  expect_http 200 "GET /v0/management/auth-files" -H "Authorization: Bearer $mkey" "$a/v0/management/auth-files"
  expect_http 200 "GET /v8/management/routing/model-definitions/claude" -H "Authorization: Bearer $mkey" "$a/v8/management/routing/model-definitions/claude"
  expect_http 200 "PUT /v0/management/debug (write)" -X PUT -H "Authorization: Bearer $mkey" -H "Content-Type: application/json" -d '{"value":false}' "$a/v0/management/debug"
  expect_http 401 "GET /v8/management/config without key" "$a/v8/management/config"
  expect_http 401 "GET /v0/management/config with a wrong key" -H "Authorization: Bearer wrong-dummy-key" "$a/v0/management/config"

  for path in \
    /v1/models/$model \
    /v1/messages \
    /v1/messages/count_tokens \
    /v1/chat/completions \
    /v1/responses \
    /v1beta/models \
    /openai/v1/videos \
    /backend-api/codex/responses \
    /healthz \
    /keep-alive \
    /anthropic/callback \
    /v0/resource/plugins/x \
    /v0/management/../../v1/chat/completions \
    /v8/management/%2e%2e/%2e%2e/v1/chat/completions \
    /management.html/../v1/messages \
    //v1/messages; do
    expect_http "400 404" "refuses $path" -H "Authorization: Bearer $ikey" "$a$path"
    check "nginx itself refuses $path" body_has "<center>nginx</center>"
  done

  expect_http 200 "GET /v1/models (dashboard model list)" -H "Authorization: Bearer $ikey" "$a/v1/models"
  check "GET /v1/models lists $model" body_has "\"$model\""
  expect_http "200 404" "HEAD /v1/models is forwarded" -I -H "Authorization: Bearer $ikey" "$a/v1/models"
  check "HEAD /v1/models answered by CPA, not nginx" grep -q -i "^access-control-allow-headers" "$out/body"
  expect_http 401 "GET /v1/models without key (CPA auth)" "$a/v1/models"
  for method in POST PUT PATCH DELETE OPTIONS; do
    expect_http "403 405" "refuses $method /v1/models" -X "$method" -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d '{}' "$a/v1/models"
  done
  expect_http "400 404" "refuses POST /v1/responses" -X POST -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"input\":\"hi\"}" "$a/v1/responses"
  ws_upgrade "$a/v1/responses"
  check "refuses the websocket upgrade on /v1/responses" grep -q "^HTTP/1.1 404" "$out/ws-headers"
  expect_http "400 404" "refuses POST /v1/messages" -X POST -H "x-api-key: $ikey" -H "anthropic-version: 2023-06-01" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"max_tokens\":8,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}" "$a/v1/messages"
  expect_http "400 404" "refuses POST /v1/chat/completions" -X POST -H "Authorization: Bearer $ikey" -H "Content-Type: application/json" -d "{\"model\":\"$model\",\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}" "$a/v1/chat/completions"
}

websockets_flag_checks() {
  local a=http://127.0.0.1:$test_admin_port name=codex-dummy.json
  local select=".files[] | select(.name == \"$name\") | .websockets"
  section "per-credential websockets flag"
  printf '%s\n' '{"type":"codex","email":"dummy@example.invalid","account_id":"dummy-account","access_token":"dummy","refresh_token":"","id_token":"","expired":"2099-01-01T00:00:00Z"}' >"$run/$name"
  expect_http 200 "upload a dummy Codex auth file" -H "Authorization: Bearer $mkey" -F "file=@$run/$name;filename=$name" "$a/v0/management/auth-files"
  expect_http 200 "PATCH /v8/management/credentials/fields websockets=true" -X PATCH -H "Authorization: Bearer $mkey" -H "Content-Type: application/json" -d "{\"name\":\"$name\",\"websockets\":true}" "$a/v8/management/credentials/fields"
  expect_http 200 "GET /v8/management/credentials" -H "Authorization: Bearer $mkey" "$a/v8/management/credentials"
  check "credential listing shows websockets=true" yq_is true -p=json -o=yaml "$select" "$out/body"
  check "auth file on disk has websockets=true" yq_is true -p=json -o=yaml '.websockets' "$state/auth/$name"
}

logging_checks() {
  section "logging"
  check "CPA log lines go to stdout (websocket client line)" grep -q "responses websocket: client connected" "$out/cpa-main.log"
  check "no main.log in logs/ (file logging off)" no_main_log "$state"
  check "logs/ holds only per-request error logs" only_error_logs "$state"
}

fronts_checks() {
  fresh_config_checks
  migration_fixture_checks
  legacy_config_checks
  direct_checks || return 0
  start_nginx || return 0
  models_front_checks
  admin_front_checks
  websockets_flag_checks
  logging_checks
}
