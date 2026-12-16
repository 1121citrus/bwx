#!/usr/bin/env bats
# Validate the published bwx runtime image.

bats_require_minimum_version 1.5.0

IMAGE="${IMAGE:-1121citrus/bwx:latest}"

setup() {
    command -v docker >/dev/null 2>&1 || skip "Docker CLI is unavailable"
    docker info >/dev/null 2>&1 || skip "Docker daemon is unavailable"
}

@test "image: includes all runtime dependencies" {
    run docker run --rm --entrypoint bash "${IMAGE}" -ec '
        for tool in bash bws jq curl openssl; do
            command -v "${tool}" >/dev/null
        done
    '
    [[ "${status}" -eq 0 ]]
}

# The version an image reports comes from version.txt, which the Dockerfile
# copies to the directory bin/bwx reads it from. These three tests check
# each link from the commit alone. They do not compare a pulled or locally
# tagged image's version with this tree's: that answer depends on which
# image the host happens to hold as ${IMAGE}, so it changes while the code
# does not.

@test "bwx --version prints the source version from version.txt" {
    local source_version
    source_version="$(<"${BATS_TEST_DIRNAME}/../../version.txt")"
    run "${BATS_TEST_DIRNAME}/../../bin/bwx" --version
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == "${source_version}" ]]
}

@test "Dockerfile copies version.txt to the directory bin/bwx reads it from" {
    local dockerfile="${BATS_TEST_DIRNAME}/../../Dockerfile"
    # bin/bwx reads "${BWX_ROOT}/version.txt", and bin/ is copied to
    # /opt/bwx/bin/, so BWX_ROOT is /opt/bwx in the image.
    grep -qE '^COPY .* bin/ /opt/bwx/bin/$' "${dockerfile}"
    grep -qE '^COPY .* version\.txt /opt/bwx/$' "${dockerfile}"
}

@test "image: bwx reports a well-formed version" {
    docker image inspect "${IMAGE}" >/dev/null 2>&1 \
        || skip "image ${IMAGE} is not present; build it with ./build"
    run docker run --rm "${IMAGE}" --version
    [[ "${status}" -eq 0 ]]
    [[ "${output}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "image: bws is executable" {
    run docker run --rm --entrypoint bws "${IMAGE}" --version
    [[ "${status}" -eq 0 ]]
    [[ "${output}" == bws\ * ]]
}

@test "image: default user is not root" {
    run docker run --rm --entrypoint id "${IMAGE}" -u
    [[ "${status}" -eq 0 ]]
    [[ "${output}" -ne 0 ]]
}

@test "image: does not include the Docker CLI" {
    run docker run --rm --entrypoint bash "${IMAGE}" -c \
        'command -v docker'
    [[ "${status}" -ne 0 ]]
}

@test "dockerfile: the AWS CLI is optional through INCLUDE_AWS_CLI" {
    grep -q '^ARG INCLUDE_AWS_CLI=' "${BATS_TEST_DIRNAME}/../../Dockerfile"
    grep -q 'FROM aws-${INCLUDE_AWS_CLI} AS awscli' \
        "${BATS_TEST_DIRNAME}/../../Dockerfile"
    grep -q 'if \[ -e /usr/local/aws-cli/v2/current/bin/aws \]' \
        "${BATS_TEST_DIRNAME}/../../Dockerfile"
}

@test "dockerfile: the AWS CLI is left out unless INCLUDE_AWS_CLI=true" {
    grep -qx 'ARG INCLUDE_AWS_CLI=false' \
        "${BATS_TEST_DIRNAME}/../../Dockerfile"
}
