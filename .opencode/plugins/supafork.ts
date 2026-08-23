// SUPAFORK_HOOK_OWNER=supafork-session-sync-v1
import { spawnSync } from "node:child_process"

const COMMANDS: string[][] = [["/usr/bin/env","sf"],["/Users/rishikeshbidkar/.supafork/bin/supafork"]]
const ROOT = "/Users/rishikeshbidkar/projects/RayClip"

export const SupaforkSessionSync = async () => {
  const topLevelSessions = new Set<string>()
  const childSessions = new Set<string>()

  function run(eventName: string, sessionID: string | undefined) {
    if (!sessionID) return
    for (const [command, ...prefix] of COMMANDS) {
      if (!command) continue
      try {
        const result = spawnSync(command, [...prefix, "hooks", "opencode", eventName, "--root", ROOT], {
          cwd: ROOT,
          input: JSON.stringify({ session_id: sessionID, cwd: ROOT }) + "\n",
          stdio: ["pipe", "ignore", "ignore"],
          timeout: 3000,
        })
        if (result.status === 0) return
      } catch {
        // Try the next runtime candidate.
      }
    }
  }

  return {
    event: async ({ event }: { event: any }) => {
      try {
        const properties = event?.properties ?? {}
        if (event?.type === "session.created") {
          const info = properties.info
          if (typeof info?.id === "string" && info.id) {
            if (info.parentID) childSessions.add(info.id)
            else topLevelSessions.add(info.id)
          }
        } else if (event?.type === "message.updated") {
          const id = properties.info?.sessionID
          if (typeof id === "string" && id && !childSessions.has(id)) topLevelSessions.add(id)
        } else if (
          event?.type === "session.idle" ||
          (event?.type === "session.status" && properties.status?.type === "idle")
        ) {
          const id = properties.sessionID
          if (typeof id === "string" && topLevelSessions.has(id)) run("idle", id)
        } else if (event?.type === "session.deleted") {
          const id = properties.info?.id ?? properties.sessionID
          if (typeof id === "string") {
            topLevelSessions.delete(id)
            childSessions.delete(id)
          }
        } else if (event?.type === "server.instance.disposed" || event?.type === "global.disposed") {
          for (const id of topLevelSessions) run("disposed", id)
          topLevelSessions.clear()
          childSessions.clear()
        }
      } catch {
        // Session sync must never interfere with the harness.
      }
    },
  }
}
