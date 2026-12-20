#!/usr/bin/env bats
# shellcheck shell=bash
# Unit tests for bwx-secret-list-export-bounded in lib/bwx-secret-list.

bats_require_minimum_version 1.5.0

BWX_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"

setup() {
    source "${BWX_ROOT}/include/logging"
    source "${BWX_ROOT}/lib/bwx-secret-list"
}

# Build a string of the given length.
# Args:
#   $1 — length in bytes
# Returns:
#   0 and writes the string to stdout
fill() {
    head -c "$1" /dev/zero | tr '\0' a
}

@test "bounded export passes a small value to child processes" {
    SMALL_VALUE=abc
    bwx-secret-list-export-bounded SMALL_VALUE
    [[ "$(env | grep -c '^SMALL_VALUE=abc$')" -eq 1 ]]
}

@test "bounded export keeps a large value out of the environment" {
    BIG_VALUE="$(fill 200000)"
    bwx-secret-list-export-bounded BIG_VALUE
    [[ "${#BIG_VALUE}" -eq 200000 ]]
    [[ "$(env | grep -c '^BIG_VALUE=')" -eq 0 ]]
}

@test "bounded export keeps later commands runnable past the kernel limit" {
    BIG_VALUE="$(fill 200000)"
    bwx-secret-list-export-bounded BIG_VALUE
    run dirname /a/b
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == "/a" ]]
}

@test "bounded export unexports a value that has grown past the limit" {
    GROWN_VALUE=abc
    bwx-secret-list-export-bounded GROWN_VALUE
    GROWN_VALUE="$(fill 200000)"
    bwx-secret-list-export-bounded GROWN_VALUE
    [[ "$(env | grep -c '^GROWN_VALUE=')" -eq 0 ]]
}

@test "bounded export honors BWX_ENV_EXPORT_MAX_BYTES" {
    LIMITED_VALUE=abcdefghij
    BWX_ENV_EXPORT_MAX_BYTES=5 bwx-secret-list-export-bounded LIMITED_VALUE
    [[ "$(env | grep -c '^LIMITED_VALUE=')" -eq 0 ]]
    BWX_ENV_EXPORT_MAX_BYTES=10 bwx-secret-list-export-bounded LIMITED_VALUE
    [[ "$(env | grep -c '^LIMITED_VALUE=abcdefghij$')" -eq 1 ]]
}

@test "secret list no longer exports its variables without the bound" {
    run grep -nE '^\s*export "\$\{SECRET_(LIST|ID_CACHE|NAME_CACHE)\}"( |$)' \
        "${BWX_ROOT}/lib/bwx-secret-list"
    [[ "${status}" -eq 1 ]]
}
