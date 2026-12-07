#!/usr/bin/env bats
# shellcheck shell=bash
# Unit tests for include/bwx-docker-network.

bats_require_minimum_version 1.5.0

BWX_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"

setup() {
    TEST_TMPDIR="$(mktemp -d)"
    mkdir -p "${TEST_TMPDIR}/bin"
    source "${BWX_ROOT}/include/logging"
    source "${BWX_ROOT}/include/bwx-docker-network"
}

teardown() {
    rm -rf "${TEST_TMPDIR}"
}

# ── bwx-docker-network-failure ──────────────────────────────────────

@test "network-failure matches dns error" {
    bwx-docker-network-failure "some error: dns error occurred"
}

@test "network-failure matches Temporary failure in name resolution" {
    bwx-docker-network-failure "curl: Temporary failure in name resolution"
}

@test "network-failure matches client error (Connect)" {
    bwx-docker-network-failure "error sending request: client error (Connect)"
}

@test "network-failure matches a stale Docker Desktop proxy (proxyconnect tcp)" {
    bwx-docker-network-failure \
        "dial tcp: proxyconnect tcp: dial tcp 192.168.65.1:3128: connect: no route to host"
}

@test "network-failure matches a bare no route to host" {
    bwx-docker-network-failure "dial tcp 10.0.0.1:443: connect: no route to host"
}

@test "network-failure matches i/o timeout" {
    bwx-docker-network-failure "dial tcp: i/o timeout"
}

@test "network-failure rejects an unrelated token error" {
    run bwx-docker-network-failure "Access token is not valid"
    [[ "${status}" -ne 0 ]]
}

@test "network-failure rejects empty output" {
    run bwx-docker-network-failure ""
    [[ "${status}" -ne 0 ]]
}

# ── bwx-docker-network-signature ────────────────────────────────────

@test "network-signature returns empty on a non-Darwin platform" {
    [[ "$(uname -s)" == "Darwin" ]] && skip "host is Darwin"
    local result
    result=$(bwx-docker-network-signature)
    [[ -z "${result}" ]]
}

@test "network-signature composes route, wake, and backend-start fields on Darwin" {
    cat > "${TEST_TMPDIR}/bin/uname" <<'STUB'
#!/usr/bin/env bash
echo "Darwin"
STUB
    cat > "${TEST_TMPDIR}/bin/route" <<'STUB'
#!/usr/bin/env bash
cat <<'EOF'
   route to: default
destination: default
    gateway: 192.168.2.1
  interface: en0
EOF
STUB
    cat > "${TEST_TMPDIR}/bin/sysctl" <<'STUB'
#!/usr/bin/env bash
echo "{ sec = 1796585852, usec = 0 } Sun Dec  6 14:37:32 2026"
STUB
    cat > "${TEST_TMPDIR}/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
echo "36567"
STUB
    cat > "${TEST_TMPDIR}/bin/ps" <<'STUB'
#!/usr/bin/env bash
echo "Sun Dec  6 15:17:49 2026"
STUB
    chmod +x "${TEST_TMPDIR}/bin/"*
    export PATH="${TEST_TMPDIR}/bin:${PATH}"

    local result
    result=$(bwx-docker-network-signature)
    [[ "${result}" == *"192.168.2.1"* ]]
    [[ "${result}" == *"en0"* ]]
    [[ "${result}" == *"1796585852"* ]]
    [[ "${result}" == *"15:17:49"* ]]
}

@test "network-signature omits backend-start when Docker Desktop is not running" {
    cat > "${TEST_TMPDIR}/bin/uname" <<'STUB'
#!/usr/bin/env bash
echo "Darwin"
STUB
    cat > "${TEST_TMPDIR}/bin/route" <<'STUB'
#!/usr/bin/env bash
echo "    gateway: 192.168.2.1"
echo "  interface: en0"
STUB
    cat > "${TEST_TMPDIR}/bin/sysctl" <<'STUB'
#!/usr/bin/env bash
echo "stable-wake-time"
STUB
    cat > "${TEST_TMPDIR}/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
    chmod +x "${TEST_TMPDIR}/bin/"*
    export PATH="${TEST_TMPDIR}/bin:${PATH}"

    local result
    result=$(bwx-docker-network-signature)
    [[ "${result}" == "192.168.2.1,en0,|stable-wake-time|" ]]
}

@test "network-signature changes when the default gateway changes" {
    cat > "${TEST_TMPDIR}/bin/uname" <<'STUB'
#!/usr/bin/env bash
echo "Darwin"
STUB
    cat > "${TEST_TMPDIR}/bin/sysctl" <<'STUB'
#!/usr/bin/env bash
echo "stable-wake-time"
STUB
    cat > "${TEST_TMPDIR}/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
    chmod +x "${TEST_TMPDIR}/bin/uname" "${TEST_TMPDIR}/bin/sysctl" "${TEST_TMPDIR}/bin/pgrep"
    export PATH="${TEST_TMPDIR}/bin:${PATH}"

    cat > "${TEST_TMPDIR}/bin/route" <<'STUB'
#!/usr/bin/env bash
echo "    gateway: 192.168.2.1"
echo "  interface: en0"
STUB
    chmod +x "${TEST_TMPDIR}/bin/route"
    local before
    before=$(bwx-docker-network-signature)

    cat > "${TEST_TMPDIR}/bin/route" <<'STUB'
#!/usr/bin/env bash
echo "    gateway: 10.0.0.1"
echo "  interface: en7"
STUB
    chmod +x "${TEST_TMPDIR}/bin/route"
    local after
    after=$(bwx-docker-network-signature)

    [[ "${before}" != "${after}" ]]
}

@test "network-signature changes when Docker Desktop restarts" {
    cat > "${TEST_TMPDIR}/bin/uname" <<'STUB'
#!/usr/bin/env bash
echo "Darwin"
STUB
    cat > "${TEST_TMPDIR}/bin/route" <<'STUB'
#!/usr/bin/env bash
echo "    gateway: 192.168.2.1"
echo "  interface: en0"
STUB
    cat > "${TEST_TMPDIR}/bin/sysctl" <<'STUB'
#!/usr/bin/env bash
echo "stable-wake-time"
STUB
    cat > "${TEST_TMPDIR}/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
echo "1"
STUB
    chmod +x "${TEST_TMPDIR}/bin/uname" "${TEST_TMPDIR}/bin/route" \
        "${TEST_TMPDIR}/bin/sysctl" "${TEST_TMPDIR}/bin/pgrep"
    export PATH="${TEST_TMPDIR}/bin:${PATH}"

    cat > "${TEST_TMPDIR}/bin/ps" <<'STUB'
#!/usr/bin/env bash
echo "Sun Dec  6 15:17:49 2026"
STUB
    chmod +x "${TEST_TMPDIR}/bin/ps"
    local before
    before=$(bwx-docker-network-signature)

    cat > "${TEST_TMPDIR}/bin/ps" <<'STUB'
#!/usr/bin/env bash
echo "Sun Dec  6 15:42:10 2026"
STUB
    chmod +x "${TEST_TMPDIR}/bin/ps"
    local after
    after=$(bwx-docker-network-signature)

    [[ "${before}" != "${after}" ]]
}
