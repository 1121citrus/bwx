#!/usr/bin/env bats
# shellcheck shell=bash
# Tests for bwx check expiry: the gate must fail when it cannot read the
# secrets, instead of reporting that nothing expires.

bats_require_minimum_version 1.5.0

BWX_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"

setup() {
    source "${BWX_ROOT}/test/bin/helpers.bash"
    bwx_test_setup
    STUB_NOTES="${TEST_TMPDIR}/stub-bin/notes"
    export BWX_NOTES_CMD="${STUB_NOTES}"
}

teardown() {
    bwx_test_teardown
}

# Write a notes fetcher that prints the given NUL-delimited key and note
# pairs (a printf format) and exits with the given status.
# Args:
#   1: printf format of the pairs
#   2: exit status
make_notes() {
    printf '#!/usr/bin/env bash\nprintf %q\nexit %s\n' "${1}" "${2}" \
        > "${STUB_NOTES}"
    chmod +x "${STUB_NOTES}"
}

@test "check expiry fails when the secrets cannot be read" {
    make_notes '' 1
    run "${BWX}" check expiry --exit-on-expiring
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"cannot check their expiry"* ]]
    [[ "${output}" != *"No secrets with expires"* ]]
}

# The case that let a missing token pass the release gate: the fetcher
# fails after printing nothing, which must not read as "no metadata".
@test "check expiry does not report no metadata when the fetch failed" {
    make_notes '' 7
    run "${BWX}" check expiry
    [[ "${status}" -ne 0 ]]
    [[ "${output}" != *"Safe to tag"* ]]
}

@test "check expiry passes when every secret expires far in the future" {
    make_notes 'key_one\0expires: 2099-01-01\0' 0
    run "${BWX}" check expiry --exit-on-expiring
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == *"Safe to tag"* ]]
}

@test "check expiry fails on an expired secret with --exit-on-expiring" {
    make_notes 'key_one\0expires: 2000-01-01\0' 0
    run "${BWX}" check expiry --exit-on-expiring
    [[ "${status}" -ne 0 ]]
    [[ "${output}" == *"EXPIRED"* ]]
}

@test "check expiry reports an expired secret without failing by default" {
    make_notes 'key_one\0expires: 2000-01-01\0' 0
    run "${BWX}" check expiry
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == *"EXPIRED"* ]]
}

@test "check expiry passes when no secret carries expires metadata" {
    make_notes 'key_one\0note without a date\0' 0
    run "${BWX}" check expiry --exit-on-expiring
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == *"No secrets with expires: metadata found"* ]]
}

@test "check expiry leaves no temporary file behind" {
    make_notes 'key_one\0expires: 2099-01-01\0' 0
    export TMPDIR="${TEST_TMPDIR}/tmp"
    mkdir -p "${TMPDIR}"
    run "${BWX}" check expiry
    [[ "${status}" -eq 0 ]]
    [[ -z "$(ls -A "${TMPDIR}")" ]]
}

@test "check expiry leaves no temporary file behind when the fetch fails" {
    make_notes '' 1
    export TMPDIR="${TEST_TMPDIR}/tmp"
    mkdir -p "${TMPDIR}"
    run "${BWX}" check expiry
    [[ "${status}" -ne 0 ]]
    [[ -z "$(ls -A "${TMPDIR}")" ]]
}
