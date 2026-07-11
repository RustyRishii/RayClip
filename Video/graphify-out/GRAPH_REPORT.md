# Graph Report - Video  (2026-07-11)

## Corpus Check
- 6 files · ~1,178 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 55 nodes · 59 edges · 8 communities (6 shown, 2 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `75f6181c`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- [[_COMMUNITY_Community 0|Community 0]]
- [[_COMMUNITY_Community 1|Community 1]]
- [[_COMMUNITY_Community 2|Community 2]]
- [[_COMMUNITY_Community 3|Community 3]]
- [[_COMMUNITY_Community 4|Community 4]]
- [[_COMMUNITY_Community 5|Community 5]]
- [[_COMMUNITY_Community 6|Community 6]]
- [[_COMMUNITY_Community 7|Community 7]]

## God Nodes (most connected - your core abstractions)
1. `compilerOptions` - 9 edges
2. `ease()` - 7 edges
3. `scripts` - 5 edges
4. `Rayclip launch film — Remotion` - 3 edges
5. `Scene()` - 2 edges
6. `Intro()` - 2 edges
7. `ClipboardScene()` - 2 edges
8. `FileScene()` - 2 edges
9. `ScreenshotScene()` - 2 edges
10. `BatteryScene()` - 2 edges

## Surprising Connections (you probably didn't know these)
- None detected - all connections are within the same source files.

## Import Cycles
- None detected.

## Communities (8 total, 2 thin omitted)

### Community 0 - "Community 0"
Cohesion: 0.18
Nodes (10): compilerOptions, jsx, lib, module, moduleResolution, noEmit, skipLibCheck, strict (+2 more)

### Community 2 - "Community 2"
Cohesion: 0.25
Nodes (7): devDependencies, @types/react, @types/react-dom, typescript, name, private, version

### Community 3 - "Community 3"
Cohesion: 0.29
Nodes (7): BatteryScene(), ClipboardScene(), ease(), FileScene(), Intro(), Scene(), ScreenshotScene()

### Community 4 - "Community 4"
Cohesion: 0.33
Nodes (6): dependencies, react, react-dom, remotion, @remotion/cli, @remotion/media

### Community 5 - "Community 5"
Cohesion: 0.40
Nodes (5): scripts, render, render:preview, studio, typecheck

### Community 6 - "Community 6"
Cohesion: 0.50
Nodes (3): Commands, Motion system, Rayclip launch film — Remotion

## Knowledge Gaps
- **28 isolated node(s):** `name`, `version`, `private`, `studio`, `render` (+23 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `dependencies` connect `Community 4` to `Community 2`?**
  _High betweenness centrality (0.052) - this node is a cross-community bridge._
- **Why does `scripts` connect `Community 5` to `Community 2`?**
  _High betweenness centrality (0.043) - this node is a cross-community bridge._
- **What connects `name`, `version`, `private` to the rest of the system?**
  _28 weakly-connected nodes found - possible documentation gaps or missing edges._