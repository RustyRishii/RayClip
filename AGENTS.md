## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

When the user types `/graphify`, invoke the `skill` tool with `skill: "graphify"` before doing anything else.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- Dirty graphify-out/ files are expected after hooks or incremental updates; dirty graph files are not a reason to skip graphify. Only skip graphify if the task is about stale or incorrect graph output, or the user explicitly says not to use it.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).

## verification

This applies to **all Codex agents and sub-agents** working in this repo. When
an agent or sub-agent completes an implementation task, it must run the relevant
builds before reporting done:

- macOS changes: run `./build.sh` from `mac-app/`.
- Android changes: run `./gradlew assembleDebug` from `android/`.
- Server changes: run the server's available validation/build command, or at
  least `node --check src/server.js` from `server/` when there is no stronger
  command.
- Cross-component changes: build every affected component.

If a build cannot be run, report the exact reason and the remaining risk.
