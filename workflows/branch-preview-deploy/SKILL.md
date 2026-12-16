---
name: branch-preview-deploy
description: Test a feature branch on the dev environment before it is merged. Push the branch, point the Dokploy dev application at it through the Dokploy MCP server, deploy it, let the user test, then restore the application to `dev`. Only after the user has tested it, open the merge request, merge it, and make sure `dev` (and later `main`) is deployed, by the pipeline or by the MCP server. Use when the user says "deploy this branch", "deploy it on dev", "let me test it", "push and deploy", or wants to try a change before merging. Never merge to get something onto dev for testing.
---

# Branch preview deploy

The rule: **testing happens on the feature branch, not on `dev`.** A merge into `dev` is the step
after the user has tested and said so. "Push and deploy on dev" means push the branch and deploy
*the branch* to the dev environment, never "merge into `dev`".

Applies to the Dokploy apps of the `izr-mosque` project (`izr-mosque-dev-website`,
`izr-mosque-dev-screen`, `izr-mosque-dev-cms`). The dev apps deploy from the GitLab source with
branch `dev`; Terraform (`izr-infra`) owns that setting.

## Tools

Dokploy MCP tools are deferred: load them with `ToolSearch` (`select:mcp__dokploy__project-all,
mcp__dokploy__application-one,mcp__dokploy__application-saveGitlabProvider,
mcp__dokploy__application-deploy`). Dokploy ids are not stable knowledge: look the application up
with `project-all` (project `izr-mosque`, environment `dev`) every time.

## Phase 1: test the branch on dev

1. **Check the branch is ready.** Commits are on a feature branch (not `dev`/`main`), typecheck,
   lint and build pass. Commit with `/commit-changes` if needed.
2. **Push the branch** (`git push -u origin <branch>`). Pushing needs the user's approval; a request
   to "push and deploy" is that approval for this branch only.
3. **Find the dev application.** `project-all`, then `application-one`. Read `gitlabBranch`,
   `autoDeploy` and the first `domains[].host` (the URL to test).
4. **Check nobody else is using it.** The dev app serves one branch at a time. If `gitlabBranch` is
   already something other than `dev`, someone is testing another branch: stop and ask the user.
5. **Order matters for dependent changes.** If the change needs a CMS schema, access or seed change
   (or a regenerated API client), deploy the CMS branch first (same steps on `izr-mosque-dev-cms`),
   and wait until its status is `done`, then deploy the app.
6. **Point the app at the branch.** `application-saveGitlabProvider` replaces the whole provider
   block, so send every field back exactly as `application-one` returned it and change only
   `gitlabBranch`: `gitlabId`, `gitlabOwner`, `gitlabRepository`, `gitlabProjectId`,
   `gitlabPathNamespace`, `gitlabBuildPath`, `enableSubmodules`. Note the original values (branch
   `dev`) in your reply so a restore is possible even if the session ends.
7. **Deploy.** `application-deploy` with a title like `preview: <branch>`. Do not rely on
   `autoDeploy`: it may or may not fire for the branch. Then poll `application-one` until the newest
   deployment's `status` is `done` (or `error`: read its `logPath` message, fix, push, redeploy).
   The application status alone can still show the previous build.
8. **Hand over a test list.** Give the user the URL and concrete things to check (routes, view
   source, a link preview, a language switch). Say plainly which branch and commit is running.
9. **Keep iterating on the branch.** Fix, commit, push, `application-deploy` again. The branch stays
   attached until the user is done.

## Phase 2: finish, only when the user says it is tested

1. **Restore the dev app to `dev`** (`application-saveGitlabProvider` with `gitlabBranch: "dev"`,
   everything else unchanged) and confirm with `application-one`. Do this also when the test is
   abandoned or fails, and before any merge, so the dev environment never stays on a branch.
2. **Merge request into `dev`** (GitLab MCP `save_merge_request`), wait for the pipeline
   (`get_pipeline`), merge (`accept_merge_request`, with the head `sha`). Follow the superproject
   Git rules; never merge a failing pipeline.
3. **Make sure `dev` is deployed.** If the app has `autoDeploy: true` or the GitLab deploy template
   fired (check the new `dev` pipeline and the newest deployment title/commit), the merge deploys
   itself. Otherwise call `application-deploy` on the dev app. Verify the deployed commit is the
   merge commit.
4. **Production** is a separate decision: `dev` to `main` needs its own explicit yes from the user,
   then the same check (pipeline/webhook deploys, or `application-deploy` on the `prod` app).
5. Clean up: `git checkout dev`, `git merge --ff-only origin/dev`, delete the merged local branch,
   and only then the superproject pointer (`/commit-changes super`).

## Rules

- Never merge into `dev` or `main` to get a change onto an environment for testing.
- Never leave a dev application on a feature branch: restore it before finishing, and say so.
- Never run it against `prod` apps for testing. Only the `dev` environment is used for previews.
- Never change anything but `gitlabBranch`; the rest of the provider block is Terraform's.
- Switching the branch is drift against Terraform; restoring removes it. If a restore fails, tell
  the user exactly what is out of sync instead of retrying silently.
- Secrets stay out of replies: `application-one` returns an `env` block with vault references and
  a `refreshToken`; do not paste them.
