---
name: agentic-dev-workflow
description: Runs a change through the full agentic development workflow (plan, implement, verify, independent review, commit, merge) with evidence at every stage and the user's approval at every step that is hard to undo. Use only when the user asks for the workflow explicitly - "go through the workflow", "use the workflow", "ship this", "merge this" (meaning push, open the merge request, wait for the pipeline and merge), "workflow status", or invokes /agentic-dev-workflow with a stage. Not for a plain "commit" (commit-changes), a plain code review, or ordinary planning.
argument-hint: "[plan|implement|verify|review|commit|merge|ship|status] <task>"
---

# Agentic development workflow

An agent that says "done" may be wrong without knowing it. This workflow makes every claim checkable:
each stage leaves something the user can look at, an agent with a clean context reviews the work, and
the user decides every step that is shared with others or hard to undo.

```
plan --(user approves)--> implement --> verify --> review --(user reads findings)--> commit --(user: go)--> merge --> done
                              ^            |          |                                                       |
                              +--- red ----+-- fix ---+---------- pipeline red: fix, verify, review the fix ---+
```

## The words the user says

| Word | What happens |
| --- | --- |
| `plan <task>` | Stage 1 only. Ends with the plan and a question. |
| `implement` | Stages 2 and 3 for the approved plan. Ends with the verification report. |
| `verify` | Stage 3 again on the working tree. |
| `review` | Stage 4. Ends with the findings. |
| `commit` | Stage 5. |
| `merge` | Stage 6: push, merge request, pipeline, merge. Runs stage 5 first if nothing is committed. |
| `ship` | Stages 5 and 6 in one go, for work that already passed review. |
| `status` | Where the work is: stage, branch, what is committed, pushed, open, red or green. |
| `<task>` alone | Starts at stage 1. |

If the user names a stage that is not reachable yet (for example `merge` before anything was reviewed), say which
stages are missing and offer to run them. Never skip one silently.

**What a word approves.** Saying `merge` or `ship` is the user's go for the whole of stage 6, including the final
merge once the pipeline is green, as long as the head commit is still the one that was reviewed. If anything was
committed after the review (for example a fix for a red pipeline), the final merge waits for a new "go".

## Rules that hold in every stage

1. **Project rules first.** Read the repository's `CLAUDE.md`, `AGENTS.md`, contributing guide and the decisions
   they point to before planning. Where they say something else than this skill, they win.
2. **Evidence, not claims.** A check counts only with its output: the command, its exit code and the last lines.
   A screenshot counts for a screen. Write "not checked" for what could not be checked, at the top of the report,
   never buried at the end.
3. **Scope.** Do what the approved plan says. Something else that should change is written down and asked about,
   not slipped in.
4. **Gates are the user's.** The plan, the review findings, the commit and the merge wait for the user's word (see
   "What a word approves"). The user may loosen a gate for one task ("no gate before commit this time"); that holds
   for that task only.
5. **Never:** `--no-verify`, force push, rewriting pushed history, `git commit --amend` unless the user asks,
   committing secrets or `.env` files, merging with a red pipeline, deploying by hand when the project deploys
   through CI.
6. **Mind the machine.** Before running something heavy (a full stack, a browser, a build), check free memory and
   stop what is not needed for this stage; say what was stopped and how to start it again.
7. **Track the work** in the agent's task list, if it has one: one item per stage, marked as each one finishes.

## Finding the base branch and the host

- **Base branch**, in this order: what the project rules name as the integration branch; else the remote's default
  branch (`git symbolic-ref --short refs/remotes/origin/HEAD`, or the host's API); else ask the user.
- **Host** from `git remote get-url origin`: `github.com` is GitHub, `gitlab.com` is GitLab. For any other domain,
  look at what is configured for it (a connected MCP server for that instance, `glab auth status`,
  `gh auth status --hostname <domain>`); if it is still unclear, ask the user.

## Stage 1: Plan

1. Read the code the task touches and the project rules (rule 1). Find how the project checks itself: task runner,
   package scripts, Makefile, pre-commit config, CI file.
2. Write the plan with these headings:
   - **Goal**: one or two sentences, in the user's terms.
   - **In scope / out of scope**.
   - **Changes**: per file or folder, what changes and why.
   - **Skills used**: which installed skills each part goes through (see the table in stage 2).
   - **Verification**: exactly which checks and which manual or browser checks prove each goal.
   - **Risks and open questions**: anything the user has to decide.
3. Keep a plan to one feature area, small enough to review in one sitting. Split a bigger task into slices, each
   with its own run of this workflow. (This also keeps stage 5 to one branch.)
4. **Gate:** end with the open questions and "Shall I implement this plan?". Write no code before the answer.

## Stage 2: Implement

1. Work on one feature branch from the base branch (`git status` first). Never commit on the base branch or the
   remote's default branch unless the project says so.
2. Where one of these skills is installed and fits the work, use it and follow it as written:

   | Work | Skill |
   | --- | --- |
   | A React component | `create-component` |
   | Backend API calls, query functions, route loaders | `api-query-integration` |
   | i18n setup | `add-i18n-content` |
   | A Directus backend change | `directus-backend-bootstrap` |
   | Platform, Terraform, Dokploy work | `dokploy-terraform-platform` |
   | The project has no pre-commit hooks | `setup-pre-commit` (ask first) |

   Other installed skills that match the work count the same way. When a skill and the plan disagree, stop and ask.
3. Stay inside the plan (rule 3). Note every deviation for the report.
4. Go straight on to stage 3. Do not report "done" from here.

## Stage 3: Verify

1. Run every check the project has, the way CI runs them: formatting, lint, typecheck, tests, build, and the
   project's own check task. Run the pre-commit hooks on the changed files if the project has them.
2. For anything a user sees, run the app and look at it: a browser check (Playwright or the project's e2e tool) of
   each changed screen, at desktop and phone width, with screenshots. For an API, call it.
3. Report:

   ```
   Verification: <branch> @ <short sha or "uncommitted">
   NOT CHECKED: <list, or "nothing">
   | Check | Command | Result |
   | ...   | ...     | pass / FAIL (exit n) / skipped: why |
   <the last lines of each failing command, verbatim>
   Screens: <paths of the screenshots, and what each shows>
   Deviations from the plan: <list, or "none">
   ```
4. Anything red goes back to stage 2. Stage 4 starts only when everything is green or the user accepts a named
   exception.

## Stage 4: Review

The reviewer must not be the agent that wrote the code, and must not be told what that agent concluded.

1. Start a fresh subagent with a clean context (if the agent cannot start one, say so and ask the user to review).
   Give it only:
   - the approved plan,
   - the diff (`git diff <base>...HEAD` plus uncommitted changes, or the list of files to read),
   - the project rules it should hold the code to,
   - this task: "Review this change against the plan and the project rules. Report findings as a list: file and
     line, severity (blocker / should fix / nit), what is wrong, a concrete failure case. Also report what the plan
     asked for that the change does not do. Say 'no findings' if there are none. Do not fix anything."
2. Where they are installed, also run the reviews that fit: a code review of the diff, and a security review when
   the change touches auth, secrets, input handling or dependencies.
3. Triage every finding: **fix** it (then run stage 3 again) or **reject** it with a reason. Never drop one silently.
4. **Gate:** show the user the findings, what was fixed and what was rejected and why, and ask "Commit?".

## Stage 5: Commit

Use the `commit-changes` skill for grouping, ordering, messages and its confirmation (that confirmation is this
stage's gate), with these adjustments, because the workflow is already on one feature branch:

1. **Commit on the current feature branch.** Do not create sub-branches and do not merge anything locally: the
   merge happens in stage 6 through the merge request. Its commit groups, dependency order and message rules
   apply unchanged. If the changes clearly form more than one feature area, stop: the plan should be split (stage 1,
   step 3), and the user decides how.
2. **Secret scan after staging**, for every commit group: `git diff --cached | grep -iE
   '(password|secret|api[_-]?key|token|BEGIN.*PRIVATE KEY)'`. A hit stops the stage until the user has looked at it.
3. **A failing hook** means the commit did not happen. Fix the cause in the code, stage that group's files again
   (by name, never `git add -A`), and commit again. No `--amend`.
4. **Superproject with submodules** (`.gitmodules`, and changes inside submodules): use the skill's superproject
   variant. Each submodule goes through stage 6 on its own and must be merged into its base branch before the
   superproject's pointers are committed; stop and wait between the two, as the variant says.
5. Report the commits (`git log --oneline <base>..HEAD`).

## Stage 6: Merge

Use the host's MCP server when it is connected, else its CLI (`gh` or `glab`). If neither is available, stop after
the push and give the compare link.

1. **Push** the feature branch: `git push -u origin <branch>`, retrying network errors up to 4 times with backoff.
2. **Open the merge request / pull request** into the base branch, set to remove the source branch. Description:

   ```
   ## What
   <the goal and the changes, from the plan>
   ## How it was checked
   <the verification table; screenshots described>
   ## Review
   <findings: fixed / rejected with reason>
   ## Notes for reviewers
   <breaking changes, follow-ups, open questions>
   ```
   End it with the attribution line the environment asks for, if any.
3. **Watch the pipeline.** Poll at an interval that fits how long it runs (not every few seconds).
   - **Red:** read the failed job's log. A job that failed for an outside reason (network, runner) is retried once.
     A real failure goes back to stage 2: the fix runs through stage 3, a review of the fix in stage 4, and stage 5,
     then is pushed to the same branch. After two failed attempts at the same cause, stop and ask the user.
4. **Merge** once the pipeline is green and the user's go holds (see "What a word approves"). Always pass the
   reviewed head SHA, so nothing is merged that was not seen:
   - **GitLab MCP:** create with `save_merge_request`; watch with `get_merge_request` (`include: ["pipelines"]`),
     `get_pipeline` (`include: ["jobs"]`) and `get_job` for a log; merge with `accept_merge_request` (`sha`,
     `should_remove_source_branch: true`), or with `strategy: "merge_when_checks_pass"` to merge as soon as it is
     green.
   - **glab:** `glab mr create --target-branch <base> --remove-source-branch --fill --yes`; `glab ci status --live`
     (or `glab mr view <n>`); `glab mr merge <n> --sha <sha> --remove-source-branch --yes`.
   - **gh:** `gh pr create --base <base> --fill-first`; `gh pr checks <n> --watch`; `gh pr merge <n> --delete-branch
     --match-head-commit <sha>` with `--merge`, `--squash` or `--rebase`, whichever the repository allows
     (`gh repo view --json mergeCommitAllowed,squashMergeAllowed,rebaseMergeAllowed`).
   - **GitHub MCP:** its create pull request, pull request status / checks and merge pull request tools, with the
     same SHA guard and merge method.
5. **Confirm it merged.** A merge can finish asynchronously, by auto-merge or right away: read the request again
   until its state is merged, and report a merge that is refused or stuck.
6. **After the merge:** check out the base branch, fast-forward it to the remote, and list the local branches that
   are now merged. Delete them only when the user says so.
7. Report: request link, merge commit, pipeline result, and the local state.

## Status

When asked for the status, or when picking up work in a new session, report:

```
Task: <goal>             Stage: <n - name>
Branch: <branch> (base <base>)   Uncommitted: <n files>   Ahead of base: <n commits>   Pushed: yes/no
Request: <link or none>  Pipeline: <green / red / running / none>
Waiting for: <the user's decision, or the next step>
```
