@AGENTS.md

## Claude Code notes

- This file is loaded when Claude Code starts in `personal-porto/` **or** in `apps/`, because Claude Code reads CLAUDE.md from parent directories as well. The rules above apply either way.
- Do not create `apps/CLAUDE.md`, `apps/.claude/` or `apps/CLAUDE.local.md`; they would show up as untracked files in the app repo. Put Claude settings in `personal-porto/.claude/` instead.
- Prefer `make` targets over long `docker compose` commands. Use `run_in_background` for `make dev` (it runs in the foreground).
- When a task touches `apps/`, finish with `git -C apps status --short` and report exactly what changed.
- To verify anything related to headers, CSP, cookies, redirects or proxying, use prod-like mode (`make prod` + `make prod-check`); plain `:8080` mode has no nginx in front.
