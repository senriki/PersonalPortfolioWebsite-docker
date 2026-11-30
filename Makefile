.PHONY: help init up down logs build rebuild dev dev-compile test shell reset-db pull prod prod-down prod-logs prod-check prod-mode

PROD = docker compose -f compose.yaml -f compose.prod.yaml

help: ## Show available commands
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

init: ## Create .env and data folders (first run)
	@test -f .env || (cp .env.example .env && sed -i "s/^HOST_UID=.*/HOST_UID=$$(id -u)/; s/^HOST_GID=.*/HOST_GID=$$(id -g)/" .env && echo "Created .env - edit the seed credentials")
	@mkdir -p data/database data/uploads data/cv

up: init ## Build (if needed) and start the app on APP_PORT
	docker compose up -d --build --remove-orphans app

down: ## Stop all containers (app, dev, prod nginx)
	$(PROD) --profile dev down

logs: ## Follow app logs
	docker compose logs -f app

build: ## Rebuild the app image
	docker compose build app

rebuild: ## Rebuild without cache and restart
	docker compose build --no-cache app && docker compose up -d app

dev: init ## Run hot-reload dev mode (foreground) on DEV_PORT
	docker compose --profile dev up --build dev

dev-compile: ## Recompile Java in the running dev container (devtools restarts)
	docker compose exec dev mvn -B -ntp -q compile

test: init ## Run the Maven test suite in a throwaway dev container
	docker compose --profile dev run --rm --no-deps dev mvn -B -ntp test

shell: ## Shell into the running app container
	docker compose exec app sh

pull: ## Update the app repo in apps/ (fast-forward only)
	git -C apps pull --ff-only

reset-db: ## Delete the local SQLite DB (uploads are kept)
	$(PROD) --profile dev down
	rm -f data/database/portfolio.db data/database/portfolio.db-*

prod: init ## Prod-like stack: nginx TLS + headers -> app (https://PROD_DOMAIN:PROD_HTTPS_PORT)
	$(PROD) up -d --build --remove-orphans
	@. ./.env; echo "https://$${PROD_DOMAIN:-porto.localhost}:$${PROD_HTTPS_PORT:-8443}  (self-signed cert)"

prod-down: ## Stop the prod-like stack
	$(PROD) down

prod-logs: ## Follow nginx + app logs of the prod-like stack
	$(PROD) logs -f nginx app

prod-mode: ## Switch prod-like nginx: make prod-mode MODE=app|forefront|unpaid
	$(PROD) exec nginx portfolio-site-mode $(MODE)

prod-check: ## Smoke-test the prod-like stack (redirect, TLS, headers, health)
	@. ./.env; H=$${PROD_DOMAIN:-porto.localhost}; S=$${PROD_HTTPS_PORT:-8443}; P=$${PROD_HTTP_PORT:-8088}; \
	echo "--- http -> https redirect"; curl -s -o /dev/null -w "%{http_code} %{redirect_url}\n" --resolve $$H:$$P:127.0.0.1 http://$$H:$$P/; \
	echo "--- https home (expect HTTP 1.1: HTTP/2 is off, like the VPS)"; curl -sk -o /dev/null -w "%{http_code} %{http_version}\n" --resolve $$H:$$S:127.0.0.1 https://$$H:$$S/; \
	echo "--- health"; curl -sk --resolve $$H:$$S:127.0.0.1 https://$$H:$$S/actuator/health; echo; \
	echo "--- headers"; curl -skI --resolve $$H:$$S:127.0.0.1 https://$$H:$$S/cmsmgmnt/sign-in | grep -iE "strict-transport|content-security|x-frame|set-cookie"; \
	echo "--- app port 8080 must NOT be published"; if docker port personal-porto-app-1 2>/dev/null | grep -q .; then echo "PUBLISHED (not prod-like)"; else echo "not published (ok)"; fi
