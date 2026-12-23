"""
Import a delivered GLB/FBX into a clean scene, put every mesh in collection LOW, save a .blend
for upstream/validate.py + review_render.py, and write measured stats as JSON.

blender -b --factory-startup --python qa_import_stats.py -- --file export/X.glb --blend qa/x.blend --out qa/stats.json
"""
import bpy, bmesh, sys, json, argparse, os, re

LOWER_LOD = re.compile(r"_LOD[1-9]\d*$")


def parse():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--file", required=True)
    p.add_argument("--blend", required=True)
    p.add_argument("--out", required=True)
    return p.parse_args(argv)


def main():
    a = parse()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ext = os.path.splitext(a.file)[1].lower()
    if ext in (".glb", ".gltf"):
        kw = dict(filepath=a.file)
        if "disable_bone_shape" in bpy.ops.import_scene.gltf.get_rna_type().properties:
            kw["disable_bone_shape"] = True  # the importer adds a 1 m icosphere as bone shape, which would be counted as a mesh
        bpy.ops.import_scene.gltf(**kw)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=a.file)
    else:
        raise SystemExit("unsupported " + ext)

    low = bpy.data.collections.new("LOW")
    bpy.context.scene.collection.children.link(low)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in meshes:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        low.objects.link(o)

    dg = bpy.context.evaluated_depsgraph_get()
    tris = nonmanifold = boundary = 0
    zmin = xmin = ymin = 1e9
    zmax = xmax = ymax = -1e9
    no_uv, no_tex = [], []
    for o in meshes:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        bm = bmesh.new(); bm.from_mesh(me); bm.transform(o.matrix_world)
        if LOWER_LOD.search(o.name):  # LOD1+ do not count toward the LOD0 budget or bounds
            bm.free(); ev.to_mesh_clear()
            continue
        tris += sum(len(f.verts) - 2 for f in bm.faces)
        # GLB/FBX split vertices along UV/normal seams; weld a copy so seams are not counted as holes.
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        for e in bm.edges:
            if not e.is_manifold:
                if e.is_boundary:
                    boundary += 1
                else:
                    nonmanifold += 1
        for v in bm.verts:
            x, y, z = v.co
            xmin, xmax = min(xmin, x), max(xmax, x)
            ymin, ymax = min(ymin, y), max(ymax, y)
            zmin, zmax = min(zmin, z), max(zmax, z)
        bm.free(); ev.to_mesh_clear()
        if not o.data.uv_layers:
            no_uv.append(o.name)
        has_img = any(
            m and m.use_nodes and any(n.type == "TEX_IMAGE" and n.image for n in m.node_tree.nodes)
            for m in o.data.materials)
        has_vcol = bool(getattr(o.data, "color_attributes", None))
        if not (has_img or has_vcol):
            no_tex.append(o.name)

    stats = {
        "file": a.file,
        "meshes": len(meshes),
        "tris": tris,  # LOD0 only
        "lod_meshes_skipped": [o.name for o in meshes if LOWER_LOD.search(o.name)],
        "nonmanifold_edges": nonmanifold,
        "boundary_edges": boundary,
        "bounds_m": [round(xmax - xmin, 4), round(ymax - ymin, 4), round(zmax - zmin, 4)],
        "z_min": round(zmin, 4),
        "center_xy": [round((xmin + xmax) / 2, 4), round((ymin + ymax) / 2, 4)],
        "materials": sorted({m.name for o in meshes for m in o.data.materials if m}),
        "meshes_without_uv": no_uv,
        "meshes_without_texture_or_vcol": no_tex,
    }
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with open(a.out, "w") as f:
        json.dump(stats, f, indent=2)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.blend))
    print("STATS", json.dumps(stats))


main()
