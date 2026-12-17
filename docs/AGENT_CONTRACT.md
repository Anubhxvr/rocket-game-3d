# Agent contract — standing rules

1. **Budget 0 kr.** Offline, self-made textures and assets only. No paid services, accounts, plugins, fonts or network dependencies.
2. **High is the full look.** Do not cut High visuals to make a test pass. Low/Balanced may simplify only as the design tables say.
3. **No deploy.** Do not run preview, production, TestFlight or store deployment. Web/macOS export presets stay local and unchanged except when a round explicitly changes them.
4. **Protected systems.** Do not change `RocketMath`, `ComboTable`, rocket/part presets, mission definitions, campaign ladder or the save format unless the round brief explicitly asks for it.
5. **Scope discipline.** Build only the round brief and the approved plan. Keep out-of-scope layers/features out. Read the attached design sections and follow their data/tier tables.
6. **Plan first.** Post a short plan with real filenames, hooks, signatures, tier impact, tests and risks; wait for approval before code when the brief says so.
7. **Seams and data.** Keep required method signatures exact. All new colour hex literals for a round live in its data file (`cloud_db.gd` for clouds); no hex literals in other new cloud files.
8. **Evidence is honest.** Run the smallest useful checks, then the required suite on the pushed commit. Record exact sizes, hashes, draw proxies and a real unverified list in `docs/<round>_results.json`. Headless has no GPU renderer: never write fake screenshots; record `"not captured"` and list the device checks that remain unverified.
9. **Docs stay current.** Update `docs/ROUND_STATE.md`, `docs/WORK_STATUS.md`, `docs/AGENT_BOARD.md`, `docs/FINAL_VERIFICATION.md` and `README.md` with each shipped round.
10. **Push gate.** Push to `main` only when the full suite is green on the commit, verify the remote SHA, report what a player sees, and end with the round's exact completion line.
