# Changelog

## 1.6.2

### Fixed

- A large secret list is no longer exported into the environment. Past
  128 KiB one environment string makes every later `exec` fail with
  "Argument list too long", so the cache writes failed and `bwx import`
  reported success while exporting nothing for a project of 53 secrets.
  The value stays in the shell variable and the file cache. Set
  `BWX_ENV_EXPORT_MAX_BYTES` to change the 65536-byte limit.

## 1.6.1

### Fixed

- The Docker launcher now mounts the target of an import directory that is
  a symbolic link leaving the working directory. `bwx import ... .secrets`
  failed with `mkdir: cannot create directory '.secrets': File exists`
  when `.secrets` linked to a directory outside the checkout, because the
  link dangled inside the container. A link to a missing directory now
  stops with a clear message.

## 1.6.0

### Changed

- The Docker image no longer includes the AWS CLI. `INCLUDE_AWS_CLI`
  now defaults to `false`, which cuts the image from 602 MB to about 185 MB
  uncompressed (`docker image ls`). Only the `aws-iam` rotation provider used the CLI. To
  rotate AWS keys, run `bwx` from a source checkout, or build the image
  with `--build-arg INCLUDE_AWS_CLI=true`. The provider's error now says
  so when neither `aws` nor Docker is available.

### Fixed

- CI and `./build` now run `test/bin/bwx-docker-network.bats`, which neither
  listed. `build.conf` also omitted `test/bin/bwx-check-expiry.bats`, added in
  1.4.2. A new test, `test/bin/bwx-test-lists.bats`, fails when any test
  file is missing from `.github/workflows/ci.yml` or from either list in
  `build.conf`. `test/run-all` finds every file, so a missing entry had
  passed locally while CI skipped the file.

## 1.5.0

### Added

- The Docker launcher (`install/bwx`) mounts the output directory of
  `bwx import TAG OUTPUT_DIR` read-write when it is outside the working
  directory. Before this, the files were written inside the container
  and lost. It skips the import options that take a value, creates the
  directory, and mounts the secrets directory once when both are the
  same path.
- The `INCLUDE_AWS_CLI` build argument (default `true`). Build with
  `--build-arg INCLUDE_AWS_CLI=false` for a slim image: 229 MB
  instead of 602 MB uncompressed (`docker image ls`). Only the `aws-iam` rotation provider
  needs the AWS CLI.

### Fixed

- `test/bin/bwx-docker-image.bats`: the version test no longer compares
  the version of whatever image the host holds as `1121citrus/bwx:latest`
  with `version.txt`. That result changed while the code did not: a
  version bump failed it on every host that still held the previous
  image. Three checks replace it, each a function of the commit:
  `bin/bwx --version` prints `version.txt`; the Dockerfile copies
  `version.txt` to the directory `bin/bwx` reads it from; and the image,
  when present, reports a well-formed version.
- `.github/workflows/ci.yml` runs `test/bin/bwx-check-expiry.bats`, which
  release 1.4.2 added but CI did not list.

## 1.4.2

### Fixed

- `bwx check expiry` now fails when it cannot read the secrets. It read
  them through a process substitution, which hid the fetcher's exit
  status, so a missing access token or a network failure printed "No
  secrets with expires: metadata found" and exited 0. A release gate
  that ran it passed without checking any secret. It now fetches the
  notes first and exits non-zero, with "Unable to read the secrets;
  cannot check their expiry", when the fetch fails.

### Changed

- `build`: replaced the generated build script with the vendored citrus
  build library 1.6.4 (`lib/citrus-build/`, copied from
  shared-github-workflows) and its settings file, `build.conf`. The
  build runs in a pinned toolchain container, so the host needs only
  Docker and Bash 3.2 or later; Docker Scout runs on the host. An open
  Dependabot pull request now fails the build, as it fails CI's scan
  gate, except that off `main` a pull request whose added lines are
  already in the working tree passes, so a fix can be proved on
  `dev` before it is released. `build --push`, `--platform`,
  `--no-sbom`, and
  `--no-provenance` are gone: `./build` never publishes.
- `CONTRIBUTING.md`: the Building section describes every stage.
- Three tests that searched the old build script's text now check the
  vendored library, which keeps the behaviors they guard.

## 1.4.1

### Fixed

- `bws`/`bwx` now distinguishes a stale Docker Desktop network
  bridge (vpnkit gone stale after a network change, sleep/wake, or a
  Docker Desktop restart) from a real access-token failure. A network
  failure now fails fast with a clear diagnostic pointing at Docker
  Desktop, instead of repeating the same slow, timeout-prone probe
  and misreporting the cause as "access token validation failed".

## 1.4.0

### Added

- Docker Hub image distribution with a host wrapper. The image bundles
  Bash and all runtime dependencies for macOS and Linux.
- `.trivyignore` exceptions for 16 krb5/krb5-libs CVEs in the
  `curlimages/curl` dependency image, with a `SECURITY.md` note
  documenting them as a deliberate, reviewed exception rather than an
  oversight.

### Removed

- Homebrew formula and release checksum maintenance. Docker Hub is the
  supported binary distribution.

## 1.3.2

### Fixed

- lib/bwx's bws() now passes --user "$(id -u):$(id -g)" to the
  docker run that wraps the bws CLI.

## 1.3.1

### Fixed

- `bwx import` no longer swallows the real project-resolution error
  when no `PROJECT` argument is given. A missing `BWS_ACCESS_TOKEN` or
  an unresolvable `BWX_DEFAULT_PROJECT` previously surfaced as the
  generic, misleading "TAG, OUTPUT_DIR, and PROJECT are required"
  instead of the actual cause.

### Changed

- `bwx-default-project-name`'s docstring corrected to match its actual
  behavior: a plain `BWX_DEFAULT_PROJECT` passthrough, with no query of
  the BWS project list and no fallback selection.
- `man bwx` brought current with the 1.3.0 command surface. The page
  now documents the `note validate` and `provider info` commands, the
  `mode:` note field and its `--mode`/`--force-mode` precedence in
  `bwx import`, the `--description` flag on `secret create` (with
  `--note` marked deprecated), the `[PROJECT]` argument to
  `check expiry`, all 13 rotation providers grouped as automated or
  interactive with their note fields, the four credential reference
  forms, and the `BWX_SECRETS_DIR`, `BWX_IMPORT_FILE_MODE`,
  `BWX_CURL_IMAGE`, `BWX_OPENSSL_IMAGE`, and `BWX_AWS_IMAGE`
  environment variables.

## 1.3.0

### Added

- Credential files. `BWS_ACCESS_TOKEN` and `BWX_DEFAULT_PROJECT` now
  fall back to `bws-access-token` and `bwx-default-project` under
  `${BWX_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/bwx}` when the
  environment does not supply them. An exported variable still wins, so
  existing setups are unaffected.

  This closes a gap that every unattended caller had to work around
  privately: a non-interactive shell returns from `~/.bashrc` before
  reaching anything below its `case $- in *i*) ;; *) return;; esac`
  guard, so a token exported from a login profile is invisible to
  `cron`, `ssh host command`, and `systemd` — and the failure is silent,
  because interactive logins keep working.
- `bwx config` command family: `list`, `path`, `get`, and `set`.
  `bwx config set` reads the value from standard input when no `VALUE`
  argument is given, keeping credential material out of the process
  table and shell history.
- `BWX_CONFIG_DIR` environment variable, mirroring `BWX_CACHE_DIR`.

### Security

- Secret-class credential files are refused on read when group or other
  holds any permission bit, in the same spirit as `ssh` rejecting a
  world-readable private key. The refusal names the file, its mode, and
  the `chmod` that fixes it. The check runs only when a file is actually
  read, so an over-permissive file cannot break a caller whose value
  comes from the environment.
- `bwx config set` writes secret-class entries at mode `0600` inside a
  directory at mode `0700`, through a temporary file renamed into place
  so a concurrent reader never observes a partial value.
- `SECURITY.md` now recommends against persisting the token in
  `.bashrc` or `.profile` — those files are frequently mode `0644` and
  are easy to commit to a dotfiles repository by accident.

### Fixed

- The "no access token" error now names both ways to supply one instead
  of mentioning only the environment variable.

## 1.2.2

### Fixed

- `bwx import` is now idempotent when a secret carries a read-only
  `mode:` (e.g. `0444`). A prior run left the exported `.by-uuid` file
  without a write bit, so the next import failed truncating it with
  "Permission denied". The export now removes any prior file before
  writing (the `.by-uuid` directory is `0700`, so the owner can always
  replace it).

## 1.2.1

### Added

- `bwx secret set mode SECRET MODE` — set the `mode:` note field
  (octal, e.g. `0644`) with surgical note editing that preserves all
  other fields and validates the value.
- `bwx secret get mode SECRET` — read a secret's `mode:` note field.

### Fixed

- The `mode` note field introduced in 1.2.0 could be imported and
  validated but not read or written through the `secret get` / `secret
  set` property interface. Both now accept `mode`, completing the
  feature.

## 1.2.0

### Added

- `bwx import` file-mode control for secrets mounted into non-root
  containers:
  - `-m`, `--mode MODE` — deferential octal mode applied only to
    secrets whose note does not declare its own mode (also settable
    via the `BWX_IMPORT_FILE_MODE` environment variable)
  - `--force-mode MODE` — assertive octal mode applied to every
    exported file, overriding any per-secret note mode
  - `mode:` structured note field — per-secret octal mode, letting a
    single secret opt out of the owner-only default without relaxing
    the whole import
- New reserved core note field `mode` in `include/note-parser`, with
  octal validation (`_bwx_note_validate_mode`)

### Changed

- Exported files still default to `0600` (owner-only) and the
  `.by-uuid` / `.raw` directories remain `0700`; the new knobs only
  relax the per-file mode where explicitly requested. Effective
  precedence (most specific wins): `--force-mode`, then the per-secret
  `mode:` note field, then `--mode` / `BWX_IMPORT_FILE_MODE`, then
  `0600`.

### Fixed

- Wrapped two over-length dependency table rows in `SECURITY.md` to
  satisfy markdownlint line-length checks (MD013)

## 1.1.0

### Added

- Nine new rotation providers, bringing the total from 4 to 13:
  - Automated (no TTY): `password-generate`, `mqtt-password`, `aws-iam`,
    `openssl-selfsigned`, `bitwarden-api-key`, `grafana-service-account`,
    `docker-registry`
  - Interactive (guided): `letsencrypt-manual`, `anthropic-api-key`
- Provider configuration protocol (`include/provider-config`):
  - `bwx-provider-config` — typed config field extraction from note
    metadata (string, integer with range, credential, enum)
  - `bwx-resolve-credential` — credential resolution chain supporting
    BWS secret references (`project:secret`), file paths, environment
    variables (`@env:VAR`), and literal values
  - `bwx-scrub-config-value` — input scrubbing that rejects shell
    expansion characters (`$`, backtick, `\`, newlines) from all
    config values before they reach provider code
- Docker-wrapped fallback functions for `curl`, `openssl`, and `aws`
  in `include/tools` — the repo now requires only bash and Docker
- `bwx provider info` — display provider metadata and config fields
- `bwx note validate` — validate structured note metadata
- User-facing provider guide (`doc/providers.md`) covering rotation
  workflow, credential passing protocol, scrubbing, and per-provider
  configuration reference
- Credential file path constraint — `_bwx-credential-file-allowed`
  verifies file references stay inside the secrets directory

### Changed

- Providers use `bwx-provider-config` for typed config parsing instead
  of ad-hoc `grep | sed` pipelines
- Credential-consuming providers (tailscale-oauth, bitwarden-api-key,
  docker-registry, grafana-service-account, aws-iam) support BWS
  secret references in note fields with file-based fallback for
  backward compatibility
- Build coverage uses per-file kcov runs with `kcov --merge` for
  correct per-file attribution of sourced lib files
- `openssl-selfsigned` uses `cert-role` field name (was `provider-role`)
- Note metadata enforces field-naming convention validation

### Fixed

- `bwx-rotate` now passes note contents as `$3` to providers —
  providers that read config fields (password-generate,
  openssl-selfsigned, grafana-service-account) previously received
  empty config and silently used defaults
- Credentials passed via `--header @-` stdin instead of inline
  `--header` or `--user` process arguments — prevents leakage via
  `ps` when using Docker-wrapped curl (bitwarden-api-key,
  docker-registry, grafana-service-account)
- Tailscale OAuth form body URL-encodes credential values to prevent
  corruption from `&`, `=`, or `%` characters
- Grafana service account base64 auth header strips newlines for
  portability across base64 implementations
- Temporary files use `TMPDIR`-aware templates to avoid predictable
  paths in `/tmp`
- RETURN/EXIT trap cleanup uses function references instead of quoted
  paths to avoid word-splitting issues
- BWS server URL validated against `https?://` scheme
- Traced secret arguments redacted in debug output
- Cache hash reports an error when no SHA-256 tool is available
  instead of silently falling back to weak `cksum`
- HTTP client rejects non-http(s) URLs
- `bwx raw --help` test accepts exit code 4 (Docker not found)
- Markdownlint stale TOC link in extending.md

### Security

- All provider config values scrubbed for shell metacharacters before
  reaching provider code (defense-in-depth against injection)
- Credential file references constrained to the secrets directory
  with symlink rejection
- `eval` usage in `bwx-tag-project` and `bwx-untag-project` audited
  and documented as safe (`printf %q` escaping)

## 1.0.0

### Added

- Initial public release of bwx.
- Secret lifecycle commands for create, clone, delete, list, show, get, and set.
- Project, tag, import, expiry-check, and rotation workflows.
- Structured note metadata parsing for file, expires, provider, and release-tag fields.
- Bash completion support and local build/test tooling.

### Changed

- Documented installation and usage guidance for direct install, Homebrew, and vendored usage.

### Fixed

- Aligned install examples with the current Homebrew workflow and repository layout.
