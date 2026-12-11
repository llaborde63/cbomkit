# extract cbomkit version tag from latest GitHub release
VERSION := $(shell curl -s https://api.github.com/repos/cbomkit/cbomkit/releases/latest | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
# tag used for images built from the local working copy; needed because the published images (2.4.0+)
# dropped Go scanning support (see https://github.com/cbomkit/cbomkit/pull/402), which this branch reverts
LOCAL_VERSION ?= local
# set engine to use for build and compose, default to docker
ENGINE ?= docker
# prefer the standalone <engine>-compose binary if present, else fall back to the '<engine> compose' plugin subcommand
COMPOSE := $(shell command -v $(ENGINE)-compose >/dev/null 2>&1 && echo "$(ENGINE)-compose" || echo "$(ENGINE) compose")
# set to 'true' (e.g. 'make https SKIP_TESTS=true') to skip the test suite when building the
# backend; some tests hit the network directly (GitService/PurlResolver/MavenPackageFinder)
# and can stall for minutes behind a proxy that isn't transparent to JGit/plain Java clients
SKIP_TESTS ?= false
MVN_TEST_FLAG := $(if $(filter true,$(SKIP_TESTS)),-DskipTests,)

# build the backend
build-backend:
	./mvnw clean package $(MVN_TEST_FLAG)

.PHONY: check-db-migrations
check-db-migrations:
	./mvnw -Dtest=FlywayMigrationTest,ScanResultLanguagePersistenceTest test

# build the container image for the backend
build-backend-image: build-backend
	$(ENGINE) build \
		-t cbomkit:${VERSION} \
		-f src/main/docker/Dockerfile.jvm \
		. \
		--load
# build the frontend's static files (dist/) from local source
build-frontend:
	cd frontend && npm ci && npm run build
# build the container image for the frontend
build-frontend-image: build-frontend
	$(ENGINE) build \
		-t cbomkit-frontend:${VERSION} \
		-f frontend/docker/Dockerfile \
		./frontend \
		--load
# build backend + frontend images from the local working copy, tagged so docker-compose.yaml uses them instead of pulling from GHCR
build-local-images: build-backend build-frontend
	$(ENGINE) build \
		-t ghcr.io/cbomkit/cbomkit:$(LOCAL_VERSION) \
		-f src/main/docker/Dockerfile.jvm \
		. \
		--load
	$(ENGINE) build \
		-t ghcr.io/cbomkit/cbomkit-frontend:$(LOCAL_VERSION) \
		-f frontend/docker/Dockerfile \
		./frontend \
		--load

# run the dev setup using docker/podman compose
dev:
	@[ -f .env.development ] || (echo "ERROR: .env.development not found. Copy .env.development.example to .env.development and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.development --profile dev up -d

dev-backend:
	@[ -f .env.development ] || (echo "ERROR: .env.development not found. Copy .env.development.example to .env.development and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.development --profile dev-backend up -d

dev-frontend:
	@[ -f .env.development ] || (echo "ERROR: .env.development not found. Copy .env.development.example to .env.development and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.development --profile dev-frontend up

# run the prod setup using $(ENGINE) compose
production:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.production --profile prod up

# run the prod setup detached, keeping cbomkit running in the background
production-detached:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.production --profile prod up -d

# stop and remove containers started by production/production-detached, keeping volumes intact
production-down:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	$(COMPOSE) --env-file .env.production --profile prod down

# run the prod setup behind an HTTPS reverse proxy (see docker-compose-https.yaml), using locally-built images (see LOCAL_VERSION above)
https: build-local-images
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production -f docker-compose-https.yaml up

# same as https, detached
https-detached: build-local-images
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production -f docker-compose-https.yaml up -d

# stop and remove containers started by https/https-detached, keeping volumes intact
https-down:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production -f docker-compose-https.yaml down

# build images from the local working copy (backend + frontend) and run the full stack in the foreground
local: build-local-images
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production --profile prod up

# build images from the local working copy (backend + frontend) and run the full stack detached
local-detached: build-local-images
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production --profile prod up -d

# stop and remove containers started by local/local-detached, keeping volumes intact
local-down:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	CBOMKIT_VERSION=$(LOCAL_VERSION) $(COMPOSE) --env-file .env.production --profile prod down

edge:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	$(ENGINE) pull ghcr.io/cbomkit/cbomkit:edge
	$(ENGINE) pull ghcr.io/cbomkit/cbomkit-frontend:edge
	CBOMKIT_VERSION=edge $(COMPOSE) --env-file .env.production --profile prod up

coeus:
	@[ -f .env.development ] || (echo "ERROR: .env.development not found. Copy .env.development.example to .env.development and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} CBOMKIT_VIEWER=true $(COMPOSE) --env-file .env.development --profile viewer up

ext-compliance:
	@[ -f .env.development ] || (echo "ERROR: .env.development not found. Copy .env.development.example to .env.development and fill in your values." && exit 1)
	CBOMKIT_VERSION=${VERSION} $(COMPOSE) --env-file .env.development --profile ext-compliance up

deploy:
	@[ -f .env.production ] || (echo "ERROR: .env.production not found. Copy .env.production.example to .env.production and fill in your values." && exit 1)
	@set -a; . ./.env.production; set +a; \
	[ -n "$$CLUSTER_DOMAIN" ] || (echo "ERROR: CLUSTER_DOMAIN is not set in .env.production" && exit 1); \
	[ -n "$$DB_USERNAME" ] || (echo "ERROR: DB_USERNAME is not set in .env.production" && exit 1); \
	[ -n "$$DB_PASSWORD" ] || (echo "ERROR: DB_PASSWORD is not set in .env.production" && exit 1); \
	printf "common:\n  clusterDomain: \"%s\"\npostgresql:\n  auth:\n    username: \"%s\"\n    password: \"%s\"\n" \
		"$$CLUSTER_DOMAIN" "$$DB_USERNAME" "$$DB_PASSWORD" | \
	helm install cbomkit \
		-f - \
		--set backend.tag=${VERSION} \
		--set frontend.tag=${VERSION} \
		./chart

undeploy:
	helm uninstall cbomkit

