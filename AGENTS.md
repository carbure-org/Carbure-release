# AGENTS.md

Rules for coding agents and contributors on Carbure Release (same conventions as
[Carbure](https://github.com/carbure-org/Carbure/blob/main/AGENTS.md)).

## Project

End-to-end tests of every component of Carbure together (server, push relay, Android and
iOS apps, documentation, ScamPrint), and the workflow that releases Carbure only when they
all pass. Bash and Docker Compose, no application code: it builds the components, starts
them and runs the end-to-end tests **of their own repositories**. Private repository, MIT.

## Specifications and documentation

The specifications of Carbure and the user documentation live in
[carbure-org/Carbure-docs](https://github.com/carbure-org/Carbure-docs), published on
[carbure.org](https://carbure.org/) (page **Développement** for the tests and releases). The
end-to-end tests of each component are described in its repository (`tests/e2e/README.md`
of Carbure, `e2e/README.md` of the apps).

## Layout

| Path | Content |
|---|---|
| `run.sh` | Entry point: options, the suites as a pipeline (image, portal, apps, then the others; a failed step stops the steps that need it), report folder `reports/<date>_<time>/` (release-report.md, logs, evidence), cleanup in a trap |
| `repos.conf` | Repositories tested and their default refs |
| `lib/common.sh` | Checkouts (GitHub by default, branch, tag, commit, `--local`), images built by the run |
| `lib/android.sh` | JDK and SDK of the Android app, its server compatibility tests (suites `android`, `android-release`) |
| `lib/report.sh` | Release report (English) and verdict: READY, READY WITH GAPS, NOT READY |
| `suites/<name>.sh` | One suite (`image`, `portal`, `android`, `android-release`, `ios`, `scamprint`, `push`, `docs`): build, then end-to-end tests. Exit 0 passed, 2 skipped, other failed |
| `stack/*.yml` | Docker Compose stacks of the suites (`portal.yml`, `push.yml`) |
| `.github/workflows/` | `e2e.yml` (by hand, called by the release; not on PRs, no nightly run), `release.yml`, `lint.yml`, `pr-title.yml` |

## Commands

```bash
./run.sh --list                         # the suites
./run.sh --only image,portal            # the image, then the portal, on main
./run.sh --local --only portal          # the local checkouts, as they are
./run.sh --ref Carbure=v1.14.0          # another ref of a repository
PORTAL_ARGS=specs/auth.spec.js ./run.sh --only portal
shellcheck -x run.sh lib/*.sh suites/*.sh
```

## Local environment

- LF line endings. Scripts run on the Bash 3.2 of macOS: no associative arrays, no `mapfile`.
- `reports/` (release reports) and `.work/` (clones, logs, removed at the end of a run) are
  local and ignored.
- Machine-specific notes go in an untracked `CLAUDE.local.md`, not here.

## Rules

- **Tests**: the CI of every carbure-org repository runs only the lint and the unit tests
  (and builds). End-to-end tests run only in
  [Carbure-release](https://github.com/carbure-org/Carbure-release), on the complete
  environment (`./run.sh`: every component together, before a release); a component keeps
  its end-to-end tests in its repository, but no CI job of its own runs them.
- **No duplicated test**: a test of a component goes in its repository; a suite here calls
  it (e.g. `e2e/run.sh` of the apps). Only the tests **between** components live here.
- **No duplicated image**: the suites build the images of the components from their own
  Dockerfiles (the server's `docker/Dockerfile`, the relay's), under temporary tags
  `carbure-release/server:test`, `carbure-release/server:release` (latest release of the
  server) and `carbure-release/push:test` removed at the end, and use
  the MariaDB of the server's `docker-compose.yml`; never an image of their own, and never
  the `carbure:dev` of the developer's stack.
- A run is a pipeline: the image of the server is always built first from the commit under
  test (suite `image`), then the portal end-to-end tests, then the apps. Every suite of a
  run tests the **same** server; the release tags the **commit that was tested**
  (resolved once in `e2e.yml`), never a branch head read later.
- **A run leaves only its report folder** (`reports/<date>_<time>/`: report, logs, evidence):
  everything else it creates (stacks, volumes, `.work/`, images built) is removed in the
  `cleanup` trap, also on failure and Ctrl+C. A suite copies its evidence (logs of its
  containers, test reports, screenshots) to `$REPORT/<suite>/` before its stack or clone is
  removed, and writes nothing in a checkout of the user.
- The verdict is READY only when every suite passed on GitHub commits; a test suite that
  ran no test is failed (`tests_ran` in `lib/report.sh`).
- Nothing is published without the approval of the `release` environment. A token is never
  printed nor written in a clone (`repo_url`, `git fetch` with the URL only).
- Docker only on the machine (plus a JDK / Xcode for the apps): no PHP, Node or browser
  installed by a suite.
- Scripts pass ShellCheck; actions pinned by commit SHA with the version in a comment.

## README

Shared by every carbure-org repository:

- `README.md` in English, `README.fr.md` its French version, changed together; a language
  switch at the top of both.
- Header, in this order: icon, title, language switch, tagline, highlights line, call to
  action (demo or store buttons), badges, then the YouTube video of the project if it has
  one (server: the teaser; mobile apps: the mobile video).
- Badges, flat style, in this order: CI (one or more workflows) · version · platform ·
  stack · docs · license.
- Chapters, in this order: Features, the presentation chapters of the project, Getting
  started, its technical chapters, Development, Support, Contributing, License (in French:
  Fonctionnalités, Démarrer, Développement, Assistance, Contribuer, Licence).
- The Carbure README presents the server; each mobile app is presented in its own
  repository; the organization profile (`carbure-org/.github`) presents the whole project.

## Issues, branches, PRs and commits

- Every change starts from an issue; the PR says `Closes #<n>`.
- Never push to `main` (it holds the release workflow): branch from `origin/main` as
  `<type>/<issue>-<short-topic>`.
- PRs are squash-merged and the **PR title becomes the commit of `main`**: it follows
  [Conventional Commits](https://www.conventionalcommits.org/), checked by CI:
  `type(scope): description`
  — English, imperative, lowercase start, no final period (types `feat`, `fix`,
  `security`, `perf`, `refactor`, `docs`, `test`, `ci`, `chore`, `build`, `revert`;
  breaking change `type(scope)!: …`). E.g. `feat(suites): add the yunohost suite`.
- Commit messages inside a branch: same format; body = bullet list of changes.
- A PR that takes up someone else's work credits them: the squash commit ends with
  `Co-authored-by: Name <id+login@users.noreply.github.com>`, and the PR body says where
  the work comes from.
- Label the PR with its kind (`enhancement`, `bug`, `documentation`…).

## Definition of done

- `shellcheck -x run.sh lib/*.sh suites/*.sh` clean; `docker compose -f stack/<file> config`
  valid.
- The suite changed was run (`./run.sh --only <suite>`), its result in the PR.
- `README.md` and `README.fr.md` updated together when a suite, an option or the release
  changes.
