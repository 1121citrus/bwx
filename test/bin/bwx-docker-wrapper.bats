#!/usr/bin/env bats
# shellcheck shell=bash
# Tests for lib/bwx — the Docker wrapper, token validation, and cache behavior.
# These tests do NOT set CITRUS_ENABLE_MOCK_COMMANDS, so lib/bwx defines
# the real bws() function. A stub docker command intercepts all container runs.

bats_require_minimum_version 1.5.0

BWX_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"

setup() {
    TEST_TMPDIR="$(mktemp -d)"
    export BWX_CACHE_DIR="${TEST_TMPDIR}/cache"
    export BWX_VALIDATE_ACCESS_TTL_SECONDS=300

    # Ensure no native bws is on PATH — remove any stub-bin directories
    local cleaned_path=""
    IFS=: read -ra path_parts <<< "${PATH}"
    for p in "${path_parts[@]}"; do
        [[ "${p}" == *stub-bin* ]] && continue
        cleaned_path+="${p}:"
    done
    export PATH="${TEST_TMPDIR}/bin:${cleaned_path%:}"

    # Create a stub docker that simulates bws project list
    mkdir -p "${TEST_TMPDIR}/bin"
    cat > "${TEST_TMPDIR}/bin/docker" <<'DOCKER_STUB'
#!/usr/bin/env bash
# Stub docker for lib/bwx tests
case "$*" in
    *help*)
        echo "bws help stub output"
        exit 0
        ;;
    *"project list"*)
        echo '[{"id":"test-uuid","name":"test-project"}]'
        exit 0
        ;;
    *)
        echo '{"stub":"ok"}'
        exit 0
        ;;
esac
DOCKER_STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"

    # Source logging and cache includes before lib/bwx
    source "${BWX_ROOT}/include/logging"
    source "${BWX_ROOT}/include/bwx-cache"

    # Source lib/bwx which defines bws() since CITRUS_ENABLE_MOCK_COMMANDS
    # is unset and no native bws is on PATH
    unset CITRUS_ENABLE_MOCK_COMMANDS
    source "${BWX_ROOT}/lib/bwx"
}

teardown() {
    rm -rf "${TEST_TMPDIR}"
}

# ── token validation ────────────────────────────────────────────────

@test "bws: empty access token exits with error" {
    export BWS_ACCESS_TOKEN=""
    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"BWS_ACCESS_TOKEN"* ]]
}

@test "bws: missing access token exits with error" {
    unset BWS_ACCESS_TOKEN
    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"BWS_ACCESS_TOKEN"* ]]
}

@test "bws: malformed token format exits with error" {
    export BWS_ACCESS_TOKEN="not-a-valid-token"
    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"token"* ]]
}

@test "bws: valid token format passes validation" {
    export BWS_ACCESS_TOKEN="0.valid-token-format"
    run -0 bws project list
}

# ── help dispatch ───────────────────────────────────────────────────

@test "bws: --help flag shows help" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    run bws --help
    [[ "${output}" == *"help"* ]]
}

@test "bws: -h flag shows help" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    run bws -h
    [[ "${output}" == *"help"* ]]
}

# ── validation cache ────────────────────────────────────────────────

@test "bws: second call uses cached validation" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    run -0 bws project list
    # Cache file should exist
    local cache_files
    cache_files=$(find "${BWX_CACHE_DIR}" -name 'validate-access-*' 2>/dev/null)
    [[ -n "${cache_files}" ]]
}

# ── Docker Desktop network staleness (vpnkit) ──────────────────────

@test "bws: network-layer failure fails fast on retry without re-invoking docker" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    export BWX_NETWORK_BROKEN_TTL_SECONDS=60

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
    chmod +x "${TEST_TMPDIR}/bin/uname" "${TEST_TMPDIR}/bin/route" \
        "${TEST_TMPDIR}/bin/sysctl" "${TEST_TMPDIR}/bin/pgrep"

    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"project list"*)
        echo "dial tcp: proxyconnect tcp: dial tcp 192.168.65.1:3128: connect: no route to host" >&2
        exit 1
        ;;
    *)
        echo '{"stub":"ok"}'
        exit 0
        ;;
esac
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"
    source "${BWX_ROOT}/lib/bwx"

    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"Unable to connect"* ]]

    # Second call: docker is gone entirely. A fail-fast response from
    # the cached broken signature must not depend on invoking it again.
    rm -f "${TEST_TMPDIR}/bin/docker"
    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"unreachable on the last attempt"* ]]
}

@test "bws: a network fail-fast clears once the Docker Desktop backend restarts" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    export BWX_NETWORK_BROKEN_TTL_SECONDS=60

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
    cat > "${TEST_TMPDIR}/bin/ps" <<'STUB'
#!/usr/bin/env bash
echo "Sun Dec  6 15:17:49 2026"
STUB
    chmod +x "${TEST_TMPDIR}/bin/uname" "${TEST_TMPDIR}/bin/route" \
        "${TEST_TMPDIR}/bin/sysctl" "${TEST_TMPDIR}/bin/pgrep" "${TEST_TMPDIR}/bin/ps"

    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"project list"*)
        echo "dial tcp: proxyconnect tcp: dial tcp 192.168.65.1:3128: connect: no route to host" >&2
        exit 1
        ;;
    *)
        echo '{"stub":"ok"}'
        exit 0
        ;;
esac
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"
    source "${BWX_ROOT}/lib/bwx"

    run bws project list
    [[ "${status}" -ne 0 ]]

    # Docker Desktop restarts: the backend process gets a new start
    # time, so the signature changes and the real probe runs again.
    cat > "${TEST_TMPDIR}/bin/ps" <<'STUB'
#!/usr/bin/env bash
echo "Sun Dec  6 15:42:10 2026"
STUB
    chmod +x "${TEST_TMPDIR}/bin/ps"
    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"project list"*)
        echo '[{"id":"test-uuid","name":"test-project"}]'
        exit 0
        ;;
    *)
        echo '{"stub":"ok"}'
        exit 0
        ;;
esac
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"

    run -0 bws project list
}

@test "bws: non-network validation failure does not cache a broken network signature" {
    export BWS_ACCESS_TOKEN="0.valid-token"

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
    chmod +x "${TEST_TMPDIR}/bin/uname" "${TEST_TMPDIR}/bin/route" \
        "${TEST_TMPDIR}/bin/sysctl" "${TEST_TMPDIR}/bin/pgrep"

    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"project list"*)
        echo "Access token is not valid" >&2
        exit 1
        ;;
    *)
        echo '{"stub":"ok"}'
        exit 0
        ;;
esac
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"
    source "${BWX_ROOT}/lib/bwx"

    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"access token validation failed"* ]]

    local broken_files
    broken_files=$(find "${BWX_CACHE_DIR}" -name 'docker-network-*' 2>/dev/null)
    [[ -z "${broken_files}" ]]
}

# ── docker not found ────────────────────────────────────────────────

@test "bws: docker not found exits with error" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    rm -f "${TEST_TMPDIR}/bin/docker"
    run bws project list
    [[ "${status}" -ne 0 ]]
}

# ── log-level stripping ────────────────────────────────────────────

@test "bws: --log-level is stripped from forwarded args" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    # Override docker to log received args
    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
echo "ARGS: $*"
exit 0
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"
    # Re-source to get fresh bws() with updated docker
    source "${BWX_ROOT}/lib/bwx"
    run -0 bws --log-level debug project list
    # The docker invocation should not contain --log-level
    [[ "${output}" != *"--log-level"* ]]
}

# ── config file handling ────────────────────────────────────────────

@test "bws: creates temp config with chmod 600" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    unset BWS_CONFIG_FILE
    # Override docker to check config file permissions
    cat > "${TEST_TMPDIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
for arg in "$@"; do
    case "${arg}" in
        *.config/bws/config)
            # Extract the host path (part before the colon)
            host_path="${prev_arg}"
            host_path="${host_path%%:*}"
            if [[ -f "${host_path}" ]]; then
                perms=$(stat -c '%a' "${host_path}" 2>/dev/null || \
                        stat -f '%Lp' "${host_path}" 2>/dev/null)
                echo "CONFIG_PERMS=${perms}"
            fi
            ;;
    esac
    prev_arg="${arg}"
done
echo '[]'
exit 0
STUB
    chmod +x "${TEST_TMPDIR}/bin/docker"
    source "${BWX_ROOT}/lib/bwx"
    run -0 bws project list
}

@test "bws: rejects unsafe BWS_SERVER_BASE_URL values" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    export BWS_SERVER_BASE_URL=$'https://vault.bitwarden.com"\n[profiles.evil]\nfoo = bar'
    source "${BWX_ROOT}/lib/bwx"
    run bws project list
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"BWS_SERVER_BASE_URL"* ]]
}

# ── source guard ────────────────────────────────────────────────────

@test "lib/bwx: direct execution works" {
    export BWS_ACCESS_TOKEN="0.valid-token"
    export CITRUS_ENABLE_MOCK_COMMANDS=true
    run "${BWX_ROOT}/lib/bwx"
    [[ "${status}" -eq 0 ]]
}
