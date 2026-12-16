# Project preferences

- During sustained work, check account usage at checkpoints. When a relevant usage window approaches exhaustion (90% used), save progress and schedule a chat continuation for one minute after its reported reset, accounting for any other exhausted window. Confirm actual scheduling success; never assume reset times or promise continuous monitoring. Resume from saved checkpoints with concise output. The user removed the two-attempt limit and authorized resuming blocked work, including cloud setup and remaining game improvements.

- Preserve quality while minimizing tokens: use concise checkpoints, targeted searches, narrow excerpts, batched independent checks, and compact validation summaries. Keep decisions, completed checks, and remaining work current; save detailed logs to disk when useful.
- Run risk-appropriate validation; do not skip necessary checks or hide uncertainty to save tokens. Avoid redundant polling and screenshots.
- Keep responses concise and technical, without greetings, filler, or generic advice. For code changes, prefer focused diffs of modified functions/classes; avoid whole-file rewrites unless necessary. Use inline comments for complex math and vector logic.

# Helper agents: shared board (every round)

- Use `docs/AGENT_BOARD.md` in every round from now on.
- Before a helper starts a task, it reads `docs/AGENT_BOARD.md`. The main agent also passes it the entries that matter for its task.
- Each helper adds a short entry when it finishes or gets blocked: what it found, what files it changed, what it needs from another helper, and what it can offer. Keep entries short and dated.
- If helper A needs something from helper B, A writes the request on the board. The main agent passes it to B and brings B's answer back to A.
- The main agent keeps the board current: merge duplicates, remove settled requests, and give each new helper the open entries that touch its work.
- Never let two helpers edit the same file at the same time. When helpers run in parallel, the main agent is the only writer of `docs/AGENT_BOARD.md`; each helper returns its entry in its report and the main agent adds it to the board.

# Rocket simulator architecture

- Target Python with Panda3D/Ursina rendering and a C-backed rigid-body engine such as PyBullet/MuJoCo; respect the existing stack before introducing dependencies.
- Use SI units, 6DOF rigid-body dynamics, a fixed physics timestep, and quaternion rotations.
- Model gravity, aerodynamic drag, and fuel depletion with corresponding mass and inertia updates.
- Support propulsive landing with multi-axis PID guidance for descent/throttle and attitude, engine-gimbal thrust vector control, and RCS for exoatmospheric orientation.
- Strictly separate game state, input, physics stepping, guidance, and rendering through modular OOP or ECS. Decouple render cadence from physics.
- Prefer GPU-instanced effects/shaders for exhaust; avoid per-particle Python CPU work.
- Apply these as design guidance for requested work, not authorization to rewrite the project or implement every feature at once.
