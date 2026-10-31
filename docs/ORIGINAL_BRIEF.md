Act as an experienced Godot developer and help me build a polished, native desktop 3D rocket flight game. I am a beginner: implement the project files yourself and explain any steps requiring my input.

My computer is a 2018 Intel MacBook Air with Intel UHD Graphics 617, running macOS Sonoma 14.8.9. Use standard Godot with GDScript. Preserve the renderer selected in the existing project and tune the game for this hardware.

The game should feature a Starship-inspired reusable two-stage rocket launching from a realistic coastal launch complex. After separation, both stages must automatically recover to their own designated landing platforms in the open ocean.

This updates the earlier single-stage scope. Two-stage flight, atmospheric transitions, and both automatic landings are required features of this version.

1. **Inspect and preserve the existing project.**

   Read project.godot, inspect existing scenes and scripts, and identify the installed Godot version. Use compatible APIs and consult official documentation when necessary.

   Continue from existing working systems. Preserve project settings unless a change is necessary. Briefly explain your implementation plan, then begin building. Make reasonable implementation decisions independently and ask me only about genuine blockers.

2. **Build a complete automatic mission.**

   Provide a title screen, mission setup, countdown, flight scene, HUD, pause menu, controls panel, and mission-results screen.

   The default mission must complete this sequence:

   - Launch the fully stacked vehicle from the main launch complex.
   - Perform a controlled ascent and safe stage separation.
   - Automatically guide the booster to Ocean Platform A.
   - Continue the upper ship’s ascent into the upper atmosphere or near-space.
   - Automatically guide the ship through atmospheric descent and recovery to Ocean Platform B.
   - Declare full mission success only when both vehicles have safely landed on their assigned platforms.

   Use a physically achievable suborbital trajectory for this version. Choose mission parameters and target distances that allow both recoveries with adequate fuel reserves.

   Include a default fully automatic mode that can complete the mission after I press Launch. Retain optional manual flight controls.

3. **Create a recognizable Starship-inspired design.**

   Model a tall, stainless-steel-looking two-stage vehicle with believable proportions and consistent detail.

   The booster should have a cylindrical body, visible stage interface, grid-fin-style control surfaces, and a clustered engine section.

   The upper ship should have a tapered nose, forward and aft flaps, a dark heat-shield side, metallic surfaces, and a recognizable engine section.

   Use lightweight meshes and materials. Suggest panel seams and heat-shield tiles through textures or material detail rather than thousands of separate objects.

   Add deployable landing supports to both vehicles for the offshore-platform recoveries. Treat this as a fictional game adaptation inspired by Starship, rather than an exact reproduction of its real recovery system.

   Keep the two stages visually distinguishable at a distance.

4. **Build a realistic-looking launch complex and terrain.**

   Create a coastal launch site with an elevated launch mount, service tower, access arms, hold-down hardware, flame-deflection structure, water-deluge equipment, pipes, storage tanks, roads, fences, lights, and ground markings.

   Animate a short launch sequence: countdown, light venting, arm retraction, ignition buildup, deluge, and release once launch conditions are satisfied.

   Include believable coastline shapes, beaches, low vegetation, hills, and distant terrain. Concentrate detail near the launch site and simplify distant scenery.

   Use proper ground and launch-mount collisions. The stack must start securely supported without intersecting geometry.

   Keep the ocean inexpensive to render, with restrained waves, reflections, shoreline variation, and a convincing distant horizon.

5. **Create two distinct offshore landing platforms.**

   Place two separate platforms in the open ocean, away from the launch complex:

   - Ocean Platform A is the booster’s designated recovery location.
   - Ocean Platform B is the upper ship’s designated recovery location.

   Give each platform a fixed, configurable position, unique identifier, clear landing markings, lights, deck structure, and correctly aligned collision geometry.

   Choose reachable positions during mission configuration and keep them fixed throughout the flight. Never move a platform beneath a descending vehicle to manufacture a successful landing.

   Use stable platform decks initially; ocean waves can remain visual. Moving-platform physics can be added later.

   Size the landing areas generously enough for the first reliable version. Landing targets must use the actual deck positions and heights.

6. **Implement configurable flight physics.**

   Use a RigidBody3D-based flight controller where practical, with forces and torques applied through Godot’s physics system.

   Model thrust, throttle, gravity, dry mass, remaining propellant, and aerodynamic forces. Apply thrust along each vehicle’s current longitudinal axis.

   Tie fuel consumption to engine output and update mass consistently. Keep gravity and aerodynamic forces from being applied twice.

   Give each stage independent engine settings, propellant, attitude control, and landing reserves. Protect recovery fuel during ascent in automatic mode.

   Configure sufficient launch thrust and suitable landing thrust. Account for the fact that mass changes during flight.

   Make aerodynamic control surfaces less effective as atmospheric density falls. Use bounded reaction-control assistance when appropriate in thin air.

   Expose important tuning values and document simplified physics assumptions.

7. **Make staging physically consistent.**

   Before separation, simulate the stack as one coherent assembly without overlapping active bodies fighting each other.

   At separation, create two independent vehicles with consistent inherited positions, orientations, and velocities. Update mass and propulsion ownership correctly.

   Provide a small separation impulse and enough clearance to prevent immediate collisions. Any temporary collision suppression must be limited to the separating pair.

   Stage separation should occur once and follow explicit mission conditions. The upper ship must continue its own ascent while booster recovery begins.

   A booster descent event must never accidentally command the upper ship to descend.

8. **Implement independent automatic recovery for both stages.**

   Each stage needs its own flight-state machine, landing target, guidance controller, engine control, fuel budget, and recovery status.

   Booster recovery should include separation clearance, attitude reorientation, a targeting or return burn as required, atmospheric descent, braking, final alignment, landing-support deployment, touchdown, and engine shutdown.

   Ship recovery should include continued ascent, engine cutoff, coast, atmospheric return, a controlled high-drag descent, a transition to upright flight, and a final powered landing. Include a Starship-inspired belly-first descent and flip maneuver where the simplified aerodynamics support it reliably.

   Guidance must continually use actual position, velocity, orientation, available thrust, remaining fuel, and target error.

   Calculate braking requirements from current conditions. Combine horizontal correction with vertical-speed control, respect actuator limits, and avoid oscillation or indefinite hovering.

   Drive the vehicles through forces, torques, throttle, and control surfaces. Do not tween their transforms along fixed paths, teleport them onto platforms, or refill fuel invisibly.

   Both stages must keep simulating and following guidance when offscreen. Switching camera targets must not pause a vehicle or disable its autopilot.

   If recovery becomes impossible, report an explicit failure state. Do not silently mark it as successful.

9. **Add layered atmosphere and altitude-dependent visuals.**

   Provide a continuous progression from the launch environment through the troposphere, stratosphere, and thinner upper atmosphere.

   Use approximate Earth-like layer boundaries: troposphere below roughly 12 km and stratosphere from roughly 12–50 km, with configurable transitions.

   Gradually reduce atmospheric density, pressure, haze, and aerodynamic influence with altitude. Keep these transitions continuous.

   Put ordinary weather clouds mainly in the lower atmosphere. Above them, show clearer visibility, a darker blue sky, and a stronger sense of altitude. Avoid sudden changes to a completely black sky at a single threshold.

   During descent, reverse the visual progression smoothly. Atmospheric heating effects should depend on speed and air density, rather than altitude alone.

   Use lightweight clouds and atmosphere shading suitable for the selected renderer. Maintain consistent altitude values across physics, atmosphere, and telemetry.

10. **Include stars now; defer full solar-system simulation.**

    Add a stable, attractive starfield and consistent Sun direction. Make star visibility respond to sky brightness, exposure, and atmospheric conditions.

    Keep sunlit vehicles illuminated even when the surrounding sky becomes dark. Stars should behave as a distant background, with no nearby-object parallax.

    Use an efficient sky shader or sky texture rather than thousands of individual scene objects.

    Use an Earth-focused, documented suborbital flight model for the first version. A local approximation with altitude-dependent gravity is acceptable within its stated limits.

    Leave planetary travel, multiple gravitational bodies, interplanetary trajectories, and a full solar-system map for later development.

11. **Plan explicitly for high-altitude precision.**

    Choose and document a world-coordinate strategy before extending flights to large distances.

    Keep physics and rendering accurate near the launch site and both landing platforms. Consider origin shifting or separate local simulation frames where needed.

    Handle both separated vehicles, not just the one being viewed. Camera changes and coordinate shifts must preserve their velocities, target positions, guidance state, and telemetry.

    If a distant vehicle uses a simplified simulation, it must continue evolving physically and transition back consistently. Never freeze or reposition it to its expected destination.

    Keep any distant planet or horizon representation separate from local collision geometry. Use the installed standard Godot build unless a genuine blocker requires discussion.

12. **Provide clear controls and control ownership.**

    Configure named InputMap actions:

    | Input | Action |
    |---|---|
    | Enter or Launch button | Start the automatic mission |
    | V | Switch the viewed vehicle after separation |
    | C | Cycle camera modes |
    | G | Toggle automatic/manual control for the selected vehicle |
    | Space | Toggle the engine in manual mode |
    | Up / Down arrows | Adjust throttle in manual mode |
    | W / S | Tilt along one axis |
    | A / D | Tilt along the perpendicular axis |
    | Q / E | Rotate around the vehicle’s longitudinal axis |
    | X | Cut the engine in manual mode |
    | T | Toggle manual attitude assistance |
    | R | Restart the entire mission |
    | Escape | Open or close the pause menu |
    | Mouse drag / scrolling | Orbit and zoom in orbit-camera mode |

    Automatic recovery must be enabled by default for both stages. Clearly display which vehicle is selected and who currently controls it.

    Changing the camera or viewed stage must not change control authority. Manual inputs should affect only the explicitly selected vehicle in manual mode.

    Clear held inputs when application focus is lost.

13. **Create stable, useful cameras.**

    Include chase, orbit, launch-tower tracking, and landing-platform views.

    Keep vehicles visible during acceleration, separation, descent, and landing. Avoid sudden camera flips when a rocket points vertically.

    Make smoothing independent of frame rate and handle terrain obstruction where practical.

    Allow immediate switching between booster and ship while both missions continue. Provide landing-event notifications so I can choose which recovery to watch.

    An optional cinematic mode may switch views at major events. Keep manual camera selection available and avoid rendering multiple expensive views simultaneously by default.

14. **Build a readable mission HUD.**

    Show selected vehicle, flight phase, altitude above the mission datum, ground or deck clearance, vertical speed, total speed, throttle, fuel, elapsed time, and control mode.

    Display separate recovery-status summaries for booster and ship, including assigned platform, target distance, and landing result.

    During recovery, show useful guidance information such as horizontal target error, descent speed, landing reserve, and current autopilot phase.

    Include an attitude indicator, mission objectives, event notifications, a Controls button, and a collapsible telemetry panel.

    Add a lightweight 2D mission map showing the launch site, both vehicles, and both fixed recovery platforms.

    All instruments must reflect actual simulation data. Use clear units, distinguish altitude from clearance, and design the UI for a 1280 × 720 window with larger-window scaling.

15. **Add responsive effects and sound.**

    Create controlled engine-plume effects that respond to throttle and atmospheric density. Use a bright core with warm highlights for the game’s visual style.

    Add launch steam, restrained smoke, pad dust where appropriate, separation effects, brief reaction-control jets, and landing-plume interaction near the platforms.

    Ensure effects stop when their engines are inactive. Cap particle counts and clean up temporary objects.

    Include subtle launch vibration and landing feedback, with a camera-shake toggle.

    Add local engine audio, countdown cues, staging feedback, and mission notifications. Use original procedural sounds or appropriately licensed local assets, with volume and mute controls.

    Atmospheric-return effects should match the simulated conditions. Do not force dramatic plasma effects onto a slow descent merely because the vehicle crossed an altitude threshold.

16. **Make touchdown, failure, pause, and reset reliable.**

    Evaluate touchdown from actual deck contact, vertical and horizontal speed, orientation, and location within the assigned landing area.

    Require a short stable-contact period before confirming recovery. Shut down the engine after a successful landing without destabilizing the vehicle.

    Distinguish safe touchdown, hard landing, platform miss, ocean impact, and crash. Landing on the wrong platform must not count as assigned-target success.

    Debounce collision events and prevent starting pad contact from registering as a landing.

    A mission restart must restore both stages, the assembled stack, fuel, engines, guidance controllers, timers, cameras, UI, effects, and mission state. Remove previous separated bodies and temporary objects.

    Pausing must stop both simulations and mission timers while leaving menu controls usable.

17. **Respect the hardware budget.**

    Start at a 1280 × 720 game viewport. Aim for a playable 30 FPS on my MacBook Air and report performance only when measured.

    Use modest geometry, shared materials, distance-based detail, restrained shadows, bounded effects, and lightweight terrain and water.

    Leave expensive volumetric and real-time global-illumination effects disabled initially. Provide graphics options that actually affect rendering workload.

    Optimize distant visuals without stopping either stage’s simulation.

    Preserve the selected renderer. If testing reveals a renderer-specific problem, explain the evidence before changing it.

18. **Organize the project and implement in milestones.**

    Separate vehicle configuration, flight dynamics, staging, mission logic, guidance, atmosphere, coordinates, cameras, telemetry, UI, and effects.

    Use reusable stage and platform scenes, configurable resources, and understandable scripts. Set scenes/main.tscn as the entry scene and configure all required input actions.

    Build in this order:

    - Stable stacked launch with usable cameras and telemetry.
    - Safe separation and independent simulation of both stages.
    - Reliable booster landing on Platform A.
    - Reliable ship return and landing on Platform B.
    - Atmospheric transitions, terrain, stars, presentation, and optimization.
    - Full-mission regression testing and handoff.

    These are implementation milestones within the requested build. Continue through both automatic recoveries rather than treating the initial launch prototype as completion.

19. **Verify behavior with explicit acceptance checks.**

    Locate the installed Godot executable and check imports, scripts, scenes, and startup. Fix errors before expanding functionality.

    Verify that the stack rests securely, launches successfully, consumes fuel, separates cleanly, and produces two independent vehicles.

    Test each recovery controller independently, then the combined mission. Check fuel reserves, late braking, target alignment, touchdown confirmation, and engine shutdown.

    Run at least three complete nominal missions from reset. Record each stage’s landing result, landing error, touchdown speeds, remaining fuel, and any failures.

    Test switching cameras repeatedly and leaving one stage offscreen throughout recovery. Both must continue correctly.

    Check pause/resume, focus changes, manual override and return to automatic mode, atmosphere transitions, coordinate shifts, and repeated resets.

    Test an unreachable or fuel-starved recovery case and confirm it reports failure honestly.

    Inspect the native game visually where tools permit. Headless validation alone does not establish that visuals, controls, landings, or performance work correctly. Clearly identify tests that still require my manual playthrough.

20. **Deliver a useful handoff.**

    Deliver the working project files and a concise README covering launch instructions, controls, stage configuration, fixed platform coordinates, flight tuning, performance settings, and known limitations.

    Explain the chosen coordinate system, simplified flight physics, atmosphere model, and the fictional adaptations to the Starship-inspired design.

    Report which tests passed, failed, or could not be performed. Never claim both recoveries are reliable unless the combined mission has actually been tested.

    Explain how to run the project in Godot and export a native macOS build when export templates are available.

    After the required two-stage recovery mission works, recommend later milestones for more accurate orbital mechanics, Earth curvature, a Moon destination, and eventually broader solar-system exploration.

    Prioritize dependable automatic recoveries, coherent visuals, readable instrumentation, and a satisfying launch-to-landing experience.