# Project preferences

- During sustained work, check account usage at checkpoints. When a relevant usage window approaches exhaustion (about 95% used / 5% remaining), save progress and schedule a chat continuation for one minute after its reported reset, accounting for every other limiting window. Confirm actual scheduling success; never assume reset times or promise continuous monitoring. Resume from saved checkpoints with concise output. Prefer verified cloud execution so work can continue while the laptop is off; local scheduled prompts require the laptop and app running and are not a cloud fallback. If cloud scheduling is unavailable, save progress and report the limitation explicitly. The user removed the two-attempt limit and authorized resuming blocked work, including cloud setup and remaining game improvements.
- At that threshold, stop feature work and prioritize only a safe checkpoint and verified continuation scheduling. Reuse docs/CONTINUATION.md; recheck live limits on wake before resuming. Account allowances reset on reported schedules; conversation context capacity is separate and needs a checkpoint/compaction rather than a timed reset. Exact threshold detection is best effort at checkpoints because account usage is shared.
- Prefer local execution while the laptop is on and cloud execution while it is off. Automatic power-state detection and local/cloud handoff are not established; never claim they are configured. Transfer the latest code and checkpoint before changing execution location, avoid concurrent edits, and verify destination execution. A ready cloud environment does not establish cloud scheduling support.

- Preserve quality while minimizing tokens: use concise checkpoints, targeted searches, narrow excerpts, batched independent checks, and compact validation summaries. Keep decisions, completed checks, and remaining work current; save detailed logs to disk when useful.
- Run risk-appropriate validation; do not skip necessary checks or hide uncertainty to save tokens. Avoid redundant polling and screenshots.
- Keep responses concise and technical, without greetings, filler, or generic advice. For code changes, prefer focused diffs of modified functions/classes; avoid whole-file rewrites unless necessary. Use inline comments for complex math and vector logic.

# Rocket simulator architecture

- Target Python with Panda3D/Ursina rendering and a C-backed rigid-body engine such as PyBullet/MuJoCo; respect the existing stack before introducing dependencies.
- Use SI units, 6DOF rigid-body dynamics, a fixed physics timestep, and quaternion rotations.
- Model gravity, aerodynamic drag, and fuel depletion with corresponding mass and inertia updates.
- Support propulsive landing with multi-axis PID guidance for descent/throttle and attitude, engine-gimbal thrust vector control, and RCS for exoatmospheric orientation.
- Strictly separate game state, input, physics stepping, guidance, and rendering through modular OOP or ECS. Decouple render cadence from physics.
- Prefer GPU-instanced effects/shaders for exhaust; avoid per-particle Python CPU work.
- Apply these as design guidance for requested work, not authorization to rewrite the project or implement every feature at once.
