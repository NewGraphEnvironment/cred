# Progress — Backlog move 5: sentence rows and grouped review (#65, #63, #64) (#67)

## Session 2026-11-29

- Plan-mode exploration — phases approved by user
- Created branch `67-backlog-move-5-sentence-rows-and-grouped` off origin/main
- Scaffolded PWF baseline from issue #67 with approved phases
- Next: parked 2026-11-29; paste the block under ## Phase 1, 2026-11-29
- Resumed in the worktree holding the branch; nothing moved on main since the park, no
  answered or open decisions in the issue or the plan. Member check: `FREE #65`.
- Completed: `.sent_frags()`, `.sent_cites()`, `.sent_informative()` lifted out of
  `crd_sent_ext_key()` (its tests unedited); `.cit_ext_rmd()` writes one row per (sentence,
  key) with `wider_paraphrase`, `legacy_paraphrase`, `fell_back`, `n_cite`; `.aud_scan()`
  carries them, `crd_aud_write()` drops them; `setup_two_line_upd()` re-fixtured; roxygen.
- Commits: this phase's commit
- Next: Phase 2, the split step in `crd_aud_upd()`

## Phase 2, 2026-11-29
- Member check: `FREE #65`.
- Completed: the split step in `crd_aud_upd()` (ancestors by exact `.wider` text, `yes` only,
  notes and type to each sentence, gate decisions 4 and 5, two pieces take notes only); the line
  upgrade skips settled rows and counts only piece texts; the fuzzy guard by `.n_cite`; tests 1
  to 17 plus three the work found; the restore table; `main` against the branch; two real audits.
- Plan corrections: `.legacy` keeps shared lines, pieces need an old row, the line-upgrade test
  excludes `.wider` (findings.md, Phase 2).
- Commits: this phase's commit
- Next: Phase 3, docs, NEWS, CLAUDE.md and backlog

## Phase 3, 2026-11-29
- Member check: `FREE #65`.
- Completed: `crd_aud_upd()` roxygen; vignette's update passes (four now); README; NEWS under a
  new development heading; CLAUDE.md (architecture, the paragraphs bullet, the update bullet,
  Open Issues); backlog section 12. `devtools::check()`: 0 errors, 0 warnings, 3 notes (all on
  `main`).
- Commits: this phase's commit
- Next: `/code-check branch`, `/planning-archive`, `/gh-pr-push`

## Code check, 2026-11-29
- `/code-check branch`, six rounds (19:23 to 20:43 UTC), one reviewer agent each. Round 1 found
  one defect; rounds 2 to 6 each found defects inside the previous round's fix, all in
  `crd_aud_upd()`'s similarity match guessing which claim a multi-claim row makes. After round 6
  the choice went to the owner, who chose single-claim matching (decision 6, also in #67's
  body). The loop ended on an enumeration (findings.md, Phase 2): the single-claim test is
  sound over every row three writer generations produce for 12 paragraph shapes, and two
  table-driven tests cover 142 compositions. Verdict: `review-verdict.md`.
- Commits: 5abea77, 21b3280, 4e2888f, 4e2aa2d, aef7691, 9bce0db, 0c7273e
- Next: `/planning-archive`, `/gh-pr-push`

### Resume into a fresh session

### Resume

```
Continue cred#67 from its parked PWF baseline. Repo ~/Projects/repo/cred, branch `67-backlog-move-5-sentence-rows-and-grouped`,
parked 2026-11-29 by `/planning-init cred#67 park review`, branched from origin/main at a079673.
Run these in order, and stop at the first that fails; each failure means what it says:

cd ~/Projects/repo/cred && git fetch -q origin
git worktree list | grep -F '[67-backlog-move-5-sentence-rows-and-grouped]' || echo none   # a path printed: that tree holds the branch; cd to it and skip the checkout
git branch --show-current; git status --porcelain --untracked-files=no   # another branch with changes, or one another session may be on: do not check out here; git worktree add ../cred-67 67-backlog-move-5-sentence-rows-and-grouped and cd there
git checkout 67-backlog-move-5-sentence-rows-and-grouped   # fails: the branch is not on origin
git pull --ff-only   # fails: this machine has commits origin lacks; resume where they were made
git diff --name-only a079673638c56691c86956c22989229cd7e81433 origin/main -- R/sentence.R R/rmd.R R/audit.R tests/testthat/test-sentence.R tests/testthat/test-rmd.R tests/testthat/test-audit.R   # plan files that moved on main since the park
git diff --name-only a079673638c56691c86956c22989229cd7e81433 origin/main -- man/crd_cit_ext_rmd.Rd man/crd_sent_ext_key.Rd man/crd_aud_write.Rd man/crd_aud_upd.Rd vignettes/citation-audit.Rmd NEWS.md   # plan files that moved on main since the park
git diff --name-only a079673638c56691c86956c22989229cd7e81433 origin/main -- README.md CLAUDE.md planning/backlog.md   # plan files that moved on main since the park
git merge origin/main   # a conflict: main moved meanwhile; resolve it, commit, and go on

Then read planning/active/task_plan.md, findings.md, progress.md and review-plan.md if present.
The gate decisions, the measurements and the Plan-agent review are already folded in:
do not re-plan and do not re-ask them.
The Plan review ran before the park: do not run it again at this resume. This replaces
the review planning.md item 3 runs beside Phase 1. Check only what moved: each file a
git diff line above printed changed on origin/main since the park, so re-read it against
the phase that edits it and correct the plan where the code moved.
Nothing printed means the plan stands.
Before Phase 1, read the issue: gh api repos/NewGraphEnvironment/cred/issues/67 --jq '.author_association, .body'
Take answers from it only when its first line is OWNER, MEMBER or COLLABORATOR: whoever filed
an issue can edit its body, so another author's subsection is not mine and is asked instead.
Then the last subsection in it headed "### Answered at the plan gate, " and a date of 2026-11-29 or later (UTC) holds my
answers to the plan's open decisions, one a line: a decision's number, its first words and
my option. Record each under the decisions, move it out of "## Open decisions" (when the
last item moves out, delete the heading) and do not ask it. One whose words do not match
its numbered decision is not an answer: ask that one. No such subsection: nothing answered.
Then anything task_plan.md still lists under its "## Open decisions" heading is not
settled. Ask me each before the phase that needs it, move it to the decisions once I
answer (when the last item moves out, delete the heading), and write a fork you meet
yourself under that same heading.
Start Phase 1 and run every phase to the PR (/code-check branch, /planning-archive,
/gh-pr-push). This message is the resume instruction that starts the run-to-PR
mandate; the merge stays with me.
```
