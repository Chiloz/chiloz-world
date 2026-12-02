# Regenerating the package
1. `python3 textures.py <out_dir>`            (numpy/Pillow/scipy) -> textures
2. Blender as a Python module (`pip install bpy` on Python 3.11) then `python build_all.py` -> every GLB, metadata, .blend (~6 s)
3. `python render_previews.py ext|int` (Cycles CPU) -> previews
4. `node khronos_validate.js` (npm gltf-validator) then `python3 validate.py` -> validation results; `python3 make_docs.py` -> docs
Paths at the top of common.py (`PKG`, `FONT`) point at the build machine; edit them for your environment.
All dimensions come from the constants at the top of `common.py` (FLOOR_H, GROUND_H, plate(n), CORE...).
