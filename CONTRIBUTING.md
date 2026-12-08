# Contributing

## Prerequisites

- Bash 4.0+ for development scripts and direct source-checkout runs
- Docker with Buildx for image builds and tests

## Development workflow

### Building

You need Docker and Bash (any version from 3.2, the macOS default).
`./build` runs a local equivalent of CI and never publishes anything:

1. Lint: hadolint, ShellCheck over every shell file under `bin/`,
   `include/`, and `lib/`, and markdownlint.
2. Build the image for the host platform, tagged
   `1121citrus/bwx:VERSION` and `:latest`.
3. Run `test/run-all`, then the entrypoint smoke check
   (`bwx --help` in the image).
4. Gating scans: Trivy (with `.trivyignore`) and Grype (with
   `.grype.yaml`). The build also fails while this repository has an
   open Dependabot pull request.
5. Advisements, off by default: coverage (bats-kcov), Dive, metrics
   (scc), and Docker Scout.

```bash
./build                  # lint, build, test, smoke, gating checks
./build --advise all     # also run every advisement
./build --version x.y.z  # tag the image x.y.z instead of dev-<sha>
./build --help           # every option
```

`./build` and `lib/citrus-build/` are the vendored citrus build library,
copied from
[shared-github-workflows](https://github.com/1121citrus/shared-github-workflows).
Do not edit them: change [`build.conf`](build.conf), this repository's
settings, instead. [`lib/citrus-build/README.md`](lib/citrus-build/README.md)
describes every setting. The stages run in a toolchain container; Docker
Scout runs on the host afterwards, and is skipped when its CLI plugin is
not installed.

### Testing

Run the test suite directly:

```bash
./test/run-all
```

Or through the build script:

```bash
./build --no-lint    # Skip shellcheck, run tests only
```

### Code style

The build runs ShellCheck over the bash entrypoints and support
modules under `bin/`, `include/`, and `lib/`.

```bash
./build
```

### Submitting changes

1. Create a branch from `dev`.
2. Make your changes.
3. Run `./build` to lint, build, test, and scan.
4. Submit a pull request targeting `dev`.

## Protected branches and tags

`main` cannot be force-pushed or deleted. The required GitHub Actions checks
are listed in **Settings > Rules > Rulesets > Require main checks**. Missing
or failed checks block updates; GitHub also accepts skipped and neutral
results. The repository owner is the only actor allowed to create, update,
or delete `v*` tags.

Inspect and fix failed Actions runs before retrying. If a check is missing,
verify that its workflow runs on the source branch. After renaming a check,
verify the new name on a branch and update the ruleset before promoting that
change to `main`.

The current required checks are `ci`, `Analyze (actions)`, and
`Analyze (ruby)`. After the Gitleaks workflow is deployed and reports its
check on a branch, add `gitleaks` to the required checks.

## Release process

Releases are tag-driven. A `v*` tag runs the shared CI pipeline, which
builds the image, tests and scans it, then publishes multi-platform
version and `latest` tags to Docker Hub:

```bash
git tag v1.3.3
git push origin v1.3.3
```

The repository must have `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`
actions secrets configured. The `bwx` Homebrew formula is no longer
maintained; Docker Hub is the supported binary distribution.
