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

## Commits on this branch (vs. `upstream/main`)

```
790cd3f49 Revert "Switch to the standalone Sonar Cryptography library (#402)"
c8d2cdae0 feat: support self-hosted/enterprise Git hosts via explicit provider override
8414666f3 feat: add HTTPS reverse-proxy deployment and local-build Makefile targets
```

## Known follow-ups

- Running this branch's deployment requires building the backend/frontend
  images locally (`make local`/`make https`, etc.) - no published `ghcr.io`
  tag includes the Go-support revert.
- No upstream issue currently tracks restoring Go support officially; worth
  filing one if this needs to be maintained long-term rather than carried as
  a local revert.
