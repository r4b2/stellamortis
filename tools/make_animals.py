"""Builds the game's animal bodies with Blender (M76 task 1).

    python tools/make_animals.py [ID ...] [--check] [--out-dir=PATH]

Runs `blender --background --python` on itself (like tools/make_bodies.py). For each kind in SPECS it
builds one faceted body from tubes, rigs it with one shared quadruped skeleton (root, hips, spine,
neck, head, two ears, a two bone tail and three bones per leg), skins it rigidly with a blended ring
at every joint, writes vertex colors as role indices (see ROLES; `AnimalModel` resolves them to the
realm's palette at load), makes the clips Idle, Walk, Run and Graze by script and exports glTF to
game/assets/animals/<id>.glb. The outputs are committed; this script is the source. No third-party
model or clip is involved. With --check nothing is written: the animals are built and the rules of
check() must hold (weights, triangle budget, feet on the ground, four looping clips).

Facing: the animal looks along -Y in Blender (glTF +Z, like the bodies), feet at z = 0, the origin
under the middle of the body. Clips stay in place (no root motion); the sim moves the actor.
Clip names end in _Loop, which Godot's importer turns into a loop and strips.
"""

import json
import math
import os
import random
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_bodies import BLENDER_EXE, BLENDER_VERSION  # noqa: E402,F401  (pinned there)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "game", "assets", "animals")

# Vertex color role indices (red channel = index / 255), resolved to palette roles by AnimalModel
# per kind: coat, belly (throat, underside), dark (hooves, nose), horn (antlers, horns, tusks),
# eye, mark (patches: rump, tail, beard).
ROLES = ["coat", "belly", "dark", "horn", "eye", "mark"]

FPS = 30
CLIPS = ["Idle", "Walk", "Run", "Graze"]
UNWEIGHTED = ("root",)

# docs/STYLE.md section 5: triangles of one animal, full level (budgets.tres "animal").
BUDGET = 1000
# The grazing head reaches this near the ground (m); the feet sink at most GRAZE_SINK.
GRAZE_REACH = 0.12
GRAZE_SINK = 0.04

# Kinds. Lengths in meters, angles in degrees. Forward is +f, up +z, left +x (the animal's left).
#  realm: palette; L: pelvis to shoulder; zb: spine height; rise: chest above the rump;
#  bh, bw: half height and width of the ribs; leg: (radius at the top of a front leg, of a hind
#  leg, hind zigzag); neck: (length, angle up, base radius, top radius); head: (length, angle,
#  half height and width at the skull, half height and width at the nose); ears: (length, width,
#  out, back) or None; tail: (length, radius, up); gait: (walk seconds, walk swing, run seconds,
#  run swing, lift); graze: (spine pitch down, the neck's angle from horizontal, fore knee fold), the head is solved to put the nose on the ground (hare: no pitch or fold); extras: antler, horns, tusks, ridge, beard, rump,
#  socks (the lower legs get the belly role), hop (hare: bounds at every speed).
SPECS = {
    "deer": dict(
        realm="barrowlands", L=0.95, zb=0.98, rise=0.04, bh=0.22, bw=0.13, leg=(0.048, 0.058, 1.0),
        neck=(0.50, 48, 0.085, 0.055), head=(0.30, -28, 0.05, 0.045, 0.028, 0.026),
        ears=(0.15, 0.06, 55, 10), tail=(0.12, 0.03, 35), gait=(1.3, 22, 0.6, 38, 38), graze=(24, -75, 50),
        antler="deer", rump=True,
    ),
    "hare": dict(
        realm="barrowlands", L=0.24, zb=0.2, rise=0.0, bh=0.075, bw=0.052, leg=(0.024, 0.034, 2.2),
        neck=(0.07, 25, 0.04, 0.034), head=(0.11, -18, 0.04, 0.034, 0.02, 0.016),
        ears=(0.18, 0.045, 14, 6), tail=(0.05, 0.026, 40), gait=(0.9, 26, 0.5, 46, 50), graze=(0, -30, 0),
        hop=True, rump=True,
    ),
    "boar": dict(
        realm="barrowlands", L=0.72, zb=0.58, rise=0.07, bh=0.24, bw=0.19, leg=(0.05, 0.058, 0.6),
        neck=(0.20, 6, 0.17, 0.15), head=(0.42, -22, 0.13, 0.1, 0.055, 0.05),
        ears=(0.1, 0.055, 25, 35), tail=(0.2, 0.014, 20), gait=(1.0, 24, 0.5, 40, 34), graze=(14, -60, 40),
        tusks=True, ridge=True,
    ),
    "elk": dict(
        realm="myrkfen", L=1.4, zb=1.55, rise=0.1, bh=0.4, bw=0.25, leg=(0.08, 0.095, 0.9),
        neck=(0.66, 32, 0.19, 0.13), head=(0.56, -32, 0.115, 0.09, 0.08, 0.07),
        ears=(0.22, 0.08, 60, 6), tail=(0.1, 0.04, 20), gait=(1.6, 20, 0.75, 34, 40), graze=(36, -80, 68),
        antler="elk", socks=True,
    ),
    "ash_goat": dict(
        realm="jarnfell", L=0.8, zb=0.8, rise=0.03, bh=0.2, bw=0.13, leg=(0.042, 0.05, 0.8),
        neck=(0.34, 40, 0.07, 0.055), head=(0.25, -20, 0.052, 0.046, 0.03, 0.028),
        ears=(0.11, 0.05, 80, 0), tail=(0.07, 0.025, 50), gait=(1.1, 22, 0.55, 40, 40), graze=(25, -72, 48),
        horns=True, beard=True, socks=True,
    ),
}  # fmt: skip


def main_blender(argv: list[str]) -> None:
    import bpy

    opts = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in argv)
    ids = [a for a in argv if not a.startswith("-")] or list(SPECS)
    out_dir = opts.get("out-dir", OUT_DIR)
    check_only = "check" in opts
    problems: list[str] = []
    report = {}
    for kind in ids:
        stats = build(bpy, kind, SPECS[kind], None if check_only else out_dir)
        report[kind] = stats
        problems += check(kind, stats)
    print("ANIMALS", json.dumps(report))
    for problem in problems:
        print("PROBLEM", problem)
    if problems:
        sys.exit(1)


def check(kind: str, stats: dict) -> list[str]:
    found = []
    for bone in stats["unweighted_bones"]:
        found.append(f"{kind}: bone {bone} has no weights")
    if stats["max_influences"] > 4:
        found.append(f"{kind}: a vertex has {stats['max_influences']} influences")
    if stats["bad_weight_sums"]:
        found.append(f"{kind}: {stats['bad_weight_sums']} vertices whose weights do not sum to 1")
    if stats["triangles"] > BUDGET:
        found.append(f"{kind}: {stats['triangles']} triangles over the budget {BUDGET}")
    if abs(stats["min_z"]) > 0.02:
        found.append(f"{kind}: the lowest point is at z={stats['min_z']:.3f}, not on the ground")
    if stats["graze_head_z"] > GRAZE_REACH:
        found.append(f"{kind}: the grazing head is {stats['graze_head_z']:.2f} m up, over {GRAZE_REACH}")
    if stats["graze_min_z"] < -GRAZE_SINK:
        found.append(f"{kind}: grazing sinks the feet {-stats['graze_min_z']:.2f} m into the ground")
    if sorted(stats["clips"]) != sorted(CLIPS):
        found.append(f"{kind}: clips {sorted(stats['clips'])}, expected {sorted(CLIPS)}")
    for name, frames in stats["clips"].items():
        if frames < 10:
            found.append(f"{kind}: clip {name} has {frames} frames")
    return found


def build(bpy, kind: str, spec: dict, out_dir: str | None) -> dict:
    from mathutils import Matrix, Vector

    rng = random.Random(kind)
    L, zb, rise, bh, bw = spec["L"], spec["zb"], spec["rise"], spec["bh"], spec["bw"]

    def P(f: float, x: float, z: float) -> Vector:
        return Vector((x, -f, z))

    def rad(deg: float) -> float:
        return math.radians(deg)

    def lerp(a: float, b: float, t: float) -> float:
        return a + (b - a) * t

    # ---- skeleton: positions first (the weights need them), then the armature ---------------
    bones: dict[str, tuple[Vector, Vector, str | None]] = {}
    shoulder_z = zb + rise
    spine_tip = P(L / 2 + 0.02, 0, shoulder_z + bh * 0.3)
    bones["root"] = (P(0, 0, 0.0), P(0, 0, 0.05), None)
    bones["hips"] = (P(-L / 2, 0, zb), P(0, 0, zb + rise * 0.4), "root")
    bones["spine"] = (P(0, 0, zb + rise * 0.4), spine_tip, "hips")
    n_len, n_ang, n_r0, n_r1 = spec["neck"]
    neck_dir = (math.cos(rad(n_ang)), math.sin(rad(n_ang)))  # (f, z)
    n0 = (L / 2 + 0.02, shoulder_z + bh * 0.3)
    n1 = (n0[0] + neck_dir[0] * n_len, n0[1] + neck_dir[1] * n_len)
    h_len, h_ang, h_rh, h_rw, h_nh, h_nw = spec["head"]
    head_dir = (math.cos(rad(h_ang)), math.sin(rad(h_ang)))
    nose = (n1[0] + head_dir[0] * h_len, n1[1] + head_dir[1] * h_len)
    bones["neck"] = (P(n0[0], 0, n0[1]), P(n1[0], 0, n1[1]), "spine")
    bones["head"] = (P(n1[0], 0, n1[1]), P(nose[0], 0, nose[1]), "neck")

    def on_head(frac: float, side: float = 0.0, up: float = 0.0) -> Vector:
        """A point along the head: frac of its length, `up` along its perpendicular."""
        f = n1[0] + head_dir[0] * h_len * frac - head_dir[1] * up
        z = n1[1] + head_dir[1] * h_len * frac + head_dir[0] * up
        return P(f, side, z)

    if spec.get("ears"):
        e_len = spec["ears"][0]
        for s, name in ((1, "ear.L"), (-1, "ear.R")):
            base = on_head(0.14, s * h_rw * 0.7, h_rh * 0.85)
            e_out, e_back = rad(spec["ears"][2]), rad(spec["ears"][3])
            tip = base + Vector((s * math.sin(e_out) * e_len, math.sin(e_back) * e_len,
                                 math.cos(e_out) * e_len))  # fmt: skip
            bones[name] = (base, tip, "head")
    t_len, t_r, t_up = spec["tail"]
    t0 = P(-L / 2 - 0.1, 0, zb + bh * 0.2)
    t_dir = P(-math.cos(rad(t_up)), 0, math.sin(rad(t_up))) - P(0, 0, 0)
    t1 = t0 + t_dir * (t_len * 0.5)
    t2 = t0 + t_dir * t_len
    bones["tail.1"] = (t0, t1, "hips")
    bones["tail.2"] = (t1, t2, "tail.1")

    r_front, r_hind, zig = spec["leg"]
    leg_points: dict[str, list[Vector]] = {}
    for s, side in ((1, "L"), (-1, "R")):
        hs = P(L / 2 - 0.04, s * bw * 0.75, shoulder_z - bh * 0.5)
        h = hs.z
        down = [0.0, 0.32, 0.64, 1.0]
        fwd = [0.0, -0.03, 0.025, 0.012]
        pts = [Vector((hs.x, hs.y - fwd[i] * h, hs.z - down[i] * h)) for i in range(4)]
        leg_points[f"fore.{side}"] = pts
        for i, part in enumerate(("upper", "lower", "foot")):
            bones[f"fore_{part}.{side}"] = (pts[i], pts[i + 1], "spine" if i == 0 else f"fore_{ ['upper','lower','foot'][i-1]}.{side}")  # fmt: skip
        hh = P(-L / 2 + 0.03, s * bw * 0.8, zb - bh * 0.4)
        h = hh.z
        down = [0.0, 0.30, 0.62, 1.0]
        fwd = [0.0, 0.10 * zig, -0.07 * zig, 0.0]
        pts = [Vector((hh.x, hh.y - fwd[i] * h, hh.z - down[i] * h)) for i in range(4)]
        leg_points[f"hind.{side}"] = pts
        for i, part in enumerate(("upper", "lower", "foot")):
            bones[f"hind_{part}.{side}"] = (pts[i], pts[i + 1], "hips" if i == 0 else f"hind_{ ['upper','lower','foot'][i-1]}.{side}")  # fmt: skip

    def chain_points(names: list[str]) -> list[Vector]:
        return [bones[names[0]][0]] + [bones[n][1] for n in names]

    def smooth(x: float) -> float:
        x = max(0.0, min(1.0, x))
        return x * x * (3 - 2 * x)

    def chain_weights(names: list[str], blend: float, p: Vector) -> dict[str, float]:
        """Rigid weights along a bone chain with a blended ring of half width `blend` at each
        joint."""
        points = chain_points(names)
        best = (1e9, 0.0)
        arc = 0.0
        arcs = [0.0]
        for i in range(len(names)):
            a, b = points[i], points[i + 1]
            ab = b - a
            ln = ab.length
            t = max(0.0, min(1.0, (p - a).dot(ab) / (ln * ln)))
            d = (p - (a + ab * t)).length
            if d < best[0]:
                best = (d, arc + t * ln)
            arc += ln
            arcs.append(arc)
        s = best[1]
        seg = 0
        for i in range(len(names)):
            if s >= arcs[i]:
                seg = i
        weights = {names[seg]: 1.0}
        for j in range(1, len(names)):
            if abs(s - arcs[j]) < blend:
                t = smooth((s - (arcs[j] - blend)) / (2 * blend))
                weights = {names[j - 1]: 1 - t, names[j]: t}
        return weights

    # ---- geometry ---------------------------------------------------------------------------
    verts: list[Vector] = []
    faces: list[tuple[int, ...]] = []
    face_role: list[int] = []
    vert_weights: list[dict[str, float]] = []
    X = Vector((1, 0, 0))
    Y = Vector((0, 1, 0))

    def tube(path, rings, chain, sides=6, up=X, jitter=0.0, belly=False, blend=0.05):
        """A faceted tube along a polyline. rings: (arc fraction 0..1, half width along `up`
        crossed with the axis, half height, role of the band above it). Ends are capped."""
        total = sum((path[i + 1] - path[i]).length for i in range(len(path) - 1))
        ring_ids = []
        centers = []
        for frac, a, b, _role in rings:
            target = frac * total
            acc = 0.0
            center = path[-1]
            axis = (path[-1] - path[-2]).normalized()
            for i in range(len(path) - 1):
                ln = (path[i + 1] - path[i]).length
                if target <= acc + ln or i == len(path) - 2:
                    center = path[i] + (path[i + 1] - path[i]) * ((target - acc) / ln)
                    axis = (path[i + 1] - path[i]).normalized()
                    break
                acc += ln
            u = (up - axis * up.dot(axis)).normalized()
            v = axis.cross(u).normalized()
            ids = []
            for k in range(sides):
                ang = 2 * math.pi * (k + 0.5) / sides
                wob = 1.0 + rng.uniform(-jitter, jitter)
                point = center + u * (math.cos(ang) * a * wob) + v * (math.sin(ang) * b * wob)
                verts.append(point)
                vert_weights.append(chain_weights(chain, blend, point))
                ids.append(len(verts) - 1)
            ring_ids.append(ids)
            centers.append(center)
        for r in range(len(rings) - 1):
            for k in range(sides):
                k2 = (k + 1) % sides
                quad = (ring_ids[r][k], ring_ids[r][k2], ring_ids[r + 1][k2], ring_ids[r + 1][k])
                role = rings[r][3]
                if belly and role == "coat":
                    mid = sum((verts[i] for i in quad), Vector()) / 4
                    if mid.z < centers[r].z - 0.35 * rings[r][2]:
                        role = "belly"
                faces.append(quad)
                face_role.append(ROLES.index(role))
        for r, flip in ((0, True), (len(rings) - 1, False)):
            verts.append(centers[r])
            vert_weights.append(chain_weights(chain, blend, centers[r]))
            c = len(verts) - 1
            for k in range(sides):
                k2 = (k + 1) % sides
                a_id, b_id = ring_ids[r][k], ring_ids[r][k2]
                faces.append((c, b_id, a_id) if flip else (c, a_id, b_id))
                face_role.append(ROLES.index(rings[r][3]))

    # body: rump to chest, ribs widest toward the chest
    rump = "mark" if spec.get("rump") else "coat"
    body_path = [P(-L / 2 - 0.1, 0, zb), P(0, 0, zb + rise * 0.4), P(L / 2 + 0.08, 0, zb + rise)]
    tube(body_path,
         [(0.00, bw * 0.55, bh * 0.65, rump), (0.12, bw * 0.95, bh * 0.95, "coat"),
          (0.30, bw * 1.0, bh * 1.0, "coat"), (0.55, bw * 0.95, bh * 0.98, "coat"),
          (0.80, bw * 1.0, bh * 1.05, "coat"), (1.00, bw * 0.62, bh * 0.72, "coat")],
         ["hips", "spine"], sides=8, jitter=0.05, belly=True, blend=0.1)  # fmt: skip

    # neck: starts inside the chest so it joins the body, ends inside the head
    neck_start = P(n0[0] - neck_dir[0] * 0.07, 0, n0[1] - neck_dir[1] * 0.07)
    tube([neck_start, P(n1[0], 0, n1[1])],
         [(0.0, n_r0 * 1.1, n_r0 * 1.15, "coat"), (0.4, lerp(n_r0, n_r1, 0.4), lerp(n_r0, n_r1, 0.4) * 1.1, "coat"),
          (1.0, n_r1, n_r1 * 1.05, "coat")],
         ["spine", "neck", "head"], sides=6, jitter=0.05, belly=True, blend=0.06)  # fmt: skip

    # head: skull, brow, snout, dark nose
    head_start = on_head(-0.1)
    tube([head_start, on_head(1.0)],
         [(0.0, h_rw * 0.85, h_rh * 0.9, "coat"), (0.18, h_rw, h_rh, "coat"),
          (0.55, lerp(h_rw, h_nw, 0.6), lerp(h_rh, h_nh, 0.6), "coat"),
          (0.88, h_nw, h_nh, "coat"), (1.0, h_nw * 0.9, h_nh * 0.9, "dark")],
         ["neck", "head"], sides=6, jitter=0.04, belly=True, blend=0.04)  # fmt: skip
    for s in (-1, 1):  # eyes: dark insets
        eye = on_head(0.34, s * h_rw * 0.98, h_rh * 0.35)
        out = eye + Vector((s * 0.012, 0, 0))
        tube([eye, out], [(0, 0.011, 0.011, "eye"), (1, 0.009, 0.009, "eye")], ["head"], sides=4)

    # ears: flat plates on the head bone
    if spec.get("ears"):
        e_len, e_w, _out, _back = spec["ears"]
        for s, name in ((1, "ear.L"), (-1, "ear.R")):
            base, tip, _p = bones[name]
            mid_role = "coat"
            tube([base, tip],
                 [(0.0, e_w * 0.6, 0.012, mid_role), (0.5, e_w, 0.013, mid_role), (1.0, e_w * 0.25, 0.01, mid_role)],
                 [name], sides=4, up=Y)  # fmt: skip

    # tail
    tail_role = "mark" if spec.get("rump") else "coat"
    tube([t0, t2],
         [(0.0, t_r * 1.3, t_r * 1.3, "coat"), (0.5, t_r * 1.1, t_r * 1.1, tail_role), (1.0, t_r * 0.7, t_r * 0.7, tail_role)],
         ["tail.1", "tail.2"], sides=5, blend=0.03)  # fmt: skip

    # legs: one tube per leg along its joints, thin at the cannon, a dark hoof
    for side, s in (("L", 1), ("R", -1)):
        for kind_leg, radius in (("fore", r_front), ("hind", r_hind)):
            names = [f"{kind_leg}_upper.{side}", f"{kind_leg}_lower.{side}", f"{kind_leg}_foot.{side}"]
            pts = leg_points[f"{kind_leg}.{side}"]
            sock = "belly" if spec.get("socks") else "coat"
            tube(pts,
                 [(0.00, radius * 1.15, radius * 1.1, "coat"), (0.12, radius * 1.1, radius * 1.05, "coat"),
                  (0.31, radius * 0.72, radius * 0.72, "coat"), (0.48, radius * 0.58, radius * 0.6, sock),
                  (0.64, radius * 0.66, radius * 0.7, sock), (0.84, radius * 0.45, radius * 0.45, sock),
                  (0.89, radius * 0.55, radius * 0.7, "dark"), (1.00, radius * 0.5, radius * 0.7, "dark")],
                 names, sides=6, blend=0.05)  # fmt: skip

    # extras on the head bone
    def antler_beam(base: Vector, offsets: list[tuple[float, float, float]], r0: float, r1: float, s: float):
        pts = [base]
        for f, x, z in offsets:
            pts.append(pts[-1] + Vector((x * s, -f, z)))
        rings = [(i / (len(pts) - 1), lerp(r0, r1, i / (len(pts) - 1)), lerp(r0, r1, i / (len(pts) - 1)), "horn")
                 for i in range(len(pts))]  # fmt: skip
        tube(pts, rings, ["head"], sides=4, up=Y)
        return pts

    antler = spec.get("antler")
    if antler:
        for s in (1, -1):
            base = on_head(0.1, s * h_rw * 0.55, h_rh * 0.9)
            if antler == "deer":
                beam = antler_beam(base, [(-0.03, 0.05, 0.2), (-0.03, 0.04, 0.2), (0.03, 0.05, 0.12)], 0.022, 0.012, s)
                antler_beam(beam[1], [(0.1, 0.01, 0.09)], 0.016, 0.008, s)
                antler_beam(beam[2], [(0.1, 0.02, 0.1)], 0.015, 0.008, s)
                antler_beam(beam[3], [(-0.07, 0.03, 0.09)], 0.013, 0.008, s)
            else:  # elk: a broad flat palm on a short beam, tines along its front edge
                beam = antler_beam(base, [(-0.02, 0.18, 0.1), (-0.04, 0.22, 0.04)], 0.035, 0.03, s)
                palm_start, palm_end = beam[2], beam[2] + Vector((s * 0.2, -0.0, 0.03))
                tube([palm_start, palm_end],
                     [(0.0, 0.1, 0.018, "horn"), (0.5, 0.17, 0.02, "horn"), (1.0, 0.13, 0.016, "horn")],
                     ["head"], sides=4, up=Y)  # fmt: skip
                for i in range(3):
                    at = palm_start + (palm_end - palm_start) * (i / 2.0) + Vector((0, 0.12, 0))
                    tube([at, at + Vector((s * 0.02, 0.16, 0.05))],
                         [(0, 0.02, 0.02, "horn"), (1, 0.012, 0.012, "horn")], ["head"], sides=4, up=Y)
    if spec.get("horns"):
        for s in (1, -1):
            base = on_head(0.1, s * h_rw * 0.5, h_rh * 0.9)
            pts = [base + Vector((s * 0.005, 0, 0)), base + Vector((s * 0.03, 0.04, 0.18)),
                   base + Vector((s * 0.05, 0.14, 0.3)), base + Vector((s * 0.05, 0.27, 0.32)),
                   base + Vector((s * 0.04, 0.34, 0.26))]  # fmt: skip
            tube(pts, [(i / 4, 0.03 * (1 - i / 4) + 0.012, 0.024 * (1 - i / 4) + 0.012, "horn") for i in range(5)],
                 ["head"], sides=5, up=Y)  # fmt: skip
    if spec.get("tusks"):
        for s in (1, -1):
            base = on_head(0.86, s * h_nw * 0.8, -h_nh * 0.2)
            tube([base, base + Vector((s * 0.035, 0.0, 0.1))],
                 [(0, 0.016, 0.016, "horn"), (1, 0.006, 0.006, "horn")], ["head"], sides=4, up=Y)
    if spec.get("beard"):
        base = on_head(0.9, 0, -h_nh * 0.8)
        tube([base, base + Vector((0, 0.01, -0.13))],
             [(0, 0.022, 0.018, "mark"), (1, 0.008, 0.008, "mark")], ["head"], sides=4)
    if spec.get("ridge"):  # bristles along the back
        pts = [P(L / 2 + 0.05, 0, shoulder_z + bh * 0.95), P(-L / 2 + 0.05, 0, zb + bh * 0.9)]
        tube(pts, [(0, 0.03, 0.07, "dark"), (0.35, 0.026, 0.09, "dark"), (0.7, 0.022, 0.07, "dark"), (1, 0.015, 0.04, "dark")],
             ["hips", "spine"], sides=4, blend=0.1)  # fmt: skip

    # ---- armature, mesh, weights ------------------------------------------------------------
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head_pos, tail_pos, parent) in bones.items():
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail = head_pos, tail_pos
        if parent:
            eb.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh = bpy.data.meshes.new(kind)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    obj = bpy.data.objects.new(kind, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = False
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for poly, index in zip(mesh.polygons, face_role):
        for loop in poly.loop_indices:
            layer.data[loop].color = (index / 255.0, 0.0, 0.0, 1.0)
    mesh.color_attributes.active_color = layer
    mesh.update()
    obj.parent = rig
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig
    groups = {}
    for index, weights in enumerate(vert_weights):
        for bone, weight in weights.items():
            if weight <= 0.001:
                continue
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([index], weight, "REPLACE")

    # ---- clips ------------------------------------------------------------------------------
    rest = {b.name: b.matrix_local.to_3x3() for b in rig.data.bones}
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"

    def basis(bone: str, rx: float, rz: float) -> Matrix:
        """The pose basis that turns `bone` by rx about the world X axis (positive: down and
        back) and rz about world Z, whatever the bone's own roll."""
        world = Matrix.Rotation(rad(rz), 3, "Z") @ Matrix.Rotation(rad(rx), 3, "X")
        return rest[bone].inverted() @ world @ rest[bone]

    # Where the nose lands (2D, f and z) when the spine pitches down by p, the neck goes down by a
    # more and the head by b more: the neck base turns about the middle of the body, the head
    # follows the neck.
    def nose_z(p: float, a: float, b: float) -> float:
        pivot = (0.0, zb + rise * 0.4)
        df, dz = n0[0] - pivot[0], n0[1] - pivot[1]
        cp, sp = math.cos(rad(p)), math.sin(rad(p))
        base = (pivot[0] + df * cp + dz * sp, pivot[1] - df * sp + dz * cp)
        neck_angle = rad(n_ang - p - a)
        tip = (base[0] + n_len * math.cos(neck_angle), base[1] + n_len * math.sin(neck_angle))
        head_angle = rad(h_ang - p - a - b)
        return tip[1] + math.sin(head_angle) * h_len

    graze_pitch, graze_neck_world, graze_knee = spec["graze"]
    graze_neck = n_ang - graze_pitch - graze_neck_world  # the neck bone's own turn
    graze_head = min(range(-90, 91), key=lambda b: nose_z(graze_pitch, graze_neck, b))
    walk_t, walk_swing, run_t, run_swing, lift = spec["gait"]
    hop = spec.get("hop", False)

    def legs(u: float, swing: float, lift_amount: float, phases: dict[str, float], out: dict) -> None:
        for leg, phase in phases.items():  # leg: "hind.L", bones "hind_upper.L"
            kind_leg, side = leg.split(".")
            ph = 2 * math.pi * (u + phase)
            sw = max(0.0, -math.cos(ph))
            hind = kind_leg == "hind"
            out[f"{kind_leg}_upper.{side}"] = (swing * math.sin(ph) * (1.3 if hind and hop else 1.0), 0)
            out[f"{kind_leg}_lower.{side}"] = (lift_amount * sw * (0.6 if hind else 1.0), 0)
            out[f"{kind_leg}_foot.{side}"] = (lift_amount * sw * (-0.5 if hind else 0.35), 0)

    def pose(clip: str, u: float) -> dict:
        """Bone -> (rx, rz) degrees, plus "root" -> height offset, at cycle position u in [0, 1)."""
        out: dict = {}
        tau = 2 * math.pi
        if clip == "Idle":
            out["root"] = (0, 0, 0.004 * math.sin(tau * u * 3))
            out["spine"] = (1.2 * math.sin(tau * u * 3), 0)
            out["neck"] = (4 * math.sin(tau * u), 6 * math.sin(tau * u * 2))
            out["head"] = (3 * math.sin(tau * u * 2 + 1), 5 * math.sin(tau * u))
            if hop:
                out["head"] = (4 * math.sin(tau * u * 12), 5 * math.sin(tau * u))  # nose twitch
            if spec.get("ears"):
                flick = max(0.0, math.sin(tau * u * 2 + 0.3)) ** 6
                out["ear.L"] = (0, 14 * flick)
                out["ear.R"] = (0, -6 * math.sin(tau * u * 3))
            out["tail.1"] = (0, 10 * math.sin(tau * u * 4))
            out["tail.2"] = (0, 8 * math.sin(tau * u * 4 - 0.8))
        elif clip == "Graze":
            chew = math.sin(tau * u * 6)
            out["root"] = (0, 0, 0)
            out["neck"] = (graze_neck + 2 * math.sin(tau * u * 2), 3 * math.sin(tau * u))
            out["head"] = (graze_head + 3 * chew, 0)
            out["spine"] = (graze_pitch + 0.5 * math.sin(tau * u * 2), 0)
            # Both fore legs fold at the knee (upper forward, lower back, foot flat), so the
            # shoulders sink and the muzzle reaches the grass; the spine's pitch is undone first.
            out["fore_upper.L"] = out["fore_upper.R"] = (-(graze_knee + graze_pitch), 0)
            out["fore_lower.L"] = out["fore_lower.R"] = (2 * graze_knee, 0)
            out["fore_foot.L"] = out["fore_foot.R"] = (-graze_knee, 0)
            if spec.get("ears"):
                out["ear.L"] = (0, 16 * max(0.0, math.sin(tau * u * 3)) ** 8)
                out["ear.R"] = (0, -5 * math.sin(tau * u * 2))
            out["tail.1"] = (0, 12 * math.sin(tau * u * 2))
            out["tail.2"] = (0, 8 * math.sin(tau * u * 2 - 1))
        elif clip == "Walk" and not hop:
            ph = tau * u
            legs(u, walk_swing, lift, {"hind.L": 0.0, "fore.L": 0.25, "hind.R": 0.5, "fore.R": 0.75}, out)
            out["root"] = (0, 0, 0.012 * math.sin(2 * ph))
            out["hips"] = (0, 2.5 * math.sin(ph))
            out["spine"] = (0, -2.5 * math.sin(ph))
            out["neck"] = (-4 * math.sin(2 * ph), -3 * math.sin(ph))
            out["head"] = (3 * math.sin(2 * ph + 0.6), 0)
            out["tail.1"] = (0, 9 * math.sin(ph + 1))
            out["tail.2"] = (0, 7 * math.sin(ph + 0.2))
        else:  # Run, and the hare's Walk: a bound, the fore legs together, then the hind legs
            hopping = clip == "Walk"
            swing = (walk_swing if hopping else run_swing) * (1.0 if not hopping else 0.8)
            lift_amount = lift * (0.8 if hopping else 1.0)
            ph = tau * u
            legs(u, swing, lift_amount, {"fore.L": 0.0, "fore.R": 0.06, "hind.L": 0.45, "hind.R": 0.5}, out)
            gather = math.sin(ph + 0.9)
            out["root"] = (0, 0, (0.08 if hopping and hop else 0.04) * (L + 0.5) * max(0.0, math.sin(ph + 0.4)))
            out["hips"] = (-9 * gather, 0)
            out["spine"] = (9 * gather, 0)
            out["neck"] = (-6 * gather, 0)
            out["head"] = (4 * gather, 0)
            out["tail.1"] = (-8 * gather, 6 * math.sin(ph))
            out["tail.2"] = (0, 5 * math.sin(ph + 0.5))
        return out

    def keyed(clip: str) -> tuple[float, int]:
        seconds = {"Idle": 3.0, "Graze": 4.0, "Walk": walk_t, "Run": run_t}[clip]
        if hop and clip == "Walk":
            seconds = walk_t
        return seconds, 3 if clip in ("Idle", "Graze") else 2

    bpy.context.scene.render.fps = FPS  # the exporter writes times from the scene rate
    rig.animation_data_create()
    for clip in CLIPS:
        seconds, step = keyed(clip)
        frames = round(seconds * FPS)
        action = bpy.data.actions.new(f"{clip}_Loop")
        rig.animation_data.action = action
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
        for f in range(0, frames + 1, step):
            if f + step > frames and f != frames:
                f = frames
            u = (f % frames) / frames
            data = pose(clip, u)
            for pb in rig.pose.bones:
                entry = data.get(pb.name)
                rx, rz = (0.0, 0.0)
                lift_z = 0.0
                if entry is not None:
                    rx, rz = entry[0], entry[1]
                    lift_z = entry[2] if len(entry) > 2 else 0.0
                pb.rotation_quaternion = basis(pb.name, rx, rz).to_quaternion()
                if pb.name == "root":
                    pb.location = rest["root"].inverted() @ Vector((0, 0, lift_z))
                pb.keyframe_insert("rotation_quaternion", frame=f + 1)
                if pb.name == "root":
                    pb.keyframe_insert("location", frame=f + 1)
            if f == frames:
                break
        track = rig.animation_data.nla_tracks.new()
        track.name = f"{clip}_Loop"
        track.strips.new(f"{clip}_Loop", 1, action)
        rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

    def set_pose(clip_name: str, at: float) -> None:
        data = pose(clip_name, at)
        for pb in rig.pose.bones:
            entry = data.get(pb.name, (0.0, 0.0))
            pb.rotation_quaternion = basis(pb.name, entry[0], entry[1]).to_quaternion()
            pb.location = (0, 0, 0)
            if pb.name == "root":
                pb.location = rest["root"].inverted() @ Vector((0, 0, entry[2] if len(entry) > 2 else 0.0))
        bpy.context.view_layer.update()

    # The deformed Graze pose: the lowest point of the body (the feet) and of the head's vertices.
    set_pose("Graze", 0.3)
    deformed = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    head_group = obj.vertex_groups["head"].index
    graze_head_z = min(
        v.co.z for v in deformed.vertices if any(g.group == head_group and g.weight > 0.5 for g in v.groups)
    )
    graze_min_z = min(v.co.z for v in deformed.vertices)

    preview = os.environ.get("ANIMAL_PREVIEW")  # "PATH.png:Clip:u" renders one pose from the side
    if preview:
        path, clip_name, at = preview.split(":")
        set_pose(clip_name, float(at))
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_WORKBENCH"
        scene.render.resolution_x, scene.render.resolution_y = 900, 600
        scene.render.filepath = path
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = max(obj.dimensions) * 1.4
        cam.location = (max(obj.dimensions) * 3, 0, zb * 0.6)
        cam.rotation_euler = (math.pi / 2, 0, math.pi / 2)
        scene.collection.objects.link(cam)
        scene.camera = cam
        bpy.ops.render.render(write_still=True)
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

    # ---- numbers for check() ----------------------------------------------------------------
    used = {obj.vertex_groups[g.group].name for v in mesh.vertices for g in v.groups if g.weight > 0}
    unweighted = [
        b.name for b in rig.data.bones if b.name not in used and not any(b.name.startswith(p) for p in UNWEIGHTED)
    ]
    most = 0
    bad = 0
    for v in mesh.vertices:
        ws = [g.weight for g in v.groups if g.weight > 0.001]
        most = max(most, len(ws))
        if ws and abs(sum(ws) - 1.0) > 0.02:
            bad += 1
    stats = {
        "vertices": len(mesh.vertices),
        "triangles": sum(len(p.vertices) - 2 for p in mesh.polygons),
        "max_influences": most,
        "bad_weight_sums": bad,
        "unweighted_bones": unweighted,
        "min_z": min(v.co.z for v in mesh.vertices),
        "graze_head_z": round(graze_head_z, 3),
        "graze_min_z": round(graze_min_z, 3),
        "size": [round(x, 2) for x in obj.dimensions],
        "clips": {a.name.removesuffix("_Loop"): int(a.frame_range[1] - a.frame_range[0]) for a in bpy.data.actions},
    }

    if out_dir is not None:
        os.makedirs(out_dir, exist_ok=True)
        path = os.path.join(out_dir, f"{kind}.glb")
        bpy.ops.object.select_all(action="DESELECT")
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            export_animations=True,
            export_animation_mode="NLA_TRACKS",
            export_skins=True,
            export_apply=False,
            export_yup=True,
            export_vertex_color="ACTIVE",
            export_active_vertex_color_when_no_material=True,
            export_materials="EXPORT",
        )
        print("WROTE", path, stats["triangles"], "triangles")
    return stats


def main() -> None:
    cmd = [BLENDER_EXE, "--background", "--python", os.path.abspath(__file__), "--", *sys.argv[1:]]
    sys.exit(subprocess.call(cmd))


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        main()
    else:
        main_blender(sys.argv[sys.argv.index("--") + 1 :])
