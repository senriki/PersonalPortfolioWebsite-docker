# personal-porto (Docker setup)

A Docker setup for [PersonalPortfolioWebsite](https://github.com/Coffet/PersonalPortfolioWebsite) (Spring Boot 4.1 + JSP + SQLite, Java 17).
The repo is cloned as-is into `apps/`, and all Docker files live next to it in this folder, so **nothing needs to be added to or changed in the app repo.**

## Structure

```
personal-porto/
├── apps/                  # PersonalPortfolioWebsite (git clone), left untouched
├── docker/
│   ├── app/
│   │   ├── Dockerfile               # multi-stage: mvn package -> java -jar portfolio.war
│   │   └── Dockerfile.dockerignore  # ignore file for this Dockerfile only (no .dockerignore in apps/)
│   ├── dev/
│   │   └── Dockerfile               # JDK + Maven for dev mode (source is bind-mounted)
│   └── nginx/                       # prod-like mode
│       ├── Dockerfile               # nginx + openssl
│       ├── 05-selfsigned-cert.sh    # creates a self-signed cert on first start (like bootstrap-server.sh)
│       ├── 25-site-mode.sh          # picks the nginx mode at start-up (PROD_NGINX_MODE)
│       ├── portfolio-site-mode.sh   # container version of apps/deploy/set-nginx-mode.sh
│       └── templates/               # mirror of apps/deploy/nginx-site.example.conf + nginx-portfolio-proxy.conf
├── data/                  # runtime state (bind-mounted to /data in the container)
│   ├── database/          #   portfolio.db (SQLite)
│   ├── uploads/           #   CMS uploads
│   └── cv/                #   CV PDF served at /Chow_Cheuk_Wai_CV_AcaCert.pdf (copy it in by hand)
├── compose.yaml
├── compose.prod.yaml      # prod-like override: nginx TLS + VPS-like env/limits
├── .env.example           # copy to .env
├── .gitignore             # keeps apps/, .env and runtime data out of this repo
├── .gitattributes         # keeps LF/CRLF line endings stable on Windows
├── Makefile               # command shortcuts (make help)
├── make.cmd               # Windows: same targets as the Makefile (.\make help)
├── scripts/make.ps1       #   PowerShell implementation behind make.cmd
├── AGENTS.md              # guide for AI agents (debugging, rules, playbook)
├── CLAUDE.md              # imports AGENTS.md + Claude Code-specific notes
└── README.md
```

## First run

```bash
git clone git@github.com:senriki/PersonalPortfolioWebsite-docker.git
cd PersonalPortfolioWebsite-docker
git clone git@github.com:Coffet/PersonalPortfolioWebsite.git apps
make init                  # create .env + data folders (or: cp .env.example .env)
nano .env                  # set PORTFOLIO_SEED_OWNER_USERNAME / PASSWORD
make up                    # build + run on http://localhost:8080
```

- Site: http://localhost:8080
- CMS: http://localhost:8080/cmsmgmnt/sign-in
- Health: http://localhost:8080/actuator/health

The CMS account is created **only once**, while the database is still empty. To change the seed account: `make reset-db`, then `make up` again.

### Windows

Needs Docker Desktop (WSL2 backend) and Git. No GNU make required: `make.cmd` runs the same targets through PowerShell (5.1 or 7), so every `make <target>` in this README becomes `.\make <target>`:

```powershell
git clone git@github.com:senriki/PersonalPortfolioWebsite-docker.git
cd PersonalPortfolioWebsite-docker
git clone git@github.com:Coffet/PersonalPortfolioWebsite.git apps
.\make init                # create .env + data folders
notepad .env               # set PORTFOLIO_SEED_OWNER_USERNAME / PASSWORD
.\make up                  # build + run on http://localhost:8080
.\make help                # list all targets
```

- `make.cmd` uses `-ExecutionPolicy Bypass` for its own call only, so the system execution policy does not need to change.
- `HOST_UID` / `HOST_GID` in `.env` can stay at `1000`, since Docker Desktop does not map Windows users to Linux UIDs.
- Dev mode (`.\make dev`) bind-mounts `apps/`, which is slow on an NTFS drive. For hot reload, clone this folder inside the WSL filesystem (e.g. `\\wsl$\Ubuntu\home\<you>\...`) and run the regular `make` from a WSL shell instead.
- `.\make prod-check` needs `curl.exe`, which ships with Windows 10 1803+ and Windows 11.

## Three modes

| | `app` (default) | `dev` (profile) | `prod` (override) |
|---|---|---|---|
| Command | `make up` | `make dev` | `make prod` |
| URL | http://localhost:8080 | http://localhost:8081 | https://porto.localhost:8443 |
| How it runs | WAR in the image | `mvn spring-boot:run`, `apps/` bind-mounted | WAR in the image, behind nginx TLS |
| Edit JSP/CSS/JS | `make up` (rebuild) | instant (refresh) | `make prod` (rebuild) |
| Edit Java | `make up` (rebuild) | `make dev-compile` | `make prod` (rebuild + tests) |

All three share the same `./data`, so run only one at a time. `make up` automatically stops the nginx container from prod mode.

## Prod-like mode

`make prod` runs `docker compose -f compose.yaml -f compose.prod.yaml up -d --build`. It mirrors the Linode VPS (except Cloudflare):

| On the VPS | Here |
|---|---|
| nginx :80 → redirect → :443, self-signed cert in `/etc/ssl/cf/` | `nginx` service on ports 8088 / 8443, cert generated automatically |
| `deploy/nginx-security-headers.conf` | the **same** file, mounted read-only from `apps/` |
| Java only on 127.0.0.1:8080 (firewall) | app port not published, reachable only through nginx |
| `Environment=` forward headers + `Secure` cookie | same env vars |
| `java -Xms256m -Xmx768m`, 1 GB / 1 CPU Nanode | same `JAVA_OPTS`, 1g memory limit and 1 CPU |
| CI `./mvnw verify` before the WAR ships | tests run during the image build |
| HTTP/2 off (`listen 443 ssl;` only) | same, so the origin speaks HTTP/1.1 |
| `sudo portfolio-site-mode app\|forefront\|unpaid` | `make prod-mode MODE=app\|forefront\|unpaid` |

- Open **https://porto.localhost:8443** and accept the certificate warning (self-signed). Browsers resolve `*.localhost` to 127.0.0.1 automatically.
- Plain `localhost` is avoided on purpose: prod sends an HSTS header, which can make the browser force `http://localhost:8080` onto HTTPS.
- `make prod-check` runs a smoke test (redirect, TLS, health, headers, port 8080 closed). `make prod-logs` shows nginx + app logs.
- Configuration lives in the `PROD_*` section of `.env`.

### Maintenance pages (forefront / unpaid)

Like the VPS (`apps/docs/MAINTENANCE.md`), the site config includes `snippets/portfolio-location.conf`, a symlink to one of three location snippets. The forefront/unpaid snippets and pages are mounted read-only from `apps/deploy/`.

```bash
make prod-mode MODE=forefront   # "Back in a moment" page; the app can be stopped
docker compose stop app         # optional: simulate the maintenance window
docker compose start app
make prod-mode MODE=app         # back to the Java app
make prod-mode MODE=unpaid      # "Off for now" page
```

The mode lives inside the nginx container, so recreating it (`make prod`) resets it to `PROD_NGINX_MODE` (default `app`). Hard-refresh after a switch: the static pages have no `Cache-Control`.

## Other commands

```bash
make logs        # app logs
make down        # stop everything
make pull        # git pull the app repo in apps/ (fast-forward only)
make rebuild     # rebuild without cache
make reset-db    # delete the local database (uploads are kept)
make test        # run Maven tests in a container
make help
```

## Notes

- The DB, upload and CV paths are redirected to `/data` through env vars (`SPRING_DATASOURCE_URL`, `PORTFOLIO_STORAGE_UPLOAD_ROOT`, `PORTFOLIO_STORAGE_CV_ROOT`), so nothing is written to `apps/storage/`.
- The CV link on the home page serves `data/cv/Chow_Cheuk_Wai_CV_AcaCert.pdf`; it is not in git, so copy the PDF in yourself (404 until then).
- Containers run as `HOST_UID:HOST_GID` (default 1000), so files in `data/` stay owned by your user, not root.
- Dev mode writes `apps/target/`, which is already covered by the app repo's `.gitignore`.
- To also run tests during the build: set `SKIP_TESTS=false` in `.env`.
