#!/usr/bin/env bats
# shellcheck shell=bash
# Every test file is listed where CI and ./build run it. A file that is
# missing from a list still passes locally (test/run-all finds every
# *.bats file), so CI would silently skip it. 1.4.2 added one test file
# and 1.5.0 shipped with another still unlisted; this test prevents that.

BWX_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"

@test "every test file is listed in the CI workflow" {
    local file name missing=""
    for file in "${BWX_ROOT}"/test/bin/*.bats; do
        name="test/bin/$(basename "${file}")"
        grep -qE "^[[:space:]]+${name}\$" \
            "${BWX_ROOT}/.github/workflows/ci.yml" \
            || missing+=" ${name}"
    done
    [[ -z "${missing}" ]] || { printf 'not in ci.yml:%s\n' "${missing}"; return 1; }
}

@test "every test file is listed in both build.conf lists" {
    local file name count missing=""
    for file in "${BWX_ROOT}"/test/bin/*.bats; do
        name="test/bin/$(basename "${file}")"
        count="$(grep -cE "^[[:space:]]+${name}\$" "${BWX_ROOT}/build.conf")"
        [[ "${count}" -eq 2 ]] || missing+=" ${name}(${count})"
    done
    [[ -z "${missing}" ]] || { printf 'not in both build.conf lists:%s\n' "${missing}"; return 1; }
}
