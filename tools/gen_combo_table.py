#!/usr/bin/env python3
"""Reference oracle for Aether Space Program flight numbers (ComboTable v2).

Mirrors scripts/rocket_math.gd and scripts/combo_table.gd.  Run with:
    python3 tools/gen_combo_table.py --out docs/reference_combos.json
    python3 tools/gen_combo_table.py --bin /tmp/combo_table_fixed.bin
"""
from __future__ import annotations

import argparse
import hashlib
import itertools
import json
import math
import struct
from pathlib import Path

G0 = 9.80665
RESERVE_FRAC = 0.05
MARGIN = 1.05
BOILOFF = 0.02
MAX_TANKERS = 20
K_GRAV_HOP = 0.70
K_GRAV_ORBIT_BOOSTER = 0.35
K_GRAV_ORBIT_SHIP = 0.25
FRONTAL_CDA = 22.26
SIDE_CDA = 585.0
ORBIT_FACTOR = 1.18
PAYLOAD_DEFAULT = 100000.0
LAUNCH_PAYLOAD_DEFAULT = 0.0
M_REF = 1000000.0
T_BURN_REF = 153.0

WORLD_ORDER = ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]
WORLDS = {
    "mercury": {"g": 3.70, "radius": 2439700.0, "density": 0.0, "rec_twr": 1.25, "drag": 0.0},
    "venus": {"g": 8.87, "radius": 6051800.0, "density": 6.5, "rec_twr": 1.40, "drag": 911.7},
    "earth": {"g": 9.80665, "radius": 6371000.0, "density": 1.225, "rec_twr": 1.20, "drag": 47.0},
    "moon": {"g": 1.62, "radius": 1737400.0, "density": 0.0, "rec_twr": 1.20, "drag": 0.0},
    "mars": {"g": 3.71, "radius": 3389500.0, "density": 0.020, "rec_twr": 1.25, "drag": 1.5},
    "jupiter": {"g": 24.79, "radius": 69911000.0, "density": 0.16, "rec_twr": 1.30, "drag": 140.5},
    "saturn": {"g": 10.44, "radius": 58232000.0, "density": 0.19, "rec_twr": 1.25, "drag": 189.3},
    "uranus": {"g": 8.87, "radius": 25362000.0, "density": 0.42, "rec_twr": 1.25, "drag": 123.3},
    "neptune": {"g": 11.15, "radius": 24622000.0, "density": 0.45, "rec_twr": 1.25, "drag": 89.4},
}

# Locked catalog order = PartCatalog.get_part_ids(category).
BOOSTER_ENGINES = [
    ("raptor_cluster", 18.0e6, 330.0, 12.0e3),
    ("kestrel_light", 9.0e6, 325.0, 6.5e3),
    ("merlin_heavy", 24.0e6, 328.0, 16.0e3),
    ("titan_cluster", 46.0e6, 335.0, 31.0e3),
    ("jupiter_array", 58.0e6, 340.0, 40.0e3),
]
BOOSTER_TANKS = [
    ("scout_400", 400.0e3, 28.0e3),
    ("standard_850", 850.0e3, 60.0e3),
    ("heavy_1300", 1300.0e3, 91.0e3),
    ("orbital_1800", 2100.0e3, 147.0e3),
    ("mega_1800", 1800.0e3, 126.0e3),
]
SHIP_ENGINES = [
    ("vector_3", 13.0e6, 345.0, 8.0e3),
    ("mini_vac", 6.5e6, 365.0, 4.0e3),
    ("vacuum_9", 20.0e6, 380.0, 13.0e3),
    ("titan_ship", 30.0e6, 355.0, 19.0e3),
]
SHIP_TANKS = [
    ("short_150", 150.0e3, 6.0e3),
    ("standard_300", 300.0e3, 12.0e3),
    ("long_600", 600.0e3, 24.0e3),
    ("xl_1000", 1000.0e3, 40.0e3),
]
NOSES = [
    ("starship_nose", 5.0e3),
    ("needle_nose", 3.0e3),
    ("cargo_blunt", 9.0e3),
    ("orbital_cap", 6.0e3),
]
FINS = [
    ("grid_fins", 3.0e3),
    ("delta_fins", 1.8e3),
    ("heavy_fins", 5.2e3),
    ("stub_fins", 1.2e3),
]

PART_INDEX = {
    "booster_engine": {p[0]: i for i, p in enumerate(BOOSTER_ENGINES)},
    "booster_tank": {p[0]: i for i, p in enumerate(BOOSTER_TANKS)},
    "ship_engine": {p[0]: i for i, p in enumerate(SHIP_ENGINES)},
    "ship_tank": {p[0]: i for i, p in enumerate(SHIP_TANKS)},
    "nose": {p[0]: i for i, p in enumerate(NOSES)},
    "fins": {p[0]: i for i, p in enumerate(FINS)},
}

PRESETS = [
    ("Coastal Standard", "raptor_cluster", "standard_850", "vector_3", "standard_300", "starship_nose", "grid_fins"),
    ("Lunar Scout", "kestrel_light", "scout_400", "vacuum_9", "short_150", "needle_nose", "delta_fins"),
    ("Interplanetary Heavy", "titan_cluster", "orbital_1800", "vacuum_9", "standard_300", "cargo_blunt", "heavy_fins"),
    ("Cargo Hauler", "titan_cluster", "heavy_1300", "titan_ship", "xl_1000", "cargo_blunt", "heavy_fins"),
    ("Titan Ultra", "jupiter_array", "heavy_1300", "titan_ship", "standard_300", "needle_nose", "delta_fins"),
    ("Lightest", "kestrel_light", "scout_400", "mini_vac", "short_150", "needle_nose", "stub_fins"),
    ("Heaviest", "jupiter_array", "orbital_1800", "titan_ship", "xl_1000", "cargo_blunt", "heavy_fins"),
    ("Orbit Runner", "titan_cluster", "orbital_1800", "vacuum_9", "long_600", "needle_nose", "delta_fins"),
    ("Tanker XL", "raptor_cluster", "standard_850", "vacuum_9", "xl_1000", "needle_nose", "stub_fins"),
]

DEST_BUDGETS = {
    "moon": (3200.0, 4100.0, 5400.0),
    "venus": (3500.0, 6200.0, 4500.0),
    "mars": (3600.0, 5700.0, 6500.0),
    "mercury": (5500.0, 10500.0, 9500.0),
    "jupiter": (6300.0, 7900.0, 8300.0),
    "saturn": (7300.0, 9000.0, 9800.0),
    "uranus": (8000.0, 9900.0, 10500.0),
    "neptune": (8250.0, 10200.0, 10750.0),
}

HOP_MISSIONS = [
    ("earth_coastal_01", "earth", 65000.0, 30000.0, 900.0),
    ("earth_express", "earth", 110000.0, 68000.0, 1650.0),
    ("earth_heavy_haul", "earth", 70000.0, 34000.0, 1050.0),
    ("moon_touchdown", "moon", 25000.0, 3000.0, 270.0),
    ("moon_high_hop", "moon", 36000.0, 4000.0, 320.0),
    ("mercury_dash", "mercury", 22000.0, 5000.0, 350.0),
    ("venus_descent", "venus", 18000.0, 8000.0, 350.0),
    ("mars_landing", "mars", 20000.0, 5000.0, 350.0),
    ("saturn_rings", "saturn", 22000.0, 10000.0, 500.0),
    ("uranus_ice", "uranus", 22000.0, 10000.0, 460.0),
    ("neptune_deep", "neptune", 24000.0, 10000.0, 560.0),
    ("jupiter_clouds", "jupiter", 8000.0, 6000.0, 350.0),
]


def catalog_text() -> str:
    lines = []
    for name, rows in [
        ("booster_engine", BOOSTER_ENGINES),
        ("booster_tank", BOOSTER_TANKS),
        ("ship_engine", SHIP_ENGINES),
        ("ship_tank", SHIP_TANKS),
        ("nose", NOSES),
        ("fins", FINS),
    ]:
        for row in rows:
            vals = [row[0]] + [f"{float(x):.6f}" for x in row[1:]]
            lines.append(name + "|" + "|".join(vals))
    return "\n".join(lines)


def catalog_hash() -> int:
    h = 14695981039346656037 & 0x7FFFFFFFFFFFFFFF
    for b in catalog_text().encode("utf-8"):
        h ^= b
        h = ((h * 1099511628211) & 0x7FFFFFFFFFFFFFFF)
    return h


def part(category: str, pid: str):
    table = {
        "booster_engine": BOOSTER_ENGINES,
        "booster_tank": BOOSTER_TANKS,
        "ship_engine": SHIP_ENGINES,
        "ship_tank": SHIP_TANKS,
        "nose": NOSES,
        "fins": FINS,
    }[category]
    for row in table:
        if row[0] == pid:
            return row
    return None


def combo_from_ids(ids):
    be = part("booster_engine", ids[0])
    bt = part("booster_tank", ids[1])
    se = part("ship_engine", ids[2])
    st = part("ship_tank", ids[3])
    nose = part("nose", ids[4])
    fins = part("fins", ids[5])
    if None in (be, bt, se, st, nose, fins):
        return None
    return {
        "ids": list(ids),
        "m_db": bt[2] + be[3],
        "m_pb": bt[1],
        "m_ds": st[2] + se[3] + nose[1] + fins[1],
        "m_ps": st[1],
        "Tb": be[1],
        "Ib": be[2],
        "Ts": se[1],
        "Is": se[2],
    }


def combo_from_index(index: int):
    i = index
    i_fins = i % 4; i //= 4
    i_nose = i % 4; i //= 4
    i_st = i % 4; i //= 4
    i_se = i % 4; i //= 4
    i_bt = i % 5; i //= 5
    i_be = i % 5
    return combo_from_ids([
        BOOSTER_ENGINES[i_be][0], BOOSTER_TANKS[i_bt][0], SHIP_ENGINES[i_se][0],
        SHIP_TANKS[i_st][0], NOSES[i_nose][0], FINS[i_fins][0],
    ])


def index_from_ids(ids) -> int:
    return ((((PART_INDEX["booster_engine"][ids[0]] * 5 + PART_INDEX["booster_tank"][ids[1]]) * 4
              + PART_INDEX["ship_engine"][ids[2]]) * 4 + PART_INDEX["ship_tank"][ids[3]]) * 4
            + PART_INDEX["nose"][ids[4]]) * 4 + PART_INDEX["fins"][ids[5]]


def dv1_ideal(c, launch_payload=0.0):
    m0 = c["m_db"] + c["m_pb"] + c["m_ds"] + c["m_ps"] + launch_payload
    m1 = m0 - (1.0 - RESERVE_FRAC) * c["m_pb"]
    return c["Ib"] * G0 * math.log(m0 / m1)


def dv2_ideal(c, payload):
    m0 = c["m_ds"] + c["m_ps"] + payload
    m1 = c["m_ds"] + RESERVE_FRAC * c["m_ps"] + payload
    return c["Is"] * G0 * math.log(m0 / m1)


def burn_time(prop, isp, thrust):
    return (1.0 - RESERVE_FRAC) * prop * isp * G0 / thrust


def drag_loss(c, world, stage, payload, launch_payload=0.0):
    w = WORLDS[world]
    if stage == 1:
        m_wet = c["m_db"] + c["m_pb"] + c["m_ds"] + c["m_ps"] + launch_payload
        tb = burn_time(c["m_pb"], c["Ib"], c["Tb"])
        return w["drag"] * (M_REF / m_wet) * (tb / T_BURN_REF)
    m_wet = c["m_ds"] + c["m_ps"] + payload
    tb = burn_time(c["m_ps"], c["Is"], c["Ts"])
    return 0.5 * w["drag"] * (M_REF / m_wet) * (tb / T_BURN_REF)


def twr_launch(c, world, launch_payload=0.0):
    m_wet = c["m_db"] + c["m_pb"] + c["m_ds"] + c["m_ps"] + launch_payload
    return c["Tb"] / (m_wet * WORLDS[world]["g"])


def twr_ship_sep(c, world, payload):
    return c["Ts"] / ((c["m_ds"] + c["m_ps"] + payload) * WORLDS[world]["g"])


def twr_ship_land(c, world, payload):
    return c["Ts"] / ((c["m_ds"] + payload) * WORLDS[world]["g"])


def hop_avail(c, world, stage, payload):
    w = WORLDS[world]
    if stage == 1:
        return dv1_ideal(c) - w["g"] * burn_time(c["m_pb"], c["Ib"], c["Tb"]) * K_GRAV_HOP - drag_loss(c, world, 1, payload)
    return dv2_ideal(c, payload) - w["g"] * burn_time(c["m_ps"], c["Is"], c["Ts"]) * K_GRAV_HOP - drag_loss(c, world, 2, payload)


def orbit_avail(c, world, stage, payload):
    w = WORLDS[world]
    if stage == 1:
        return dv1_ideal(c) - w["g"] * burn_time(c["m_pb"], c["Ib"], c["Tb"]) * K_GRAV_ORBIT_BOOSTER - drag_loss(c, world, 1, payload)
    return dv2_ideal(c, payload) - w["g"] * burn_time(c["m_ps"], c["Is"], c["Ts"]) * K_GRAV_ORBIT_SHIP - drag_loss(c, world, 2, payload)


def dv_orbit(world):
    w = WORLDS[world]
    return ORBIT_FACTOR * math.sqrt(w["g"] * w["radius"])


def orbit_ok(c, world, payload=0.0, launch_payload=0.0):
    w = WORLDS[world]
    if twr_launch(c, world, launch_payload) < w["rec_twr"]:
        return False
    if twr_ship_sep(c, world, payload) < 1.05:
        return False
    a1 = orbit_avail(c, world, 1, payload)
    a2 = orbit_avail(c, world, 2, payload)
    if a1 <= 0.0 or a2 <= 0.0:
        return False
    return (a1 + a2) >= MARGIN * dv_orbit(world)


def has_atmo(world):
    return WORLDS[world]["density"] > 0.01


def v_terminal(world, mass):
    w = WORLDS[world]
    if w["density"] <= 0.0:
        return 0.0
    return math.sqrt(2.0 * mass * w["g"] / (w["density"] * SIDE_CDA))


def land_dv_ship(world, apogee_m, mass):
    w = WORLDS[world]
    if has_atmo(world):
        return 1.2 * min(math.sqrt(2.0 * w["g"] * apogee_m), v_terminal(world, mass))
    return 1.2 * math.sqrt(2.0 * w["g"] * apogee_m)


def return_dv_booster(world, sep_alt_m):
    w = WORLDS[world]
    return 1.2 * math.sqrt(2.0 * w["g"] * sep_alt_m) * (0.35 if has_atmo(world) else 1.0)


def reserve_dv_booster(c):
    return c["Ib"] * G0 * math.log((c["m_db"] + RESERVE_FRAC * c["m_pb"]) / c["m_db"])


def reserve_dv_ship(c, payload):
    return c["Is"] * G0 * math.log((c["m_ds"] + RESERVE_FRAC * c["m_ps"] + payload) / (c["m_ds"] + payload))


def prop_left_leo(c):
    # Ship reaches LEO with payload 0 during ascent (payload is loaded after refuelling).
    a1 = orbit_avail(c, "earth", 1, 0.0)
    need = MARGIN * dv_orbit("earth") - a1
    m1 = (c["m_ds"] + c["m_ps"]) * math.exp(-need / (c["Is"] * G0))
    return max(0.0, m1 - c["m_ds"])


def tanker_delivered(c):
    prop_left = prop_left_leo(c)
    land = land_dv_ship("earth", 100000.0, c["m_ds"])
    prop_ret = c["m_ds"] * (math.exp(land / (c["Is"] * G0)) - 1.0)
    return max(0.0, (prop_left - RESERVE_FRAC * c["m_ps"] - prop_ret) * (1.0 - BOILOFF))


def tankers_needed_raw(c):
    deficit = max(0.0, c["m_ps"] - prop_left_leo(c))
    if deficit <= 1.0:
        return 0
    delivered = tanker_delivered(c)
    if delivered <= 1.0:
        return 255
    n = math.ceil(deficit / delivered)
    return n


def tankers_needed(c):
    n = tankers_needed_raw(c)
    if n > MAX_TANKERS:
        return 255
    return n


def orbit_ok_payload(c, world, payload):
    """Orbit reach with the payload carried from the pad (max-payload search)."""
    w = WORLDS[world]
    m_wet = c["m_db"] + c["m_pb"] + c["m_ds"] + c["m_ps"] + payload
    if c["Tb"] / (m_wet * w["g"]) < w["rec_twr"]:
        return False
    if twr_ship_sep(c, world, payload) < 1.05:
        return False
    dv1 = c["Ib"] * G0 * math.log(m_wet / (m_wet - (1.0 - RESERVE_FRAC) * c["m_pb"]))
    tb1 = burn_time(c["m_pb"], c["Ib"], c["Tb"])
    drag1 = w["drag"] * (M_REF / m_wet) * (tb1 / T_BURN_REF)
    a1 = dv1 - w["g"] * tb1 * K_GRAV_ORBIT_BOOSTER - drag1
    a2 = orbit_avail(c, world, 2, payload)
    if a1 <= 0.0 or a2 <= 0.0:
        return False
    return (a1 + a2) >= MARGIN * dv_orbit(world)


def max_payload_leo(c):
    # Max payload that can be launched from the pad and delivered to LEO.
    if not orbit_ok_payload(c, "earth", 0.0):
        return 0.0
    lo, hi = 0.0, 200000.0
    for _ in range(60):
        mid = (lo + hi) * 0.5
        if orbit_ok_payload(c, "earth", mid):
            lo = mid
        else:
            hi = mid
    return lo


def deep_space_reachable(c, payload=PAYLOAD_DEFAULT):
    if not orbit_ok(c, "earth", 0.0, 0.0):
        return False
    dv_full = dv2_ideal(c, payload)
    n = tankers_needed(c)
    if n == 255:
        return False
    for dest, (fly, orb, surf) in DEST_BUDGETS.items():
        for budget in (fly, orb, surf):
            if dv_full >= MARGIN * budget and n <= MAX_TANKERS:
                return True
    return False


def world_cap(c, world):
    w = WORLDS[world]
    twr = twr_launch(c, world, 0.0)
    if twr < 1.0:
        return 0
    if twr < w["rec_twr"]:
        return 1
    if twr_ship_land(c, world, PAYLOAD_DEFAULT) < 1.0:
        return 2
    if not orbit_ok(c, world, 0.0, 0.0):
        return 3
    if deep_space_reachable(c, PAYLOAD_DEFAULT):
        return 5
    return 4


def build_row(c):
    floats = [0.0] * 83
    ints = [0] * 19
    floats[0] = c["m_db"]
    floats[1] = c["m_pb"]
    floats[2] = c["m_ds"]
    floats[3] = c["m_ps"]
    floats[4] = c["m_db"] + c["m_pb"] + c["m_ds"] + c["m_ps"] + LAUNCH_PAYLOAD_DEFAULT
    floats[5] = c["Tb"]
    floats[6] = c["Ts"]
    floats[7] = c["Ib"]
    floats[8] = c["Is"]
    floats[9] = dv1_ideal(c)
    floats[10] = dv2_ideal(c, PAYLOAD_DEFAULT)
    floats[11] = dv2_ideal(c, 0.0)
    floats[12] = floats[10]
    floats[13] = floats[11]
    floats[14] = prop_left_leo(c)
    floats[15] = prop_left_leo(c)
    floats[16] = tanker_delivered(c)
    floats[17] = max_payload_leo(c)
    floats[18] = reserve_dv_booster(c)
    floats[19] = reserve_dv_ship(c, PAYLOAD_DEFAULT)
    for i, world in enumerate(WORLD_ORDER):
        floats[20 + i] = twr_launch(c, world, 0.0)
        floats[29 + i] = twr_ship_sep(c, world, PAYLOAD_DEFAULT)
        floats[38 + i] = twr_ship_land(c, world, PAYLOAD_DEFAULT)
        floats[47 + i] = hop_avail(c, world, 1, PAYLOAD_DEFAULT)
        floats[56 + i] = hop_avail(c, world, 2, PAYLOAD_DEFAULT)
        floats[65 + i] = orbit_avail(c, world, 1, 0.0)
        floats[74 + i] = orbit_avail(c, world, 2, 0.0)
    mask = 0
    for i, world in enumerate(WORLD_ORDER):
        if orbit_ok(c, world, 0.0, 0.0):
            mask |= (1 << i)
        ints[1 + i] = world_cap(c, world)
    ints[0] = mask
    for i, dest in enumerate(WORLD_ORDER):
        if dest == "earth":
            n = tankers_needed(c) if orbit_ok(c, "earth", 0.0, 0.0) else 255
        else:
            budget = DEST_BUDGETS[dest][2]
            if not orbit_ok(c, "earth", 0.0, 0.0) or dv2_ideal(c, PAYLOAD_DEFAULT) < MARGIN * budget:
                n = 255
            else:
                n = tankers_needed(c)
        ints[10 + i] = n
    return floats, ints


def mission_defs():
    defs = []
    for mid, world, apogee, sep_alt, sep_speed in HOP_MISSIONS:
        w = WORLDS[world]
        v_sep = sep_speed
        booster_min = math.sqrt(v_sep * v_sep + 2.0 * w["g"] * sep_alt)
        ship_min = max(0.0, math.sqrt(2.0 * w["g"] * apogee) - booster_min)
        defs.append({
            "id": mid,
            "planet_id": world,
            "profile": "hop",
            "twr_min": w["rec_twr"],
            "payload_kg": 0.0,
            "launch_payload_kg": 0.0,
            "dv_budget": 0.0,
            "booster_dv_min": booster_min,
            "ship_dv_min": ship_min,
            "landing_dv_booster": return_dv_booster(world, sep_alt),
            "landing_apogee_m": apogee,
            "landing_dv_ship_ref": land_dv_ship(world, apogee, 28000.0),
        })
    for dest in ["moon", "venus", "mars", "mercury", "jupiter", "saturn", "uranus", "neptune"]:
        fly, orb, surf = DEST_BUDGETS[dest]
        for cls, budget in [("flyby", fly), ("orbit", orb), ("surface", surf)]:
            defs.append({
                "id": f"{dest}_{cls}",
                "planet_id": "earth",
                "profile": "deep_space",
                "twr_min": WORLDS["earth"]["rec_twr"],
                "payload_kg": PAYLOAD_DEFAULT,
                "launch_payload_kg": 0.0,
                "dv_budget": budget,
                "destination": dest,
                "mission_class": cls,
            })
    defs.append({
        "id": "leo_earth",
        "planet_id": "earth",
        "profile": "orbit",
        "twr_min": WORLDS["earth"]["rec_twr"],
        "payload_kg": 0.0,
        "launch_payload_kg": 0.0,
        "dv_budget": dv_orbit("earth"),
    })
    return defs


def evaluate_mission(c, mdef):
    if c is None:
        return 1
    world = mdef["planet_id"]
    w = WORLDS[world]
    payload = float(mdef.get("payload_kg", PAYLOAD_DEFAULT))
    launch_payload = float(mdef.get("launch_payload_kg", LAUNCH_PAYLOAD_DEFAULT))
    twr_min = float(mdef.get("twr_min", w["rec_twr"]))
    if twr_launch(c, world, launch_payload) < 1.0:
        return 2
    if twr_launch(c, world, launch_payload) < twr_min:
        return 3
    if twr_ship_land(c, world, payload) < 1.0:
        return 4
    profile = mdef["profile"]
    if profile == "hop":
        if "booster_dv_min" in mdef and hop_avail(c, world, 1, payload) < MARGIN * float(mdef["booster_dv_min"]):
            return 5
        if "ship_dv_min" in mdef and hop_avail(c, world, 2, payload) < MARGIN * float(mdef["ship_dv_min"]):
            return 6
        if "landing_dv_booster" in mdef and reserve_dv_booster(c) < MARGIN * float(mdef["landing_dv_booster"]):
            return 7
        if "landing_dv_ship" in mdef:
            land_ship = float(mdef["landing_dv_ship"])
        elif "landing_apogee_m" in mdef:
            land_ship = land_dv_ship(world, float(mdef["landing_apogee_m"]), c["m_ds"] + payload)
        else:
            land_ship = 0.0
        if land_ship > 0.0 and reserve_dv_ship(c, payload) < MARGIN * land_ship:
            return 8
        return 0
    if profile == "orbit":
        avail = orbit_avail(c, world, 1, payload) + orbit_avail(c, world, 2, payload)
        if avail < MARGIN * float(mdef.get("dv_budget", dv_orbit(world))):
            return 10
        return 0
    # deep_space
    if not orbit_ok(c, world, 0.0, launch_payload):
        return 9
    dv_full = dv2_ideal(c, payload)
    if dv_full < MARGIN * float(mdef["dv_budget"]):
        return 10
    if world == "earth":
        if not orbit_ok(c, "earth", 0.0, 0.0):
            return 11
        n = tankers_needed(c)
        if n == 255 or tanker_delivered(c) <= 1.0:
            return 11
    return 0


def build_all():
    rows = []
    for idx in range(6400):
        c = combo_from_index(idx)
        floats, ints = build_row(c)
        rows.append((floats, ints))
    return rows


def write_bin(path: Path, rows):
    with open(path, "wb") as f:
        f.write(b"AETH")
        f.write(struct.pack("<HHQH", 2, 6400, catalog_hash(), len(WORLD_ORDER)))
        for w in WORLD_ORDER:
            b = w.encode("utf-8")
            f.write(struct.pack("<H", len(b)))
            f.write(b)
        for floats, _ in rows:
            f.write(struct.pack("<83f", *floats))
        for _, ints in rows:
            f.write(struct.pack("<19i", *ints))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="")
    ap.add_argument("--bin", default="")
    args = ap.parse_args()
    rows = build_all()
    if args.bin:
        write_bin(Path(args.bin), rows)
        print("wrote", args.bin, "bytes", Path(args.bin).stat().st_size)
    if args.out:
        defs = mission_defs()
        presets = {}
        for name, be, bt, se, st, nose, fins in PRESETS:
            c = combo_from_ids([be, bt, se, st, nose, fins])
            idx = index_from_ids(c["ids"])
            floats, ints = rows[idx]
            presets[name] = {
                "index": idx,
                "ids": c["ids"],
                "floats": floats,
                "ints": ints,
                "caps": ints[1:10],
                "tankers_world": ints[10:19],
                "twr": {
                    "launch_earth": twr_launch(c, "earth"),
                    "launch_moon": twr_launch(c, "moon"),
                    "launch_jupiter": twr_launch(c, "jupiter"),
                    "ship_100t_earth": twr_ship_sep(c, "earth", PAYLOAD_DEFAULT),
                    "ship_100t_jupiter": twr_ship_sep(c, "jupiter", PAYLOAD_DEFAULT),
                    "ship_0kg_earth": twr_ship_sep(c, "earth", 0.0),
                    "land_100t_earth": twr_ship_land(c, "earth", PAYLOAD_DEFAULT),
                },
                "capability": {
                    "earth_orbit": orbit_ok(c, "earth", 0.0, 0.0),
                    "earth_cap": world_cap(c, "earth"),
                    "deep_space": deep_space_reachable(c, PAYLOAD_DEFAULT),
                    "tankers": tankers_needed_raw(c),
                    "tankers_capped": tankers_needed(c),
                    "prop_left_leo_crewed": prop_left_leo(c),
                    "tanker_delivered": tanker_delivered(c),
                    "max_payload_leo": max_payload_leo(c),
                },
                "mission_codes": {m["id"]: evaluate_mission(c, m) for m in defs},
            }
        out = {
            "spec": "combo-spec v2.0",
            "catalog_hash": catalog_hash(),
            "world_order": WORLD_ORDER,
            "mission_defs": defs,
            "presets": presets,
        }
        Path(args.out).write_text(json.dumps(out, indent=2))
        print("wrote", args.out)


if __name__ == "__main__":
    main()
