# Branch notes: `llaborde-20261211`

## Goal

Run a personal CBOMkit instance that:
1. Can still scan Go repositories, which upstream dropped support for in 2.4.0/2.5.0.
2. Supports specifying a code hosting provider explicitly, for repos hosted on
   GitHub Enterprise Server (GHES) or other self-hosted/enterprise Git instances
   whose hostname can't be auto-detected.
3. Is reachable remotely over HTTPS only (port 443), from a lab server behind a
   firewall that only allows SSH (22) and HTTPS (443), without SSH tunneling.

This branch is based on upstream `main` (latest, including 2.4.0/2.5.0 changes:
Flyway-managed schema, app-bootstrap-core 1.4.0, Quarkus 3.39.2), with the
Go-support removal reverted on top, plus the GHES and HTTPS-deployment work.

## What was done, in order

1. **Diagnosed the original build failure** on a separate HPE-GHEC-identity
   clone (`~/Git/GitHub/cbomkit/cbomkit`): missing `JAVA_HOME` (no JDK
   installed), then missing GitHub Packages credentials in `~/.m2/settings.xml`
   for the `org.pqca:cbomkit-lib` dependency, then a PAT missing the
   `read:packages` scope.

2. **Added GHES/self-hosted Git provider support** in the frontend
   (commit `c8d2cdae0`): an explicit provider override (auto / GitHub / GitLab /
   Bitbucket Cloud / Bitbucket Server) in the "Specify the code origin" prompt,
   since auto-detecting the host from the Git URL fails for enterprise
   instances on custom domains. Added a dedicated warning when a code link
   can't be built at all.

3. **Diagnosed a GHEC clone failure** (`git-upload-pack not permitted`): caused
   by the PAT's per-org SSO authorization lapsing (EMU/SAML session expiry),
   not an invalid token. Fixed by re-authorizing SSO for the org.

4. **Built an HTTPS reverse-proxy deployment** (commit `8414666f3`):
   `docker-compose-https.yaml` + `deploy/remote-proxy/default.conf`, an nginx
   proxy terminating TLS on 443 and exposing CBOMkit under a `/cbomkit/` path
   prefix. Backend/db/frontend are bound to `127.0.0.1` only; the reverse-proxy
   is the sole service published on the subnet.

5. **Discovered the Go-scanning regression**: scans of Go repositories returned
   zero assets on the published `2.5.0` image. Root cause: PR
   [cbomkit/cbomkit#402](https://github.com/cbomkit/cbomkit/pull/402) replaced
   `org.pqca:cbomkit-lib` with a standalone Sonar Cryptography library that
   only supports Java/Python/C#, dropping Go to avoid redistributing the
   SSAL-licensed SonarGo analyzer.

6. **Moved the work to this personal fork** (`llaborde63/cbomkit`, via
   `~/Git/GitHubPerso/fork/`) to avoid using the HPE GHEC identity for a
   personal/PQCA open-source contribution, per `~/Git/GIT-DOC.md`'s
   directory-based account routing.

7. **Branched off latest `upstream/main` and reverted PR #402**
   (commit `790cd3f49`, `git revert --no-edit 8485529ed`), restoring Go
   scanning while keeping every other upstream improvement since then
   (Flyway, app-bootstrap-core 1.4.0, Quarkus 3.39.2). Resolved one content
   conflict in `README.md` (kept the current docs, since the reverted section
   had since been moved to `docs/OPA_COMPLIANCE.md`).

8. **Replayed the GHES UI + HTTPS deployment changes** on top of the reverted
   branch via a patch (`git apply --3way`), reconciling `Makefile` and
   `docker-compose.yaml` conflicts against upstream's newer
   `.env.development`/`.env.production`-file convention (replacing the old
   inline `env VAR=value ...`/`POSTGRESQL_AUTH_*` style). Added
   `build-local-images`, `local`/`local-detached`/`local-down`, and
   `https`/`https-detached`/`https-down` Makefile targets, all building from
   the local working copy, since only a locally-built image includes the
   Go-support revert - no published tag has it.

9. **Validated the revert**: `./mvnw clean package` compiles cleanly; all 42
   tests pass once a Postgres instance is available (the only failures
   without one are `Connection to localhost:5432 refused`, an environment
   prerequisite, not a library incompatibility).

10. **Fixed two Makefile gaps surfaced by actually running `make https` end to
    end** (commit `5dd4e3918`):
    - Upstream's refactored Makefile hardcodes `$(ENGINE)-compose`, assuming
      the standalone `docker-compose` binary is installed. This host only has
      the `docker compose` plugin subcommand. Restored the old
      `COMPOSE := $(shell command -v $(ENGINE)-compose ... || echo "$(ENGINE) compose")`
      fallback-detection and replaced every `$(ENGINE)-compose` with
      `$(COMPOSE)` across all targets (not just the new ones).
    - Added a `SKIP_TESTS` option (`make https SKIP_TESTS=true`) to bypass
      the test suite when building images. Three tests
      (`GitServiceTest.testGitCloneFail`, `PurlResolverTest.testDepsDevResolve`,
      `PurlResolverTest.testNormalizeResolve`) hit external hosts
      (`svn.apache.org`, `api.deps.dev`) directly over plain Java/JGit HTTP
      clients that don't pick up the `http_proxy`/`https_proxy` env vars the
      way `curl`/Maven do, so they stall for minutes and fail behind this
      host's corporate proxy. These are environment-only failures, not real
      regressions - confirmed separately that the full suite passes when a
      Postgres instance is reachable.

11. **Ran the full stack end-to-end successfully**: built `ghcr.io/cbomkit/cbomkit:local`
    and `ghcr.io/cbomkit/cbomkit-frontend:local` from this branch, brought up
    `docker-compose-https.yaml` (db -> backend -> frontend -> reverse-proxy),
    confirmed `https://llaborde-srv3.us.rdlabs.hpecorp.net/cbomkit/` serves the
    frontend and API (`HTTP 200`), and scanned a real mixed Python/Go repo
    (`github.hpe.com/hpe/product-data-collection`) - Go source was indexed,
    scanned (`org.sonar.go.report.GoProgressReport`), detected `SHA-256`
    usage, and a CBOM was stored. This confirms the Go-support revert works
    for actual repositories, not just the test suite.

## Commits on this branch (vs. `upstream/main`)

```
790cd3f49 Revert "Switch to the standalone Sonar Cryptography library (#402)"
c8d2cdae0 feat: support self-hosted/enterprise Git hosts via explicit provider override
8414666f3 feat: add HTTPS reverse-proxy deployment and local-build Makefile targets
3655c8530 docs: add branch notes summarizing goal and work done on llaborde-20261211
5dd4e3918 fix: restore docker-compose fallback detection, add SKIP_TESTS option
b754976f0 docs: update branch notes with Makefile fixes and end-to-end validation
```

Pushed to `origin` (your personal fork, `llaborde63/cbomkit`) through `3655c8530`
only as of writing - the last two commits (`5dd4e3918`, `b754976f0`) are local-only;
run `git push` to sync them.

## Current runtime state (as of this writing)

The full stack is **currently running** on this host (`llaborde-srv3`), started via
`make https SKIP_TESTS=true` from this repo directory:

```
cbomkit-reverse-proxy-1   Up
cbomkit-backend-1         Up
cbomkit-frontend-1        Up
cbomkit-db-1              Up (healthy)
```

- Reachable at https://llaborde-srv3.us.rdlabs.hpecorp.net/cbomkit/
- Images in use: `ghcr.io/cbomkit/cbomkit:local` and
  `ghcr.io/cbomkit/cbomkit-frontend:local`, built from this branch (not pulled).
- A real scan of a mixed Python/Go repo already succeeded and is stored in
  `cbomkit_pg-volume` (see item 11 above) - the DB is not empty.
- `.env.production` (gitignored, not committed) exists in this directory with
  `DB_USERNAME=cbomkit` / `DB_PASSWORD=cbomkit` - required for any `make
  https*`/`make production*` target to run; recreate from
  `.env.production.example` if missing.
- To stop: `make https-down`. To rebuild/restart after further changes:
  `make https-detached SKIP_TESTS=true` (append `SKIP_TESTS=true` to avoid the
  proxy-blocked network tests described in item 10).

## Known limitations (don't re-attempt without new info)

- The in-modal inline code preview (`GithubEmbed.vue`, via the third-party
  `emgithub.com` widget) **cannot** work for GHES/self-hosted sources - the
  widget is hardcoded to GitHub.com's raw-content APIs. Only the "View code"
  button (opens a new tab via the provider-aware link in `general.js`) works
  for GHES. This was investigated and confirmed, not just assumed.
- Host environment prerequisites (JDK 21 at `/usr/lib/jvm/java-21-openjdk-amd64`
  + `JAVA_HOME` exported in `~/.bashrc`, `~/.m2/settings.xml` with GitHub
  Packages credentials and an HPE corporate proxy block) are already set up on
  `llaborde-srv3` from earlier troubleshooting in a separate GHEC-identity
  clone (`~/Git/GitHub/cbomkit/cbomkit`) - shouldn't need to be redone unless
  starting on a different host.

## Known follow-ups

- Running this branch's deployment requires building the backend/frontend
  images locally (`make local`/`make https`, etc.) - no published `ghcr.io`
  tag includes the Go-support revert.
- No upstream issue currently tracks restoring Go support officially; worth
  filing one if this needs to be maintained long-term rather than carried as
  a local revert.
- The Makefile fix (item 10 above) is still uncommitted as of this note -
  commit it before opening a PR.
- `.env.production` was created locally with throwaway `cbomkit`/`cbomkit`
  credentials for testing; not committed (gitignored), but worth confirming
  before any shared/production use.
