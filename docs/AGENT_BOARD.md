# Agent Board — shared helper notes

Rules for helper agents (also in `AGENTS.md`):
- Read this file before you start a task. The main agent also gives you the entries that touch your work.
- Work only on your own files. Never let two helpers edit the same file at the same time.
- Add a short dated entry when you finish or get blocked: what you found, what files you changed, what you need from another helper, and what you can offer.
- If you need something from another helper, write a REQUEST on the board. The main agent passes it to that helper and brings the answer back.
- The main agent keeps the board current: merge duplicates, remove settled requests, and give each new helper the open entries for its work.
- When helpers run in parallel, the main agent is the only writer of this file. Each helper returns its entry in its report and the main agent adds it to the board, so two helpers never edit the board at the same time.
- Keep entries short and dated.

## Open requests

- None. REQ-001 and REQ-002 were answered and closed on 2026-12-16 (answers are in the entries below).

## Round 2026-12-16 — launch block + Jupiter margin

- MAIN [2026-12-16] Board created and rules added to `AGENTS.md`. Goals: (1) block launches when TWR < 1.0 with a clear message; (2) widen the Titan Ultra ship fuel margin on Jupiter (was about 11 t left).
- Launch Guard [2026-12-16] Found: TWR < 1.0 now blocks launches in `GameManager.start_mission()` and `restart_mission()` via `get_launch_block_reason()` / `can_launch_selected()`; covers title Start button, Enter/launch action, Mission Control launch and restart. Red labels `LblLaunchBlocked` (title) and `LblLaunchBlockedMC` (Mission Control) show the reason and clear on mission/rocket change and valid launch. Files: `scripts/game_manager.gd`, `scripts/menu_controller.gd`, `tests/menu_checks.gd`. Needs: nothing. Offers: the two guard methods for reuse. Answer to REQ-002: yes, rule is TWR < 1.0 blocked, TWR >= 1.0 allowed. Checks (helper run): MENU_CHECKS PASS, CONTRACTS PASS.
- Jupiter Margin [2026-12-16] Found: only the Jupiter Cloud Deck mission profile was retuned. Apogee target 8,000 m (peak ~12.2 km), separation 300 m/s, Platform B at x=2,200 m (was 3,400), timeout 750 s, reserve 100,000 kg. Titan Ultra parts unchanged. Ship fuel on Jupiter: 11,184 kg before -> 63,860 kg after (21.3% of the 300 t tank); booster 205,902 kg; both SAFE_TOUCHDOWN in 153.5 s. TWR at Jupiter 1.388 (>= 1.3), `validate(24.79)` empty. All 12 missions pass; Earth baseline unchanged. Files: `scripts/mission_catalog.gd`, `scripts/planet_catalog.gd`, `tests/planet_missions_checks.gd` (new check: Jupiter ship fuel >= 60,000 kg). Needs: nothing. Offers: answers to REQ-001 above; Titan Ultra still launches under the TWR < 1.0 block. Tried and rejected: long_600 tank + raised thrust (only ~23 t margin, 161.6 m stack). Helper checks: PLANET_MISSIONS 12/12, ROCKET_DESIGN_CHECKS, BUILDER_CHECKS, WORLDS_CHECKS pass.
- MAIN [2026-12-16] Verified: all 17 headless checks pass, 0 script errors (`/tmp/final3/`); `PLANET_MISSIONS PASS passed=12/12 failures=[]`; Jupiter ship fuel 63,860 kg, booster 205,902 kg, both SAFE_TOUCHDOWN, 153.5 s. Preview site redeployed and checked in browser: blocked-launch red message on Mission Control and the title screen, no flight started, no console errors (`docs/web-round2-*.png`). Docs updated. Local commit next; no push, no production deploy.

## Earlier entries

- None yet. Earlier round results are in `docs/WORK_STATUS.md`.
