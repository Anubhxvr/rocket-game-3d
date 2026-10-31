# User's requested expedition experience — 31 October 2026

This is the authorized product direction. Completing the front-end/engine work does **not** complete this request. Preserve Godot/Jolt/OpenGL and existing validated recoveries; Python is design guidance, not a request to replace the existing engine.

## Acceptance sequence

1. Attractive main menu: Start, settings (FPS, graphics, independent audio), language, controls. World name and default Sol selection. Enter coastal Kennedy-inspired center; clouds, launch-ready button, physical tower countdown.
2. Countdown/ignition: interactive 33-engine diagram; each switch changes actual thrust/fuel and its own plume. Good Starship appearance, gimbals and white ground exhaust; measured Max Q effects and throttle recommendation.
3. Minimal flight instruments plus advanced telemetry and clear controls. Manual flight with recommended/current trajectories and velocities. Engine cutoff and manual separation; reaction jets separate stages with conserved momentum. Booster is autonomous after separation, continues offscreen, lands geographically away, then camera returns to upper stage.
4. Curved Earth with ocean/land/cloud layers and stable double-precision orbital state. Reach genuine LEO. Map selects View separately from control ownership. Pause offers continue, return to menu, new launch clearing fleet, new launch preserving fleet. Named worlds persist across sessions. Delete an old booster to clear a landing site.
5. Multiple independently propagated spacecraft. Relative orbit and rendezvous guidance; optional automatic rendezvous. Manual RCS translation with configurable W/S throttle; appropriate rotation bindings remain available. Two animated belly docking hatches; magnetic soft capture only inside distance/speed/alignment bounds, then constrained docking. Bidirectional, capacity-limited, mass-conserving fuel transfer. Undock and return tanker manually/automatically.
6. Actual deorbit, atmospheric heating/plasma, persistent hull damage and expansion presentation, belly braking, late flip and engine-managed landing. Ground scan chooses reachable collision-supported, slope/clearance-safe site on Earth. Autopilot failures remain explicit rather than guaranteed rescues.
7. Mars targeting: transfer window/trajectory/velocity guidance; manual engines/throttle or autopilot. Stoppable time warp with accurate coast propagation and encounter/burn/atmosphere safety gates. Mars arrival and orbit capture use its gravity/atmosphere, not Earth constants.
8. Mars terrain: forced landing-site scanning/guidance, rough-site capability within physical stability bounds, entry/landing. Animated cargo hatch/ramp and rover unfolding/deployment/solar panels. Map selection and rover driving on collision terrain.
9. Mars ascent, orbit, Earth transfer/time warp, Earth capture and scanning reentry/landing. Save/load/relaunch/ownership work throughout the round trip.

## Dependency order and evidence

- Front end, propulsion isolation, manual staging and recovery ownership can extend the current local mission now.
- Persistent identity/fleet must distinguish vehicle type, active launch, camera target and controlled craft. Never silently delete retained craft or serialize render positions as interplanetary coordinates.
- Before orbital flight: independent double scalar/vector inertial state in SI, common epoch, frame adapters and render origin. Keep local landing Jolt physics, avoid double gravity/fuel integration, transfer both stages' state consistently. Verify circular/eccentric trajectories, angular momentum/energy, time warp and frame round trips before claiming LEO.
- Then persistent fleet, orbit insertion/deorbit, rendezvous, docking/fuel, patched-conic transfers, landable terrain/scanning, rover and round-trip validation.
- The existing Solar Atlas is educational visualization, not campaign travel. Existing 7.5 km/s thermal lab is a destructive vertical test, not a validated deorbit.
- A complete acceptance run needs native presentation plus physical numerical evidence; synthetic captures and direct state injection alone cannot prove a playable journey.
