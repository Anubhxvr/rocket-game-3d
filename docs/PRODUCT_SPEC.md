You are building my spaceflight game into a beautiful, interactive, satisfying Earth–Mars exploration experience.

Your job is to implement the game, test it, fix problems, and keep improving it. Do not stop at a design document, a mockup, a menu, or a collection of disconnected demonstrations. Work toward one coherent, playable journey.

Treat this as a long-term product specification. Implement it in sensible stages while keeping the game playable. Be honest about what works, what remains approximate, and what has actually been validated.

1. UNDERSTAND AND PRESERVE THE PROJECT

Before editing:
- Read AGENTS.md, the active checkpoint at the top of docs/WORK_STATUS.md, and docs/CONTINUATION.md.
- Inspect the existing implementation and reuse working systems.
- Check whether acceptance tests or background simulations are running. Do not start duplicate simulations or change physics underneath an active acceptance run unless resolving a demonstrated failure.
- Preserve existing user work, saves, assets, Git history, and the current project architecture.
- Respect the existing Godot 4.7.2, GDScript, Jolt, and Compatibility rendering stack. Do not rewrite the game in another engine or language.
- Keep game state, physics, guidance, input, rendering, UI, and persistence separate.
- Continue using SI units, fixed physics stepping, quaternion orientation, and double-precision global orbital state.
- Keep rendering coordinates local enough to avoid floating-point jitter.
- Advance all vehicles using a shared simulation epoch.

Use GitHub freely within the authorized repository and checkpoint branch. Preserve main unless explicitly instructed to merge. Do not treat the unborn local Git repository as permission to replace files or discard work.

Work independently on routine implementation decisions. Do not repeatedly ask me to approve obvious, reversible steps.

Never claim that cloud execution, background continuation, a deployment, or a scheduled wake works unless you have verified it.

Follow the project’s account-usage checkpoint and continuation instructions.

2. THE EXPERIENCE I WANT

The game should make me feel like I am running an ambitious space program and personally flying its most important missions.

The central experience is:

Beautiful space center → dramatic launch → manual or automatic ascent → booster recovery → Earth orbit → repeated tanker launches → rendezvous and docking → fuel transfer → Mars departure → interplanetary cruise → Mars orbit → intelligent landing-site selection → atmospheric descent → physical landing → rover deployment → exploration → surface fuel production → Mars ascent → orbital refueling → Earth return → reentry → final landing.

Every transition must preserve the actual spacecraft, fuel, damage, payload inventory, mission history, and world state.

I should be able to:
- Fly manually.
- Use individual assists.
- Follow readable guidance.
- Delegate an entire maneuver to autopilot.
- Take over smoothly.
- Switch vehicles.
- Watch another vehicle without controlling it.
- Leave older spacecraft and bases operating independently.
- Save, quit, resume, and continue the same expedition.

Make the journey exciting and understandable without making every action effortless.

The game should reward good decisions, precision, exploration, and successful operations. It should not punish players with unexplained failures, confusing interfaces, or hours of real waiting.

3. VISUAL IDENTITY AND ATMOSPHERE

Create a consistent visual identity across menus, vehicles, flight displays, maps, and surface interfaces.

Aim for:
- Clean aerospace presentation.
- Dark translucent panels with strong readability.
- Restrained cyan, white, amber, and red accents.
- Consistent typography, spacing, icons, and button behavior.
- Excellent contrast against clouds, terrain, darkness, and plasma.
- Smooth transitions and subtle animations.
- Clear visual hierarchy.

Color meanings:
- Cyan: actual vehicle state, selection, and current trajectory.
- Gold: planned trajectory, target orbit, or recommended guidance.
- Green: safe conditions and completed objectives.
- Amber: caution, limited margin, or required attention.
- Red: immediate hazard, failure, or critical shortage.

Use animation to communicate useful information:
- Engines spooling.
- Hatches unlocking.
- Docking alignment improving.
- Fuel flowing between spacecraft.
- Solar panels deploying.
- A landing site being evaluated.
- Autopilot changing phases.

Avoid excessive flashing, constant alarms, giant panels, and decorative UI that obscures the spacecraft.

Provide cinematic cameras, but keep them optional. Never unexpectedly remove control during a critical manual maneuver.

4. MAIN MENU, SETTINGS, AND WORLD CREATION

Build a polished main menu with:
- Continue.
- Start new world.
- Load world.
- Training and challenges.
- Settings.
- Controls.
- Credits.
- Quit.

The background should feel alive: a space center, an orbiting spacecraft, or another appropriate scene with restrained ambient motion.

New-world setup should include:
- World name.
- Supported solar-system configuration.
- Mission or progression mode.
- Assistance preset.
- Difficulty.
- A clear explanation of what the selected configuration supports.

Do not offer selectable configurations that are not actually implemented.

Settings should include:
- Resolution and display mode.
- FPS limit and VSync.
- Graphics quality.
- Clouds, shadows, reflections, terrain detail, effects quality, and render distance where supported.
- Master, music, engines, environment, UI, and voice volume.
- Language.
- Camera sensitivity and inversion.
- Key rebinding.
- UI scale.
- Color-accessibility options.
- Reduced camera shake.
- Reduced flashing.
- Tutorial and guidance preferences.
- Confirmation settings for destructive actions.

Apply settings immediately where practical and persist them reliably.

Translate visible text consistently. Do not provide a language selector that changes only a few menu labels.

5. MAKE THE SPACE CENTER FEEL LIKE A PLACE

Create a coastal launch complex inspired by real modern launch infrastructure, with its own coherent identity.

Include:
- Launch tower and launch mount.
- Roads and service areas.
- Assembly or integration buildings.
- Propellant storage.
- Recovery areas.
- Ocean and coastline.
- Atmospheric haze.
- Moving clouds.
- Appropriate lighting and shadows.
- A visible countdown display beside the tower.

Prioritize the view from the player’s normal cameras before adding distant decorative detail.

The launch preparation sequence should be interactive:
- Inspect vehicle status.
- Review the mission.
- Check propellant and payload.
- Select guidance.
- Review staging and recovery plans.
- Start the countdown.
- Hold or cancel the countdown safely.
- Resume after a hold.
- Understand why a launch is inhibited.

Make ignition and liftoff dramatic through sound, vibration, lighting, exhaust, pad effects, and camera framing.

Do not spawn the rocket into an orbit after showing a launch animation. The vehicle must actually fly there.

6. SPACECRAFT AND ENGINE INTERACTION

Build a convincing Starship-style two-stage vehicle with:
- A 33-engine booster.
- A six-engine upper stage.
- Visible engine clusters.
- Individual engine status.
- Individual engine switching.
- Real thrust and fuel consequences.
- Gimbaling consistent with the engine’s supported axes and limits.
- RCS thrusters.
- Separation hardware.
- Fins or flaps.
- Landing hardware.
- Cargo and docking hatches.
- Thermal surfaces.
- Persistent wear and scorch state.

Each enabled engine should produce its own appropriately positioned plume.

Engine behavior should include:
- Ignition delay or spool-up.
- Shutdown behavior.
- Throttle limits.
- Available thrust.
- Propellant consumption.
- Gimbal limits.
- Clear unavailable or failed states.

Do not let the UI report that an engine is off while its thrust or plume continues.

Make the engine panel useful:
- A recognizable cluster layout.
- Hover or selection details.
- Clear enabled, firing, inhibited, and failed states.
- A way to identify an engine on the vehicle.
- Group controls alongside individual controls.

If I disable engines, autopilot must adapt to the remaining authority or explain why the maneuver is no longer feasible.

Use a conserved propellant model. If fuel is represented as combined propellant rather than separate methane and oxygen tanks, document that approximation and do not present unsupported mixture-management controls.

7. FLIGHT FEEL AND MANUAL CONTROL

Manual flight should feel responsive, weighty, and predictable.

Provide:
- Throttle control.
- Pitch, yaw, and roll.
- Engine cutoff.
- Staging.
- RCS translation.
- RCS rotation or attitude assistance.
- Camera controls.
- A quick controls overlay.
- Clear indication of which vehicle receives input.

Keep input bindings consistent across flight phases.

Make throttle changes smooth and visible. Show target throttle and actual engine response when they differ.

Provide optional assists:
- Attitude hold.
- Prograde and retrograde hold.
- Radial and normal alignment.
- Target alignment.
- Rotation damping.
- Landing guidance.
- Ascent guidance.
- Docking alignment.

An assist must have a clear scope. “Attitude hold” should not secretly complete an orbital maneuver.

Display:
- The actual trajectory.
- The recommended trajectory or maneuver.
- The deviation between them.
- The next useful action.

Explain guidance in plain language:
- “Reduce throttle through maximum dynamic pressure.”
- “Rotate toward the guidance marker.”
- “Your periapsis is still inside the atmosphere.”
- “Relative speed is too high for docking.”
- “Return propellant margin is low.”

Do not overwhelm beginners with every technical quantity at once.

8. AUTOPILOT MUST BE A REAL FLIGHT SYSTEM

Autopilot is a major feature, not a scripted animation.

Build it as a hierarchy:
- Mission planner.
- Maneuver planner.
- Phase manager.
- Guidance.
- Attitude and translation control.
- Engine and actuator allocation.
- Safety monitoring.

Separate planning from execution.

The planner should answer:
- What is the objective?
- Is it currently feasible?
- What propellant is required?
- What reserve is required?
- What assumptions and constraints apply?
- What happens if the maneuver is interrupted?

The executor should continuously compare actual state with the plan and correct within available control authority.

Use explicit phases with readable transitions, such as:
- Waiting for launch.
- Ignition.
- Liftoff.
- Pitch program.
- Max-Q management.
- Booster cutoff.
- Separation.
- Upper-stage ascent.
- Orbit insertion.
- Coast to maneuver.
- Alignment.
- Burn.
- Verification.
- Rendezvous.
- Proximity approach.
- Docking.
- Atmospheric entry.
- Landing approach.
- Touchdown confirmation.

Each phase needs:
- Entry conditions.
- Exit conditions.
- Control outputs.
- Timeouts.
- Failure conditions.
- A safe interruption strategy.

Control systems should account for:
- Changing mass.
- Remaining fuel.
- Available engines.
- Thrust-to-weight ratio.
- Actuator saturation.
- Gimbal limits.
- Atmospheric density.
- Drag.
- Attitude error.
- Angular rate.
- Terrain clearance.
- Braking distance.
- Navigation error.

Use appropriate controller safeguards:
- Anti-windup.
- Rate limits.
- Smooth command transitions.
- Sensible filtering.
- Bounded corrections.
- Explicit handling of insufficient control authority.

Autopilot must not:
- Teleport the spacecraft.
- Assign an orbital velocity as a shortcut.
- Create fuel.
- Ignore disabled engines.
- Rotate a landed vehicle through the ground.
- Skip a dangerous atmosphere crossing during time warp.
- Claim a safe landing when contact was unsafe.
- Continue indefinitely in a failed phase.

Make autopilot dependable within a documented operating envelope. Do not promise success from physically unrecoverable states.

When recovery is impossible, say why:
- Insufficient stopping distance.
- Insufficient propellant.
- Excessive angular rate.
- Unreachable landing site.
- Excessive terrain slope.
- Inadequate remaining thrust.

Offer appropriate alternatives:
- Hold.
- Replan.
- Abort.
- Return to a safe orbit.
- Choose another site.
- Continue manually.

9. MAKE AUTOPILOT UNDERSTANDABLE AND ENJOYABLE

Show a compact autopilot card containing:
- Current objective.
- Current phase.
- Next action.
- Time to action.
- Propellant margin.
- Any limiting condition.

Example:
“Mars capture
Aligning retrograde
Burn begins in 42 seconds
Estimated burn: 3 min 10 sec
Reserve after capture: 108 t”

Allow me to:
- Preview a plan.
- Accept it.
- Modify supported parameters.
- Pause execution safely.
- Cancel it.
- Take over manually.
- Re-enable assistance from the current state.

Use smooth control handoff. Clear stale control inputs so re-enabling autopilot does not fight a held manual command.

Provide an optional “teach me” display explaining the maneuver while autopilot flies it.

Autopilot should support:
- Launch and ascent.
- Max-Q throttle management.
- Staging.
- Booster recovery.
- Orbit insertion.
- Rendezvous and plane matching.
- Docking.
- Undocking clearance.
- Interplanetary departure.
- Course corrections.
- Orbit capture.
- Deorbit.
- Entry.
- Landing.
- Mars ascent.
- Earth return.

Manual players should be able to follow equivalent guidance rather than being excluded from important mission phases.

10. ASCENT, STAGING, AND BOOSTER RECOVERY

During ascent:
- Show useful flight telemetry.
- Display the planned ascent corridor.
- Indicate max-Q approach and passage.
- Produce appropriate condensation or compression effects under suitable conditions.
- Recommend throttle reduction when appropriate.
- Distinguish aerodynamic effects from reentry plasma.

Stage separation should include:
- Correct engine and mechanical sequencing.
- A visible physical separation.
- Bounded separation impulses or thruster action.
- Collision avoidance.
- Independent vehicle state afterward.

If the booster becomes autonomous after separation, communicate that clearly.

The booster should recover using its actual downrange state and available propellant.

Let me watch booster recovery and then return to the upper stage without losing the upper stage’s progress.

Make camera switches optional or clearly signposted. Preserve the distinction between watching and controlling.

11. ORBITAL FLIGHT AND MAPS

Make orbit understandable visually.

Show:
- Current orbit.
- Predicted trajectory.
- Target orbit.
- Apoapsis and periapsis.
- Maneuver location.
- Planned post-burn orbit.
- Encounter markers.
- Closest approach.
- Relevant sphere-of-influence transitions.
- Atmospheric boundaries where useful.

Use consistent reference frames and labels.

The map should support:
- Selecting planets, spacecraft, boosters, and outposts.
- Viewing an object.
- Taking control when allowed.
- Setting a target.
- Planning a transfer.
- Returning to flight.
- Deleting an eligible object with clear consequences.

Do not delete spacecraft accidentally because the player intended to select or view them.

Keep every retained spacecraft operating independently.

Make fleet entries readable:
- Name.
- Location.
- Flight state.
- Fuel.
- Current task.
- Ownership/control status.
- Warnings.

12. RENDEZVOUS, DOCKING, AND TANKER GAMEPLAY

Repeated launches and refueling should be a satisfying operational loop.

Support:
- Launching another rocket while retaining older spacecraft.
- Recovering its booster.
- Selecting the orbital target.
- Matching orbital plane when feasible.
- Phasing.
- Matching velocity.
- Safe proximity operations.
- Docking.
- Fuel transfer.
- Undocking.
- Tanker return.

Provide both automatic and guided-manual approaches.

Docking UI should show:
- Range.
- Relative velocity.
- Closing speed.
- Lateral offset.
- Alignment error.
- Selected docking ports.
- Hatch state.
- Safe approach corridor.
- Capture readiness.

Use relative motion, not absolute orbital velocity, for docking guidance.

The automatic approach should:
- Avoid flying through the target.
- Route around the spacecraft when approaching from the wrong side.
- Reduce speed progressively.
- Stop or retreat if alignment becomes unsafe.
- Use bounded RCS and attitude control.
- Open the correct hatches.
- Capture only within justified position, speed, and alignment limits.

The belly docking mechanism should be visible and understandable.

Magnetic assistance should operate only at short range and should not pull ships together unrealistically from large distances.

Fuel transfer must:
- Conserve mass.
- Respect donor inventory.
- Respect receiver capacity.
- Show direction and rate.
- Allow stopping.
- Preserve return reserves when requested.
- Update vehicle mass.

After undocking:
- Create safe separation.
- Prevent immediate accidental recapture.
- Preserve the cooldown through save/resume.
- Allow the tanker to return independently.

Explain the difference between ideal transfer estimates, guided-flight margins, and landing reserves.

13. INTERPLANETARY TRAVEL AND TIME WARP

Mars travel should feel like a real expedition without requiring months of real waiting.

Support:
- Departure-window planning.
- Departure-burn preview.
- Finite burns.
- Actual coast propagation.
- Course corrections.
- Destination approach.
- Orbit capture.
- Return-window planning.

Show:
- Time until departure.
- Travel duration.
- Estimated maneuver propellant.
- Required reserves.
- Current fuel.
- Additional refueling required.
- Relevant uncertainty or model limitations.

Time warp should:
- Be easy to increase and decrease.
- Stop immediately on player request.
- Slow or stop before important events.
- Respect burns, encounters, proximity operations, atmospheric entry, deployment, and local physical activity.
- Advance every vehicle and surface resource system consistently.
- Preserve stable thermal and resource calculations during long steps.

Provide “warp to next event” where it is safe and implemented.

Do not skip an event merely because the selected warp step is large.

14. ENTRY, HEATING, AND LANDING

Make entry visually dramatic and mechanically meaningful.

Include appropriate:
- Atmospheric deceleration.
- Plasma.
- Heating.
- Temperature-dependent glow.
- Persistent scorch marks.
- Illustrative thermal expansion.
- Aerodynamic attitude.
- Flap or control-surface motion.
- Belly braking.
- Flip maneuver.
- Engine ignition.
- Terminal descent.
- Ground-contact effects.

Do not show plasma at arbitrary low-speed flight conditions.

Preserve thermal wear after landing and across saves.

Landing guidance should consider:
- Surface-relative velocity.
- Atmospheric rotation.
- Actual gravity.
- Available thrust.
- Fuel.
- Lateral displacement.
- Terrain.
- Attitude and angular rate.
- Braking margin.

Do not assume lower gravity automatically makes every part of Mars entry easier. Its thin atmosphere also affects braking.

For automatic site selection:
- Survey reachable terrain.
- Evaluate slope, roughness, clearance, and approach feasibility.
- Reject unsuitable sites.
- Prefer safe sites with useful margin.
- Show what the scanner is evaluating.
- Explain the selected site.
- Replan or abort when conditions change.

Do not pretend that every mountain is landable.

If the scanner uses procedural terrain sampling and a rendered camera rather than image recognition, describe it accurately.

Earth landings must account for land versus ocean. Do not select a visually green local terrain patch over a globally oceanic location.

The final landing must use physical contact and validated touchdown conditions.

15. MARS SURFACE EXPLORATION

The Mars surface should feel worth visiting.

Create:
- Convincing terrain color and scale.
- Interesting ridges, craters, rocks, and distant landmarks.
- Appropriate sky and lighting.
- Day/night progression.
- Dust and subtle environmental motion.
- A sense of distance and isolation.

Prioritize collision reliability and navigability.

Deploy the rover through an animated sequence:
- Hatch unlock.
- Hatch opening.
- Ramp or delivery rail extension.
- Rover assembly where applicable.
- Controlled lowering.
- Wheel contact.
- Release.
- Solar deployment.

Payload deployment must conserve inventory and mass.

Do not regenerate another rover or fuel plant every time a spacecraft lands.

Rover driving should include:
- Suspension.
- Traction.
- Steering.
- Braking.
- Slopes.
- Battery use.
- Solar charging.
- Parking.
- Useful camera controls.

Make driving enjoyable and readable. Avoid constant overturning on tiny terrain features.

Add exploration activities with meaningful outcomes:
- Photograph landmarks.
- Survey terrain.
- Locate useful ice deposits.
- Visit points of interest.
- Collect simple scientific observations.
- Establish navigation markers.
- Improve site knowledge.

Use clear objectives and discoveries rather than repetitive collection chores.

16. SURFACE PROPELLANT PRODUCTION

Support both surface production and orbital tanker refueling.

Surface production should involve:
- A carried deployment kit.
- Finite local resources.
- Solar power.
- Day/night effects.
- Battery storage.
- Production limits.
- Propellant storage.
- Transfer to the spacecraft.

Display:
- Production rate.
- Stored propellant.
- Remaining resource inventory.
- Power availability.
- Battery state.
- Estimated time to the requested amount.
- Whether time warp is currently safe.

Make the process understandable without requiring chemical-engineering knowledge.

Let players choose a target:
- Enough for ascent.
- Enough for ascent plus a reserve.
- Fill available capacity.

Do not instantly refill a spacecraft when a button is clicked unless the fuel already exists in storage.

Keep landed bases and deployed rovers independent when the spacecraft leaves.

17. RETURN TO EARTH

The return should use the same persistent spacecraft and physically earned resources.

Support:
- Ramp retraction.
- Payload and hatch checks.
- Mars launch.
- Real orbit insertion.
- Mars orbital tanker rendezvous where required.
- Fuel transfer.
- Earth departure.
- Cruise.
- Course corrections.
- Earth orbit capture or supported entry strategy.
- Land-overflight planning.
- Entry.
- Final landing.

Make the required logistics clear before the player becomes stranded.

If the planned return needs more fuel, explain practical options rather than simply disabling a button.

Do not quietly refill the spacecraft to make the story continue.

18. MAKE THE GAME FUN BETWEEN BIG EVENTS

Build a gentle progression structure:
- First launch.
- First booster recovery.
- First orbit.
- First manual docking.
- First refueling operation.
- First Mars transfer.
- First Mars landing.
- First rover expedition.
- First locally produced propellant.
- First Mars ascent.
- First complete round trip.

Recognize achievements through:
- Mission records.
- Screenshots or optional replay markers.
- Vehicle history.
- Expedition milestones.
- Clear debriefs.

Avoid excessive popups.

Offer optional challenges:
- Fuel-efficient ascent.
- Accurate landing.
- Manual docking.
- Engine-out recovery.
- Precision rover driving.
- Minimal-assistance return.

Make challenge conditions explicit and reproducible.

Provide training that teaches one skill at a time and uses the same controls and systems as the campaign.

Keep seeded training fixtures clearly separate from persistent campaign progress.

19. FAILURE, RECOVERY, AND PLAYER TRUST

Failures should be understandable and recoverable where practical.

Provide:
- Clear warnings before avoidable mistakes.
- Manual saves and sensible autosaves.
- Validated save loading.
- Recovery from interrupted writes.
- Useful debriefs.
- Optional retry from an appropriate checkpoint.
- A clear distinction between retrying and continuing the persistent world.

For a failed maneuver, explain:
- What happened.
- Which limit was exceeded.
- Whether recovery is possible.
- What the player can try next.

Do not punish the player with silent crashes, lost worlds, unexplained control loss, or hidden resource changes.

Dangerous or destructive actions should clearly describe their consequences.

20. SOUND AND PRESENTATION

Use sound to communicate state:
- Countdown.
- Engine ignition.
- Engine spool and shutdown.
- Atmospheric buffeting.
- Separation.
- RCS firing.
- Hatch motion.
- Docking capture.
- Fuel transfer.
- Landing contact.
- Rover mechanisms.
- UI confirmation and caution.

Keep audio transitions smooth.

Account for viewpoint and environment. Do not apply an identical exterior engine mix to every camera and location.

Music should support the moment:
- Anticipation at the pad.
- Intensity during launch.
- Quiet scale in orbit.
- Isolation during cruise.
- Tension during entry.
- Relief after landing.

Allow independent volume control and avoid repetitive alarm fatigue.

21. PERFORMANCE AND TECHNICAL QUALITY

Set a realistic performance target and measure it on the available hardware.

Use:
- GPU-friendly effects.
- Instancing where appropriate.
- Terrain and object LOD.
- Sensible shadow distances.
- Culling.
- Bounded trajectory sampling.
- Efficient UI updates.
- Controlled viewport rendering.
- Resource cleanup.
- Scalable quality settings.

Avoid per-particle Python-style CPU simulation or equivalent expensive per-object scripting for large effect counts.

Do not run invisible high-resolution cameras continuously without a reason.

Prevent:
- Frame-rate-dependent physics.
- Double integration.
- NaN state.
- Unbounded fuel or energy.
- Physics instability from large world coordinates.
- Save corruption.
- Leaked scene resources.
- Unbounded background work.

Keep comments around complex vector math, reference-frame changes, and control logic.

22. VALIDATION AND PROOF

Validate systems at several levels:
- Focused numerical contracts.
- Guidance and control scenarios.
- Physical landing and collision tests.
- Save/resume tests.
- Native rendered inspection.
- Long integrated campaign tests.

Important scenarios:
- Normal launch.
- Individual engine shutdown.
- Manual cutoff and separation.
- Booster recovery.
- Retained spacecraft across new launches.
- Different orbital phases.
- Inclined rendezvous.
- Safe docking from different approach directions.
- Fuel conservation.
- Undock/save/resume without recapture.
- Earth–Mars transfer.
- Mars landing.
- Rover deployment and driving.
- Finite surface production.
- Powered-ascent save/resume.
- Mars orbital refueling.
- Earth return.
- Thermal persistence.
- Land-site selection.
- Final physical touchdown.

Keep fixture-based tests clearly identified.

A numerical full-tank fixture can validate navigation. It cannot prove that the campaign delivered that fuel.

The final acceptance goal is one continuous saved expedition:
- Launch the actual explorer.
- Supply its fuel through actual launches and transfers.
- Fly that spacecraft to Mars.
- Land it.
- Deploy and use its rover.
- Produce fuel from finite surface resources.
- Launch it again.
- Deliver and use any required Mars orbital tankers.
- Return the same spacecraft to Earth.
- Complete a physical landing.
- Save and reload the completed world successfully.

Do not call the whole journey complete until that chain passes.

23. HOW TO WORK

Prioritize in this order:
1. Preserve and understand the current working game.
2. Resolve demonstrated failures.
3. Finish the continuous playable journey.
4. Make autopilot robust and understandable.
5. Improve manual guidance and interaction.
6. Improve visual and audio presentation.
7. Add optional challenges and progression.
8. Optimize measured bottlenecks.

For each meaningful improvement:
- Implement the actual behavior.
- Connect it to the player-facing game.
- Validate it appropriately.
- Inspect rendered output when visuals changed.
- Save a concise checkpoint.
- Record remaining limitations.

Keep progress reports concise and concrete:
- What changed.
- What passed.
- What failed or remains uncertain.
- What happens next.

Do not claim completion based on code compiling, a screenshot looking attractive, or a scripted demonstration succeeding.

My standard is a game that is beautiful to watch, satisfying to control, easy to understand, rich enough to explore, and dependable enough that I trust its autopilot and persistent world.