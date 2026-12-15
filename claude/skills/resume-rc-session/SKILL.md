---
name: resume-rc-session
description: Bring back a home-server Remote Control session that shows as disconnected in the Claude app / claude.ai/code because the `claude remote-control` that spawned it exited (console rc closed, hs-claude-rc restarted or crashed). Works entirely from the phone - run it from any live session on the box. Use when Ethan runs /resume-rc-session, or asks to resume / revive / reconnect / continue a past or dropped session on the home-server.
---

# resume-rc-session

Sessions a `claude remote-control` spawned die with it. The replacement server
(`hs-claude-rc.service`, same environment) does not serve them again on its own,
and opening one from the phone can fail with `computer_unreachable`. But a
running server re-serves a session of its environment as soon as that session
gets a message. So: **send it a message from a live session**, and it comes back
with its full history. No `--session-id`, no stopping the service, no terminal.

**Restarting hs-claude-rc does not bring sessions back by itself.** On the
2026-12-15 10:54 CST restart only 1 of 3 dropped sessions returned on its own
(the env's base session). After any restart or console-rc handover, expect to
run this skill once per dropped session you want back.

(`claude remote-control --session-id <id>` is NOT usable here: it refuses while
hs-claude-rc serves the environment - "Environment ... is already being served
by another `claude remote-control` instance" - and stopping the service would
end every live session, this one included.)

Arguments: optionally a session title (or part of one) or a session id.

## Steps

1. **Find this box's environment.** `list_environments` (claude-code-remote MCP):
   the `kind: bridge` entry named `home-server:...`. Note its id (`env_...`).

2. **Find candidates.** `list_sessions` with `mine: true`, `limit: 100`. Keep rows
   that are `environment_kind: bridge`, not `SESSION_STATUS_ARCHIVED`, and are not
   this session. For each, `get_session` and keep those whose `environment_id` is
   the home-server env from step 1 and whose `connection_status` is
   `disconnected` (sessions on the workstation share the account: never touch
   another environment's sessions - one marked disconnected may still be running there).
   This takes one `get_session` per row (MCP only; it cannot be scripted from bash).

3. **Pick.** If Ethan named a session, match it by id or by title (loose,
   case-insensitive); if more than one matches, ask. With no argument, list the
   candidates (title, created, last updated) and ask which. Never guess.

4. **Wake it.** `send_message` to the chosen session id:

   > Reconnect from session "<this session's title>": reply only "reconnected" and take no other action.

   The message lands in that session's transcript; keep it this short and inert.

5. **Verify - wait, don't eyeball it.** About **1 minute is normal** (61s
   observed from send to connect), so never report failure early. Run the
   helper right after step 4; it polls the hs-claude-rc journal (with sudo) for
   `Connected .* <id>` every 15s for up to 3 min:

   ```bash
   ~/.claude/skills/resume-rc-session/wait-connected.sh <session id>   # [timeout=180] [interval=15]
   ```

   Exit 0 = connected (prints the journal line); the session's "reconnected"
   reply also arrives here as a cross-session message. Exit 1 = timed out: only
   then report failure, with `systemctl is-active hs-claude-rc` (if it is still
   waiting on a console rc, the session can only come back once that exits).
   Don't re-send repeatedly.

6. **Hand back.** Give Ethan the link `https://claude.ai/code/<session id>`; he
   continues it from the phone. (The reply/your test message will be its last
   turn - he can ignore them.)

## Notes

- Verified 2026-12-15: on Claude Code 2.1.346 a phone session orphaned when the
  console rc exited was re-served by hs-claude-rc after one `send_message`; and
  after a service restart that also moved the CLI to 2.1.347, a session spawned
  by the 2.1.346 server was woken the same way (via this skill, ~61s). A CLI
  version change across the restart does not matter.
- An **archived** session is not covered (untested); say so rather than trying.
- Sending the message directly from the phone in the dropped session should do
  the same, but the app may refuse while it shows the session as disconnected -
  that is why this goes through a live session.
