# AGENTS.md

Guide for AI coding agents working in this folder. Talk to the user in English unless they write in another language.

## What this folder is

`personal-porto/` is a **Docker wrapper** with its own git repo (`git@github.com:senriki/PersonalPortfolioWebsite-docker.git`). It tracks only the Docker setup; `apps/`, `.env` and `data/` contents are gitignored.
`apps/` is a clone of the app repo (`git@github.com:Coffet/PersonalPortfolioWebsite.git`), the portfolio site behind coft.moe.

```
personal-porto/
├── apps/                     # app repo: Spring Boot source (git-tracked upstream)
├── docker/app/Dockerfile     # multi-stage: mvn package -> java -jar portfolio.war
├── docker/app/Dockerfile.dockerignore
├── docker/dev/Dockerfile     # JDK + Maven, apps/ bind-mounted, mvn spring-boot:run
├── docker/nginx/             # prod-like nginx: Dockerfile, self-signed cert hook, site template
├── data/database/            # SQLite: portfolio.db (+ -wal/-shm)
├── data/uploads/             # CMS uploads: projects/, gallery/, blog/
├── data/cv/                  # CV PDF served at /Chow_Cheuk_Wai_CV_AcaCert.pdf (not in git, copied by hand)
├── compose.yaml              # services: app (default), dev (profile "dev")
├── compose.prod.yaml         # override: nginx TLS + prod env/limits (make prod)
├── .env / .env.example       # ports, HOST_UID/GID, seed owner creds, JAVA_OPTS
├── Makefile                  # shortcuts, `make help`
├── make.cmd + scripts/make.ps1  # Windows equivalent of the Makefile (`.\make help`)
├── AGENTS.md / CLAUDE.md     # this guide
└── README.md                 # human-facing usage (English)
```

## Hard rules

1. **Never commit, push, stash, reset or change branches in `apps/`** unless the user explicitly asks. It is the upstream app repo, and its history is managed there, not from this wrapper.
2. **Docker/infra/tooling files go in the base folder**, never inside `apps/`. Do not add a Dockerfile, `.dockerignore`, `compose.yaml`, `.env`, `CLAUDE.md` or `AGENTS.md` to `apps/`.
3. Changing application code in `apps/src/**` is fine when the user asks for a fix or feature. Leave it as an uncommitted working-tree change and show `git -C apps diff --stat` at the end.
4. Never put real credentials in `apps/`. Seed credentials live only in the base `.env`.
5. Treat `data/` as user data. Do not delete `data/database/portfolio.db` or uploads without asking. `make reset-db` is destructive.
6. After any change, confirm `git -C apps status --short` shows only the changes you intended (build output in `apps/target/` is gitignored).

## App at a glance (`apps/`)

- Spring Boot 4.1, Java 17, packaged as an **executable WAR** with embedded Tomcat and **JSP** views (`src/main/webapp/WEB-INF/jsp/`).
- SQLite through `spring-boot-starter-jdbc` with plain `JdbcTemplate` (no JPA). Hikari pool size is 1 and WAL is on.
- Flyway migrations: `src/main/resources/db/migration/V*.sql`. Tables: `cms_users`, `projects`, `project_media`, `gallery_entries`, `gallery_media`, `blog_posts`, `audit_log`, `flyway_schema_history`.
- Spring Security form login. The CMS prefix is `/cmsmgmnt/**` (role OWNER). Everything else is public.
- Login lock: 5 failures -> about 15 minutes locked (`portfolio.security.login-lock-*`, column `cms_users.locked_until`).
- Actuator is on (`/actuator/health` is used by the Docker healthcheck).

Key files:

| Area | File |
|---|---|
| Config | `apps/src/main/resources/application.properties` |
| Properties binding (`portfolio.*`) | `apps/src/main/java/com/portfolio/studio/config/PortfolioProperties.java` |
| Security, CSP, CSRF, login handlers | `.../config/SecurityConfig.java` |
| `/uploads/**` and CV PDF static handlers | `.../config/WebConfig.java` |
| Public routes `/`, `/gallery`, `/work/{id}`, `/blog` | `.../controller/PublicController.java` |
| CMS routes `/cmsmgmnt/...` | `.../controller/StudioController.java` |
| Almost all business logic + SQL (~1000 lines) | `.../service/PortfolioService.java` |
| Upload saving (UUID filenames) | `.../service/MediaStorageService.java` |
| First-boot owner seed | `.../service/SeedDataInitializer.java` -> `PortfolioService.ensureStudioOwner()` |
| Frontend | `apps/src/main/resources/static/assets/{css,js,images}` |
| Upstream docs | `apps/README.md`, `apps/docs/LOCAL_CHECK.md` |
| Upstream VPS deploy (nginx + systemd) | `apps/deploy/`, `apps/.github/workflows/deploy.yml` |

`/cmsmgmnt` is hardcoded in many places (SecurityConfig, StudioController, studio JSPs, tests). A rename must change all of them (`grep -rn cmsmgmnt apps/src`).

## How Docker maps the app

The app resolves `storage/...` relative to its working directory. Compose overrides this with env vars so nothing is written into `apps/`:

| Setting | Upstream default | In Docker |
|---|---|---|
| `SPRING_DATASOURCE_URL` | `jdbc:sqlite:storage/database/portfolio.db` | `jdbc:sqlite:/data/database/portfolio.db` |
| `PORTFOLIO_STORAGE_UPLOAD_ROOT` | `storage/uploads` | `/data/uploads` |
| `PORTFOLIO_STORAGE_CV_ROOT` | `storage/cv` | `/data/cv` |
| Seed owner | `application-local.properties` (gitignored) | `PORTFOLIO_SEED_OWNER_USERNAME/PASSWORD` from `.env` |

`./data` is mounted at `/data` in both services. Containers run as `HOST_UID:HOST_GID` (1000), so host files stay owned by the user.

| | `app` | `dev` |
|---|---|---|
| Start | `make up` | `make dev` (foreground) |
| URL | http://localhost:8080 | http://localhost:8081 |
| Source | copied into image at build time | `apps/` bind-mounted at `/workspace` |
| JSP/CSS/JS change | `make up` (rebuild) | refresh the browser |
| Java change | `make up` (rebuild) | `make dev-compile` -> devtools restarts |
| Container name | `personal-porto-app-1` | `personal-porto-dev-1` |

Run only one mode at a time (`app`, `dev` or `prod`), because they share the same SQLite file.

### Prod-like mode (`compose.prod.yaml`)

`make prod` = `docker compose -f compose.yaml -f compose.prod.yaml up -d --build`. It mirrors the Linode VPS (everything except Cloudflare):

| VPS | Prod-like here |
|---|---|
| nginx :80 -> 301 -> :443, self-signed cert in `/etc/ssl/cf/<domain>.pem` | `nginx` service on `PROD_HTTP_PORT` 8088 / `PROD_HTTPS_PORT` 8443, cert auto-generated into the `certs` volume |
| `apps/deploy/nginx-site.example.conf` | `docker/nginx/templates/portfolio.conf.template` (same directives, see deviations in its header) |
| `snippets/portfolio-location.conf` symlink -> `portfolio-proxy.conf` | same symlink; the proxy snippet is `docker/nginx/templates/portfolio-proxy.snippet.template` (targets `app:8080`) |
| `portfolio-forefront.conf` / `portfolio-unpaid.conf`, `/var/www/forefront`, `/var/www/unpaid` | **same files**, mounted read-only from `apps/deploy/` |
| `sudo portfolio-site-mode app\|forefront\|unpaid` | `make prod-mode MODE=...` (`docker/nginx/portfolio-site-mode.sh`, `nginx -s reload` instead of systemctl); start-up mode is `PROD_NGINX_MODE` |
| HTTP/2 deliberately off | no `http2 on;`, so `prod-check` should report HTTP 1.1 |
| `apps/deploy/nginx-security-headers.conf` | **same file**, mounted read-only |
| Java only on 127.0.0.1:8080 (ufw) | `app` port not published, reachable only through nginx |
| `Environment=SERVER_FORWARD_HEADERS_STRATEGY=native`, `..._COOKIE_SECURE=true`, `..._SAMESITE=lax` | same env vars |
| `java -Xms256m -Xmx768m`, 1 GB / 1 vCPU Nanode | same `JAVA_OPTS`, `mem_limit: 1g`, `cpus: 1` |
| CI `./mvnw verify` before the WAR ships | tests run in the image build (`PROD_SKIP_TESTS=false`) |

URL: `https://porto.localhost:8443` (browsers resolve `*.localhost` to 127.0.0.1; accept the self-signed cert). `PROD_DOMAIN` is deliberately not plain `localhost`: prod sends HSTS, which would force `http://localhost:8080` onto HTTPS. With curl, use `-k --resolve porto.localhost:8443:127.0.0.1`.

`make prod-check` smoke-tests the redirect, TLS, `/actuator/health`, headers, and that 8080 is not published. `make up` switches back to plain mode (it removes the nginx container).

**Known prod quirk that this mode reproduces:** Spring Security *and* nginx both emit `Content-Security-Policy`, `Strict-Transport-Security` and `X-Frame-Options`, so every response carries two CSPs. Browsers enforce **both** (the intersection). So a source must be allowed in `SecurityConfig.java` **and** in `apps/deploy/nginx-security-headers.conf`: e.g. `cdn.jsdelivr.net` and `ui-avatars.com` (nginx only) and `img-src https://api.github.com` (Spring only) are effectively blocked. When debugging a CSP violation, check the browser console in prod-like mode, not plain mode (plain mode only has Spring's CSP).

## Commands

```bash
make help                 # list targets
make up / make down       # start app / stop everything
make dev                  # hot-reload mode on :8081
make test                 # mvn test in a throwaway container (tests use temp DB/uploads)
make prod / prod-down     # prod-like stack (nginx TLS + headers) on https://porto.localhost:8443
make prod-check           # smoke test of the prod-like stack
make prod-mode MODE=forefront   # maintenance page (app|forefront|unpaid), like portfolio-site-mode
make prod-logs            # nginx + app logs
make logs                 # docker compose logs -f app
make rebuild              # no-cache rebuild
make pull                 # git -C apps pull --ff-only (only when the user asks)
docker compose ps
docker compose logs --tail=200 app | grep -iE "error|exception|warn"
docker compose exec app sh
docker inspect -f '{{.State.Health.Status}}' personal-porto-app-1
curl -s localhost:8080/actuator/health
```

Single test: `docker compose --profile dev run --rm --no-deps dev mvn -B -ntp test -Dtest=PortfolioServiceSlugTests`

## Debugging playbook

**Verify a change end to end.** Rebuild or recompile, wait until healthy, then curl the page:
```bash
make up && until [ "$(docker inspect -f '{{.State.Health.Status}}' personal-porto-app-1)" = healthy ]; do sleep 2; done
curl -s -o /dev/null -w "%{http_code}\n" localhost:8080/
```

**Log in to the CMS with curl** (CSRF token is a hidden `_csrf` input on the sign-in page):
```bash
set -a; . ./.env; set +a; J=$(mktemp)
T=$(curl -s -c $J localhost:8080/cmsmgmnt/sign-in | grep -o 'name="_csrf" value="[^"]*"' | sed 's/.*value="//;s/"//')
curl -s -b $J -c $J -o /dev/null -w "%{http_code} %{redirect_url}\n" \
  --data-urlencode "username=$PORTFOLIO_SEED_OWNER_USERNAME" \
  --data-urlencode "password=$PORTFOLIO_SEED_OWNER_PASSWORD" \
  --data-urlencode "_csrf=$T" localhost:8080/cmsmgmnt/sign-in   # expect 302 -> /cmsmgmnt/dashboard
curl -s -b $J localhost:8080/cmsmgmnt/dashboard | head
```
A POST to `/cmsmgmnt/**` also needs `_csrf`, and multipart forms need it as a form field.

**Inspect the database.** `sqlite3` is not installed on the host (`sudo apt install sqlite3` if needed). Read-only queries are safe while the app runs. Stop the app before writes:
```bash
sqlite3 data/database/portfolio.db ".tables"
sqlite3 data/database/portfolio.db "select id, username, active, failed_login_attempts, locked_until, last_login_at from cms_users;"
sqlite3 data/database/portfolio.db "select created_at, actor_username, action_type, target_type, summary from audit_log order by id desc limit 20;"
```
Check column names in `apps/src/main/resources/db/migration/V1__init_schema.sql` before querying.

**Common symptoms**

| Symptom | Likely cause / fix |
|---|---|
| `compose` error "set PORTFOLIO_SEED_OWNER_... in .env" | `.env` missing, so run `make init` |
| Cannot sign in, log says "cms_users is empty and no seed owner" | seed env empty; set `.env` and restart |
| Changed seed password in `.env` but old one still works | seed runs only when `cms_users` is empty, so update the DB or `make reset-db` (asks first) |
| "Too many failed attempts" | login lock, so wait 15 min or `update cms_users set failed_login_attempts=0, locked_until=null` (app stopped) |
| `SQLITE_CANTOPEN` / `unable to open database file` | `data/database` missing or not writable by UID 1000 |
| Upload fails / 413 | 10MB per file, 50MB per request, `server.tomcat.max-part-count=100` |
| Non-ASCII text garbled in CMS forms | multipart encoding: `MultipartFilter` order in SecurityConfig |
| Broken inline script/style or external asset | CSP in `SecurityConfig` (script-src only `self` + cdnjs) |
| Port already allocated | another container or local Java on 8080/8081; change `APP_PORT`/`DEV_PORT` |
| Code change not visible in `app` | the image bakes the source, so run `make up` (it uses `--build`) |
| Java change not visible in `dev` | run `make dev-compile`; JSP needs only a refresh |
| Empty gallery/blog | normal on a fresh DB; production content is not in git |
| Prod-like: 502 Bad Gateway | app not healthy yet or crashed; `make prod-logs`. nginx waits for app health only at startup |
| Prod-like: cannot stay logged in | session cookie is `Secure`, so use `https://`, not the plain `:8080` mode |
| Prod-like: CSP blocks something that works on :8080 | double CSP (see "Known prod quirk" above) |
| Browser forces HTTPS on `localhost:8080` | HSTS got pinned for `localhost`; keep `PROD_DOMAIN=porto.localhost`, and clear it in `chrome://net-internals/#hsts` |
| Prod-like build fails but `make up` works | `PROD_SKIP_TESTS=false` runs the tests; run `make test` to see the failure |

## Conventions when editing `apps/`

- Match the existing style: plain `JdbcTemplate` SQL in `PortfolioService`, records/POJOs in `model/`, JSP with JSTL `<c:...>`, no new frameworks.
- Schema change means a new `V{n}__description.sql`. Never edit an applied migration.
- Add or adjust tests under `apps/src/test/java/com/portfolio/studio/`. Tests set a temp DB/upload root with `@DynamicPropertySource`, so follow that pattern.
- Run `make test` before saying a change is done.
