# Task router (example: copy, rename, fill in for your project)

<!--
Why this file exists: a local 35B model does not find your team's rules by itself. In OpenCode it reads only
AGENTS.md files on its path and the files listed under "instructions" in opencode.json. It does not open skills,
long docs or memory notes unless a loaded file tells it which one to read for which task.
Keep this file small (about 5 KB): it is loaded into every session and context is the scarce resource.
One line per rule. Each rule should come from a real mistake; add the next one when the model makes it.
Add its path to "instructions" in ~/.config/opencode/opencode.json, then restart OpenCode.
-->

Before you start, find the task type below and read the files it names. Do not read other docs "just in case".

## Task -> read first -> hard rules

- **Bug fix in the app** -> `<repo>/AGENTS.md`, the module's README
  - Reproduce first; name the cause only with the line that proves it.
  - Fix in the narrowest layer. No new dependencies.
- **New UI component / screen** -> `<repo>/docs/ui-components.md`
  - Search the shared UI package for an existing component before writing one (`grep -rn "<Name>" packages/ui`).
  - Text goes through i18n keys, never hard-coded.
- **API change** -> `<repo>/docs/api-conventions.md`
  - Shared request/response types live in `<path>`; do not redeclare them in a module.
- **Tests** -> `<repo>/docs/testing.md`
  - Never raise a timeout to make a test pass. App bug: keep the test red and report it.
- **Ticket / issue work** -> `<repo>/docs/ticket-workflow.md`
  - Read the ticket with `<script>`; move status only with `<script>`.

## Conventions (one line each; link the long doc)

- Structure: `<where modules, pages, hooks, types live>`; new files follow the nearest sibling's layout.
- Reuse: shared components in `<path>`, helpers in `<path>`, shared types in `<path>`. Search before writing new.
- Naming: `<files kebab-case, components PascalCase, hooks useX, ...>`.
- Styling: `<Tailwind classes / design tokens only, no inline styles, ...>`.
- Errors and logging: `<how API errors are thrown and shown>`.
- Git: branch `<pattern>`, commit message `<format>`, PR target `<branch>`. Forbidden: `<force push, editing generated files, ...>`.

## Always

- Work in the checkout and branch the task names. Check the branch before the first edit.
- First edit within 15 tool calls; otherwise stop and report what you found.
- Do not commit or push unless asked.
