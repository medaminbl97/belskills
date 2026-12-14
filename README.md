# belskills

Shared agent skills, grouped by tech stack. Each skill is a folder containing a `SKILL.md`.

## Skills

### React — [`react/`](react/)

| Skill | What it does |
| --- | --- |
| [`add-i18n-content`](react/add-i18n-content/SKILL.md) | Sets up typed i18next + react-i18next, with translation keys derived from the JSON namespace files. |
| [`api-query-integration`](react/api-query-integration/SKILL.md) | Integrates a backend API: OpenAPI clients, React Query query functions, options and keys, data validation and route loaders. |
| [`create-component`](react/create-component/SKILL.md) | Builds a React + shadcn component (also from reference images) by reusing the existing component tiers. |
| [`tanstack-routes`](react/tanstack-routes/SKILL.md) | Where TanStack routes, pages and layouts live and how they are named: route files only wire a page in, pages and layouts live in `src/pages/<name>/`, nesting uses folders. |

### Directus — [`directus/`](directus/)

| Skill | What it does |
| --- | --- |
| [`directus-backend-bootstrap`](directus/directus-backend-bootstrap/SKILL.md) | Our standard Directus flow for every repo: Docker + Postgres, YAML schemas that become reviewed Alembic-style revisions (generated schema changes plus `up.sql`/`down.sql` for data, with rollback), exact decimal money fields, environment-aware seeds, YAML-managed access policies and service users, Makefile, unit tests, smoke test and CI. Ships tested, copy-ready [`templates/`](directus/directus-backend-bootstrap/templates/). |

### Infrastructure — [`infrastructure/`](infrastructure/)

| Skill | What it does |
| --- | --- |
| [`cloudflare-tunnel`](infrastructure/cloudflare-tunnel/SKILL.md) | Exposes a service running in Docker on a public https URL through a Cloudflare tunnel (quick tunnel by default, named tunnel with a token), with a helper script and what to change in the app (base URL, OIDC redirects, issuer, proxy headers) so it works behind the URL. |
| [`dokploy-terraform-platform`](infrastructure/dokploy-terraform-platform/SKILL.md) | Layered self-hosted platform on one Docker host: Dokploy + Terraform, Infisical secrets, isolated projects. Shared PostgreSQL and an OIDC provider are optional. Includes reference docs and copy-ready Terraform templates. |

### Tooling — [`tooling/`](tooling/)

Skills that work with any stack.

| Skill | What it does |
| --- | --- |
| [`commit-changes`](tooling/commit-changes/SKILL.md) | Groups uncommitted changes by feature and dependency order, then commits them with clear messages on one feature branch per area. |
| [`session-status`](tooling/session-status/SKILL.md) | Keeps a git-ignored `.claude/STATUS.md` per project, loads it at session start through a hook, and proposes `/clear` when a task is done. |
| [`setup-pre-commit`](tooling/setup-pre-commit/SKILL.md) | Creates a `.pre-commit-config.yaml` that fits the project (lint, typecheck, format, commit messages), installs it and checks that the hooks run. |

### Workflows: [`workflows/`](workflows/)

Skills that run a whole way of working and call the other skills for their steps.

| Skill | What it does |
| --- | --- |
| [`agentic-dev-workflow`](workflows/agentic-dev-workflow/SKILL.md) | Plan, implement, verify, review, commit, merge. Every stage leaves evidence, a fresh agent reviews the diff, and the user approves the plan, the review findings, the commit and the merge. Uses `commit-changes` for commits and the GitHub or GitLab MCP server (or `gh` / `glab`) to push, open the request, watch the pipeline and merge. |

## Usage

Add this repo to a project as a git submodule:

```sh
git submodule add git@github.com:medaminbl97/belskills.git .agents/skills
```

After cloning a project that uses it:

```sh
git submodule update --init
```

Claude Code only discovers skills at `.claude/skills/<name>/SKILL.md`, but skills
here are grouped by stack. Run the link script to symlink each skill into the
project instead of copying it:

```sh
.agents/skills/link-skills.sh      # creates .claude/skills/<name> -> ../../.agents/skills/<stack>/<name>
```

Commit the resulting symlinks. Re-run the script after adding, renaming or
removing a skill; it refreshes links and removes stale ones.

## Adding a skill

1. Pick the folder for the skill's stack, or create a new one (e.g. `python/`).
2. Add `<stack>/<skill-name>/SKILL.md` with `name` and `description` frontmatter. `name` must match the folder name.
3. Add a row for it to the table above.
4. Run `link-skills.sh` in each project that should see it.
