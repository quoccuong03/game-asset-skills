#!/usr/bin/env python3
"""
FUNCTIONAL TESTS + review sheet for one delivered asset (the "Functional Tests" box of the loop).
Measures, never trusts the maker's claims. Writes <qa>/functional.json and the images the
independent judge will look at. Exit 0 = functional PASS, 1 = FAIL.

python3 qa_gate.py --file export/EN_Rock.glb --concept ref/c_rock.png --qa qa/round3 \
    --budget-tris 3000 --height 0.4 1.5 [--closed] [--fbx export/EN_Rock.fbx]

Checks (FAIL unless noted):
  - file imports, has meshes, every mesh has UV and an image texture or vertex colour
  - tris <= --budget-tris
  - pivot at the bottom: |z_min| <= 1 cm, mesh centred on XY within 25 % of its width
  - height within --height MIN MAX (metres)
  - --closed: zero non-manifold and boundary edges (rocks, props); otherwise only reported
  - upstream/validate.py has no FAIL
  - upstream/roundtrip.py ERRORS empty (on --fbx if given, else the GLB)
  - Asset Checker (GLB/glTF only, needs Node.js 22+): its errors FAIL, its warnings are WARN (texture size and
    memory, draw calls, bad faces, weights...). --profile mobile|pc|web, default mobile
Images for the judge: material 4 views, clay 3/4, wire 3/4, concept-vs-render sheet (+ IoU, info only).

"""
import argparse, json, os, subprocess, sys, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
UP = os.path.join(HERE, "upstream")
PY_PIL = sys.executable  # needs Pillow
CHECKER = os.environ.get("ASSET_CHECKER") or os.path.join(UP, "asset-checker", "server", "cli.js")
BLENDER = os.environ.get("BLENDER") or shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"


def blender(script, *args, log=None):
    cmd = [BLENDER, "-b", "--factory-startup", "--python", script, "--", *map(str, args)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if log:
        with open(log, "w") as f:
            f.write(r.stdout + "\n--- stderr ---\n" + r.stderr)
    return r


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--file", required=True, help="delivered GLB (or FBX)")
    p.add_argument("--fbx", default="", help="Unity FBX to round-trip, if delivered too")
    p.add_argument("--concept", default="", help="concept image for the compare sheet")
    p.add_argument("--qa", required=True, help="output folder for this round")
    p.add_argument("--budget-tris", type=int, required=True)
    p.add_argument("--height", type=float, nargs=2, required=True, metavar=("MIN", "MAX"))
    p.add_argument("--closed", action="store_true", help="require watertight mesh")
    p.add_argument("--emissive", action="store_true", help="asset glows: also give the judge dark-background copies")
    p.add_argument("--profile", choices=["mobile", "pc", "web"], default="mobile", help="Asset Checker limits")
    a = p.parse_args()
    if not os.path.exists(os.path.join(UP, "validate.py")):
        p.error("run scripts/fetch_upstream.sh first")
    try:
        import PIL  # noqa: F401
    except ImportError:
        p.error("Pillow is missing: python3 -m pip install Pillow")

    qa = os.path.abspath(a.qa)
    os.makedirs(qa, exist_ok=True)
    blend = os.path.join(qa, "qa.blend")
    fails, warns = [], []

    r = blender(os.path.join(HERE, "qa_import_stats.py"), "--file", os.path.abspath(a.file),
                "--blend", blend, "--out", os.path.join(qa, "stats.json"), log=os.path.join(qa, "import.log"))
    if r.returncode != 0 or not os.path.exists(os.path.join(qa, "stats.json")):
        fails.append("import failed (see import.log)")
        return finish(qa, fails, warns, {})
    st = json.load(open(os.path.join(qa, "stats.json")))

    if st["meshes"] == 0:
        fails.append("no meshes")
    if st["meshes_without_uv"]:
        fails.append("no UV: " + ", ".join(st["meshes_without_uv"]))
    if st["meshes_without_texture_or_vcol"]:
        fails.append("no texture/vertex colour: " + ", ".join(st["meshes_without_texture_or_vcol"]))
    if st["tris"] > a.budget_tris:
        fails.append("tris %d > budget %d" % (st["tris"], a.budget_tris))
    if abs(st["z_min"]) > 0.01:
        fails.append("pivot not at bottom: z_min=%.3f m" % st["z_min"])
    w = max(st["bounds_m"][0], st["bounds_m"][1], 1e-6)
    if max(abs(st["center_xy"][0]), abs(st["center_xy"][1])) > 0.25 * w:
        fails.append("mesh not centred on pivot: center_xy=%s" % st["center_xy"])
    h = st["bounds_m"][2]
    if not (a.height[0] <= h <= a.height[1]):
        fails.append("height %.3f m outside %s" % (h, a.height))
    open_edges = st["nonmanifold_edges"] + st["boundary_edges"]
    if a.closed and open_edges:
        fails.append("not watertight: %d non-manifold, %d boundary edges"
                     % (st["nonmanifold_edges"], st["boundary_edges"]))
    elif open_edges:
        warns.append("open/non-manifold edges: %d" % open_edges)

    checker = asset_check(a, qa, fails, warns)

    vjson = os.path.join(qa, "validate.json")
    blender(os.path.join(UP, "validate.py"), "--blend", blend, "--collections", "LOW",
            "--require-uv", "--budget-tris", a.budget_tris, "--out", vjson, log=os.path.join(qa, "validate.log"))
    if os.path.exists(vjson):
        v = json.load(open(vjson))
        vf = v.get("summary", {}).get("fail") or []
        if vf:
            fails.append("validate.py: " + "; ".join(map(str, vf))[:400])
        vw = v.get("summary", {}).get("warn") or []
        if vw:
            warns.append("validate.py warn: " + "; ".join(map(str, vw))[:400])
    else:
        fails.append("validate.py produced no report")

    rt_dir = os.path.join(qa, "roundtrip")
    rt_file = os.path.abspath(a.fbx or a.file)
    blender(os.path.join(UP, "roundtrip.py"), "--file", rt_file, "--out", rt_dir,
            log=os.path.join(qa, "roundtrip.log"))
    rj = os.path.join(rt_dir, "roundtrip.json")
    if os.path.exists(rj):
        errs = json.load(open(rj)).get("errors") or []
        if errs:
            fails.append("roundtrip errors: " + "; ".join(map(str, errs))[:400])
    else:
        fails.append("roundtrip produced no report")

    # Judge images. Rendering problems are warnings: the judge must then score without them.
    rv = os.path.join(qa, "review")
    blender(os.path.join(UP, "review_render.py"), "--blend", blend, "--out", os.path.join(rv, "material"),
            "--mode", "material", "--views", "front,side,back,threequarter", "--res", 1024,
            log=os.path.join(qa, "render_material.log"))
    blender(os.path.join(UP, "review_render.py"), "--blend", blend, "--out", os.path.join(rv, "clay"),
            "--mode", "clay", "--views", "threequarter", "--res", 1024, log=os.path.join(qa, "render_clay.log"))
    blender(os.path.join(UP, "review_render.py"), "--blend", blend, "--out", os.path.join(rv, "wire"),
            "--mode", "wire", "--views", "threequarter", "--res", 1024, log=os.path.join(qa, "render_wire.log"))
    # Renders come out with transparent background; judges then see black. Flatten copies:
    # material/clay on neutral grey, wire on white, and (--emissive) material on near-black too.
    flat = os.path.join(qa, "judge_view")
    fl = [PY_PIL, os.path.join(HERE, "flatten_review.py"), rv, flat] + (["--emissive"] if a.emissive else [])
    subprocess.run(fl, capture_output=True, text=True)
    if a.emissive:
        warns.append("emissive: review renders have no bloom; judge must use *_dark.png and not fail glow on brightness alone")
    imgs = sorted(os.path.join(flat, f) for f in os.listdir(flat) if f.endswith(".png")) if os.path.isdir(flat) else []
    if not imgs:
        warns.append("no review renders (see render_*.log)")

    iou = None
    if a.concept and imgs:
        tq = [i for i in imgs if "material" in i and "threequarter" in i] or imgs
        sheet = os.path.join(qa, "compare_concept.png")
        cr = subprocess.run([PY_PIL, os.path.join(UP, "compose_review.py"), "--ref", os.path.abspath(a.concept),
                        "--render", tq[0], "--out", sheet, "--measure"], capture_output=True, text=True)
        with open(os.path.join(qa, "compose.log"), "w") as f:
            f.write(cr.stdout + cr.stderr)
        if not os.path.exists(sheet):
            warns.append("no concept compare sheet (see compose.log)")
        mj = os.path.splitext(sheet)[0] + ".json"
        if os.path.exists(mj):
            iou = json.load(open(mj)).get("iou")

    extra = {"stats": st, "asset_checker": checker, "concept_iou_info_only": iou, "judge_images": imgs}
    return finish(qa, fails, warns, extra)


def asset_check(a, qa, fails, warns):
    """Asset Checker reads the delivered file itself, so it sees texture memory that the Blender checks miss."""
    if not a.file.lower().endswith((".glb", ".gltf")):
        warns.append("Asset Checker skipped: it reads GLB/glTF only")
        return None
    node = shutil.which("node")
    if not node or not os.path.exists(CHECKER):
        warns.append("Asset Checker skipped: " + ("not found at " + CHECKER if node else "Node.js is not installed"))
        return None
    try:
        r = subprocess.run([node, CHECKER, "--profile", a.profile, "--fail-on", "never", "--format", "json",
                            os.path.abspath(a.file)], capture_output=True, text=True, timeout=120)
        res = json.loads(r.stdout)[0]
        if r.returncode:
            raise ValueError("exit %d" % r.returncode)
    except (subprocess.TimeoutExpired, ValueError, IndexError) as e:
        fails.append("Asset Checker crashed: %s" % str(e)[:200])
        return None
    with open(os.path.join(qa, "asset_checker.json"), "w") as f:
        json.dump(res, f, indent=2, ensure_ascii=False)
    for i in res["issues"]:
        if i["level"] != "info":
            (fails if i["level"] == "error" else warns).append("Asset Checker (%s): %s" % (a.profile, i["en"]))
    return {"profile": a.profile, "score": res["score"], "verdict": res["verdict"]}


def finish(qa, fails, warns, extra):
    res = {"functional_pass": not fails, "fail": fails, "warn": warns, **extra}
    with open(os.path.join(qa, "functional.json"), "w") as f:
        json.dump(res, f, indent=2)
    print("FUNCTIONAL", "PASS" if not fails else "FAIL")
    for x in fails:
        print("  FAIL", x)
    for x in warns:
        print("  WARN", x)
    print("report", os.path.join(qa, "functional.json"))
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
