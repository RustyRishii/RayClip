// SUPAFORK_HOOK_OWNER=supafork-session-sync-v1
import { spawnSync } from "node:child_process"

const COMMANDS: string[][] = [["/usr/bin/env","sf"],["/Users/rishikeshbidkar/.supafork/bin/supafork"]]
const ROOT = "/Users/rishikeshbidkar/projects/RayClip"

export default function (pi: any) {
  let currentSessionID: string | undefined

  function sessionID(event: any, ctx: any): string | undefined {
    const direct = event?.session_id ?? event?.sessionId ?? event?.sessionID
    if (typeof direct === "string" && direct) return direct
    const file = ctx?.sessionManager?.getSessionFile?.()
    if (typeof file !== "string" || !file) return currentSessionID
    const stem = file.split(/[\\/]/).pop()?.replace(/\.jsonl$/, "")
    const separator = stem?.indexOf("_") ?? -1
    return separator >= 0 ? stem?.slice(separator + 1) : stem
  }

  function run(eventName: string, event: any, ctx: any) {
    const id = sessionID(event, ctx)
    if (id) currentSessionID = id
    const cwd = typeof ctx?.cwd === "string" && ctx.cwd ? ctx.cwd : ROOT
    for (const [command, ...prefix] of COMMANDS) {
      if (!command) continue
      try {
        const result = spawnSync(command, [...prefix, "hooks", "pi", eventName, "--root", ROOT], {
          cwd: ROOT,
          input: JSON.stringify({ session_id: id ?? "", cwd }) + "\n",
          stdio: ["pipe", "ignore", "ignore"],
          timeout: 3000,
        })
        if (result.status === 0) return
      } catch {
        // Try the next runtime candidate.
      }
    }
  }

  pi.on("agent_end", async (event: any, ctx: any) => run("agent_end", event, ctx))
  pi.on("session_shutdown", async (event: any, ctx: any) => {
    run("session_shutdown", event, ctx)
    currentSessionID = undefined
  })
}
