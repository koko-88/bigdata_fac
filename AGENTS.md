Source of truth
BDAFinal_Project.pdf defines what the faculty project does. Read it before you plan or write code.

If you have a question about project look in the BDAFinal_Project.pdf first.
If the faculty project does not answer the question, ask the user. Do not guess.
The faculty project lists open questions. Do not decide them yourself.
Change the faculty project only when the user asks you to.


Guidelines for university projects :
1-Meet requirements with the simplest solution that works and is easy to maintain.
2-Make the code and setup instructions easy for teammates and graders to follow.
3-Ask before making an assumption that could change the requirements or deliverables.
4-Run the required  and keep testing focused on what the BDAFinal_Project.pdf asks you to demonstrate.
5-Do not create unnecessary extra files; co-locate related code, types, and helpers in a fewer file whenever it keeps the module clean and cohesive.

## Agent worktrees and search

- Run `git rev-parse --show-toplevel`, `git rev-parse HEAD`, and `git status --short --branch` from the assigned checkout. Confirm the root and base revision before editing. If Git reports dubious ownership under the Windows sandbox, verify the exact checkout path and retry with `git -c safe.directory=<absolute-checkout-path>` for that command.
- Read `BDAFinal_Project.pdf`, `tech_stack.md`, and any applicable nested `AGENTS.md` in the assigned checkout before planning or writing. If a required source is missing or the checkout is on a different base, report it to the coordinator before editing.
- Give each writing agent a worktree that its sandbox can write to. Worktree creation needs write access to the Git common directory. Give the agent the absolute checkout path and base commit. If required source or instructions have uncommitted edits, make the approved versions available there before dispatch. Run commands and write files from that checkout. Report the checkout, starting commit, files read, and checks run with the result.
- Use `rg --files` and `rg -n` for local search from the assigned checkout. For symbol lookups, use Serena through the existing MCP connection after confirming it points to that checkout. If Serena cannot open that checkout, use `rg` there.
- For library documentation, use the existing Context7 MCP connection and check its result against the version in `tech_stack.md`. Use the official versioned docs if Context7 lacks that version. In the Windows setup, reuse the configured search tools under `K:\tools for plugins` through MCP. Use `rg` and official docs if those tools are unavailable.
