<p align="center">
  <img src="https://raw.githubusercontent.com/carbure-org/Carbure/main/portal/icon.png" alt="Carbure" width="96">
</p>

<h1 align="center">Carbure Release</h1>

<p align="center">
  <strong>English</strong> · <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <strong>Every component of Carbure, tested together before each release.</strong><br>
  Builds the server, the push relay, the mobile apps and the documentation, runs their end-to-end<br>
  tests against a real server in Docker, and publishes a release only when everything passes.
</p>

<p align="center">
  <strong>🐳 Docker only · 🔗 Server, relay, apps, docs · 🚦 No release while a suite fails</strong>
</p>

<p align="center">
  <a href="https://carbure.org/en/"><strong>▶ Discover Carbure</strong></a>
</p>

<p align="center">
  <a href="https://github.com/carbure-org/Carbure-release/actions/workflows/e2e.yml"><img src="https://github.com/carbure-org/Carbure-release/actions/workflows/e2e.yml/badge.svg?branch=main" alt="End-to-end tests"></a>
  <a href="https://github.com/carbure-org/Carbure-release/actions/workflows/lint.yml"><img src="https://github.com/carbure-org/Carbure-release/actions/workflows/lint.yml/badge.svg?branch=main" alt="Lint"></a>
  <a href="https://github.com/carbure-org/Carbure/releases/latest"><img src="https://img.shields.io/github/v/release/carbure-org/Carbure?label=carbure" alt="Latest release of Carbure"></a>
  <a href="#getting-started"><img src="https://img.shields.io/badge/platform-macOS_%7C_Linux-lightgrey" alt="Platform: macOS, Linux"></a>
  <a href="#getting-started"><img src="https://img.shields.io/badge/stack-Bash_%7C_Docker_Compose_%7C_Playwright-2496ED?logo=docker&logoColor=white" alt="Stack: Bash, Docker Compose, Playwright"></a>
  <a href="https://carbure.org/en/developpement/"><img src="https://img.shields.io/badge/docs-carbure.org-EF4860" alt="Docs"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
</p>

## Features

- 🧪 **One command** runs the end-to-end tests of every component: `./run.sh`.
- 🐳 **Docker only**: the server, its database, the push relay and Playwright run in containers, nothing to install but Docker (and a JDK / Xcode for the mobile apps).
- 🔁 **No duplicated tests**: each repository keeps its own end-to-end tests; this one builds the components and runs those tests against the same server.
- 🏷️ **Any version**: the `main` branch of every repository by default, any branch, tag or commit (`--ref Carbure=v1.14.0`), or the local checkouts as they are (`--local`).
- 🚦 **Gated release**: the Release workflow tests the commits of `main`, waits for a maintainer's approval, then tags them; the release workflows of the components publish.
- 📋 **A release report**: one Markdown file per run, in English, with the commits tested, what each suite verified and the verdict: ready for release or not.
- 🧹 **Nothing left behind**: containers, volumes, clones, logs and the images built are removed at the end, even after Ctrl+C.

## Components

A run is a pipeline, always in this order:

1. **`image`**: the image of the server (its `docker/Dockerfile`, the one of production)
   is built from the commit under test, as `carbure-release/server:test` (always, never an
   image left over from an earlier run; the `carbure:dev` of the development stack is left
   alone);
2. **`portal`**: the portal end-to-end tests run on that image;
3. **`android`**, **`ios`**: the end-to-end tests of the apps run against that same server;
   **`android-release`**: the Android tests run again against the latest release of the
   server (its highest tag `vX.Y.Z`, the version the users run), built from that tag;
4. then the other components: `scamprint`, `push`, `docs`.

A step that fails stops the steps that need it, reported *not run*: no portal or app test
without an image, no app test when the portal fails (`--keep-going` runs them anyway).

| Suite | Repository | Build | End-to-end tests |
|---|---|---|---|
| `image` | [Carbure](https://github.com/carbure-org/Carbure) | Docker image `carbure-release/server:test` (`docker/Dockerfile`) | — |
| `portal` | [Carbure](https://github.com/carbure-org/Carbure) | — (the image of `image`) | The portal tests (`tests/e2e`, Playwright) in Docker |
| `android` | Carbure-app-android (private) | `assembleDebug` (play and foss) | `e2e/run.sh` of the app: compatibility with the server |
| `android-release` | Carbure-app-android, Carbure at its latest release | Docker image `carbure-release/server:release` from the tag (`SERVER_RELEASE=vX.Y.Z`: another one) | `e2e/run.sh` of the app against the server the users run |
| `ios` | Carbure-app-ios (private) | Xcode (macOS only) | `e2e/run.sh` of the app, in the simulator: compatibility with the server and UI tests |
| `scamprint` | [Carbure-scamprint](https://github.com/carbure-org/Carbure-scamprint) | — | `bsl-fr.yaml` is read by the YAML reader of the server |
| `push` | Carbure-push (private) | Docker image `carbure-release/push:test` | The relay starts with MariaDB and Redis, `/v1/health` answers, its database is read |
| `docs` | [Carbure-docs](https://github.com/carbure-org/Carbure-docs) | `mkdocs build --strict` | Every page and link builds |

The mobile suites start the server with the app's own script, on the image built by the
`image` suite: every suite of a run tests the same server.

## Getting started

Clone this repository anywhere: by default a run tests the `main` branch of every
repository, fetched from GitHub into `.work/`. With `--local`, it tests the checkouts next
to it instead, as they are:

```
~/Workspace/carbure/
├── Carbure/
├── Carbure-app-android/
├── Carbure-app-ios/
├── Carbure-push/
└── Carbure-release/   ← this repository
```

```bash
./run.sh                                # every suite on main: image, portal, apps, then the others
./run.sh --only image,portal,android    # some suites, always in the pipeline order (--list)
./run.sh --server v1.14.0 --android latest --ios my-branch
                                        # the version of each component: a tag, a branch, a commit
                                        # or latest (highest tag vX.Y.Z); default main. Options
                                        # --server --push --android --ios --docs --scamprint
./run.sh --ref Carbure=v1.14.0          # the same, by repository name (repeatable)
./run.sh --server-release v1.13.0       # the server release of android-release (default latest)
./run.sh --local                        # the local checkouts, uncommitted changes included
./run.sh --keep-going                   # test the apps even when the portal fails
./run.sh --keep                         # keep stacks, images and .work/ (portal: http://127.0.0.1:8093/portal/)
./run.sh --clean                        # remove what an interrupted or --keep run left
```

On GitHub, **Actions › End-to-end tests › Run workflow** takes the same choices, one field
per component (server, Android app, relay, documentation, ScamPrint, server release of
`android-release`); iOS runs on a Mac only. The report and its evidence are attached to the
run.

Requirements: Docker (Docker Desktop on macOS), and for the mobile suites a JDK with the
Android SDK (Android Studio) and Xcode. Every run starts by building the image of the
server (the first time with woob: a few minutes, then the Docker cache).

### Release report

Every run, failed or interrupted (Ctrl+C) included, leaves a folder
`reports/<date>_<time>/` (`reports/latest/` points to the last one; the last 10 are kept,
`REPORTS_KEPT`), with what is needed to understand what happened:

```
reports/2026-12-20_14-50-38/
├── release-report.md        the report, in English, also printed at the end of the run
├── components.tsv           repositories and commits tested
├── logs/<suite>.log         full log of each suite
├── portal/html/             Playwright report (npx playwright show-report portal/html)
├── portal/results/          screenshots, traces and error context of failed and flaky tests
├── portal/api.log, db.log   logs of the server and of its database during the tests
├── android/tests-html/      test report of the Android app, tests-junit/ its JUnit results
├── android-release/         the same, against the latest release of the server
├── ios/*.xcresult           result bundle of the iOS app (open in Xcode)
└── push/stack.log           logs of the relay, its database and Redis
```

`release-report.md` gives:

- **Verdict**: ✅ **READY** (every suite passed on the `main` commits, nothing left out),
  ⚠️ **READY WITH GAPS** (nothing failed, but the run did not cover everything: a suite
  skipped such as iOS off macOS, `--only`, `--local`, `PORTAL_ARGS`, `CARBURE_IMAGE`), or
  ❌ **NOT READY** (a suite failed or could not run). Exit code 1 only when not ready.
- **Suites**: what each one verifies, its result and its counts (Playwright tests, APKs
  built, compatibility tests of the apps, pages of the docs…), with the names of the failed
  and flaky portal tests. A test suite that ran no test is failed.
- **Evidence**: links to the files above.
- **Components**: repository, source (GitHub ref or local checkout), commit and version.
- **Failures**: the last lines of the log of each failed suite.

### Cleanup

At the end of a run, failed or interrupted (Ctrl+C) included, everything else it created
is removed: the containers and volumes of the tests, `.work/` (clones), the Xcode build of
the iOS clone and the images it built (`carbure-release/server:test`,
`carbure-release/server:release`, `carbure-release/push:test`). The pulled images (MariaDB, Redis, Playwright, Python) are
kept as a cache, and so is the Docker build cache. `--keep` keeps everything for
debugging; `./run.sh --clean` then removes it. With `--local`, the builds of the apps write
in their own checkouts (`app/build/`, `build/`, ignored by Git), as a build from Android
Studio or Xcode does.

| Variable | Use |
|---|---|
| `PORTAL_ARGS` | Arguments of `playwright test`, e.g. `specs/auth.spec.js` or `--shard=1/4` |
| `CARBURE_IMAGE` | Another image of the server (e.g. `ltoinel/carbure:latest`, the published one): the `image` suite is then skipped |
| `REPORTS_KEPT` | Number of report folders kept in `reports/` (10) |
| `WORKSPACE` | Folder of the local checkouts for `--local` (default: the parent of this repository) |
| `CARBURE_TESTS_TOKEN` | Token to clone the private repositories (CI) |
| `DOCKER_RUN_ARGS`, `PORTAL_COMPOSE_OVERRIDE` | Extra options of the containers (a proxy and its certificate) |

## Release

The **Release** workflow (Actions › Release › Run workflow) takes the version of the server
(`1.15.0`) and, optionally, the Android app:

1. runs every suite on the commits of `main`, resolved once, so that the commit tagged is
   the one tested;
2. waits for the approval of a reviewer of the `release` environment;
3. tags `vX.Y.Z` on the tested commit of Carbure, whose own release workflow publishes the
   Docker image and the GitHub release, and waits for it to succeed;
4. starts the update of the YunoHost package (a pull request on carbure_ynh);
5. if asked, tags `v<versionName>` on the tested commit of the Android app, whose release
   workflow builds the App Bundle (Google Play) and the APK (F-Droid).

The iOS app has no CI: run `./run.sh --only ios` on a Mac, then release it from Xcode.

Setup of the repository: a secret `CARBURE_RELEASE_TOKEN` (GitHub App or fine-grained token:
Contents read on every repository, Contents write on Carbure and Carbure-app-android,
Actions write on carbure_ynh; a tag made by the default `GITHUB_TOKEN` starts no workflow),
and an environment `release` with required reviewers.

## Roadmap

Toward an industrial release pipeline, one issue per step:

1. [Upgrade tests](https://github.com/carbure-org/Carbure-release/issues/2): previous release installed, upgraded to the new one, data checked (SQL migrations, YunoHost).
2. [Frozen release candidate](https://github.com/carbure-org/Carbure-release/issues/3): a tagged `rc` commit tested, then exactly its artifacts published.
3. [Supply chain](https://github.com/carbure-org/Carbure-release/issues/4): SBOM, signatures and provenance of the image, the APK and the relay; Trivy and secret scan on every component.
4. [Progressive rollout and rollback](https://github.com/carbure-org/Carbure-release/issues/5): beta channel (TestFlight, Play internal testing, Docker `beta`), promotion, documented rollback.
5. [Non-functional tests](https://github.com/carbure-org/Carbure-release/issues/6): baseline performance, apps against the previous server and the other way round.
6. [iOS in CI](https://github.com/carbure-org/Carbure-release/issues/7): the iOS suite runs only on a Mac today.

## Development

```
run.sh            entry point: options, the suites as a pipeline, summary
repos.conf        repositories and default refs
lib/common.sh     checkouts (GitHub, branch, tag, commit, local), images built by the run
lib/android.sh    build environment and server compatibility tests of the Android app
lib/report.sh     release report and verdict
suites/<name>.sh  one suite: build, then end-to-end tests
stack/*.yml       Docker Compose stacks of the suites
.github/workflows e2e.yml (by hand, release), release.yml, lint.yml (pull requests)
```

A new suite is a `suites/<name>.sh` (exit 0: passed, 2: skipped on this machine, other:
failed) declared in `run.sh`, in `ALL_SUITES` (its place in the pipeline) and in `needs`
(the steps it needs). Lint: `shellcheck -x run.sh lib/*.sh suites/*.sh`.

## Support

<p>
  <a href="https://discord.gg/QsxYw4Rx9D"><img src="https://img.shields.io/badge/Discord-Join%20the%20server-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Join the Carbure Discord server"></a>
  <a href="https://www.youtube.com/@carbure-org"><img src="https://img.shields.io/badge/YouTube-Watch%20the%20videos-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="Watch the Carbure videos on YouTube"></a>
</p>

Questions and help on [Discord](https://discord.gg/QsxYw4Rx9D). A failing suite that is
not a bug of a component? [Open an issue](https://github.com/carbure-org/Carbure-release/issues).

## Contributing

Contributions are welcome, through a pull request or an issue. A test of a component goes
in the repository of that component; this repository only builds, starts and connects them.
See [AGENTS.md](AGENTS.md) for the conventions shared by every Carbure repository.

## License

[MIT](LICENSE) © Carbure.
