# Local model rules (OpenCode + Basalt/Qwen)

Applies to agents running on a local model in OpenCode. Each rule comes from a real mistake.

## Waiting and stopping

- A tool call never ends your turn. It starts another step, which sends the whole context through the model again.
- **To stop or to hand over: end the reply with plain text and no tool call.** Never call a tool (`execute`,
  `shell`, `read`, ...) to say "end", "done" or "waiting". Background results arrive as a new message.
- **To wait for something you started (build, test run, watcher): block on it in one shell call** with a timeout
  a little above the wait, at most 20 minutes per call. A blocking command costs no tokens; a loop of short checks
  costs a full step each.

  ```bash
  timeout 1200 tail --pid=<pid> -f /dev/null; tail -n 30 <log>
  ```

- Two things running at once: wait on the one that finishes first, report it, then wait on the next.

## Causes and reports

- Before you write "the cause is X", show the line that proves it (error text, request and response, source line).
  No proof: write "unverified" next to the guess.
- Never raise a timeout to make a run pass. Find the slow step first.
- Report a failure (step, verbatim error, cause) before you fix it. Fix one cause at a time.

## Code tasks

- Edit only the checkout and branch the task names. Check `git branch --show-current` before the first edit.
- Make the first edit within 15 tool calls. Not there yet? Stop and reply: what you found (file:line), what is
  unclear, the change you would make.
- Read each file once. Find symbols with one `grep -rn` over the module, not by opening files one by one.
- Two approaches both work: take the one with fewer changed lines. Write the choice in one line and do not reopen
  it ("Decision... no wait" loops burn hundreds of thousands of thinking tokens).
- Layout bugs (centring, height, overflow) are CSS bugs: fix with classes, never by measuring the DOM in JS.
- Do not commit unless asked.
