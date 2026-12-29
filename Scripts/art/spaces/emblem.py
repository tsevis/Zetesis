"""The icon of Zetesis: a book leaning on the letter zeta. ../icon.py makes the app's sizes of it.

blender -b --factory-startup -P emblem.py -- OUT.png WIDTH HEIGHT SAMPLES
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import *

asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
if len(asked) != 4:
    raise SystemExit(__doc__)
out, W, H, spp = asked
S = start(out, int(W), int(H), int(spp), 0.2)
S.view_settings.exposure = 0.12
S.render.film_transparent = True
box(-20, 20, 0.42, 0.6, -20, 20, mat("#ffffff", 0.6), 0).is_shadow_catcher = True
cu = bpy.data.curves.new("z", "FONT")
cu.body = "ζ"
cu.font = bpy.data.fonts.load("/Library/Fonts/ParachuteFonts/PF CENTRO SLAB PRO/PFCentroSlabPro-Black.otf")
cu.size = 3
cu.extrude = 0.2
cu.bevel_depth = 0.045
cu.bevel_resolution = 8
cu.resolution_u = 48
z = link(bpy.data.objects.new("z", cu))
cu.materials.append(mat("#dd3c0a", 0.34, Coat_Weight=0.35))
z.rotation_euler = (math.pi / 2, 0, 0)
bpy.context.view_layer.update()
k = 3.05 / z.dimensions.y
z.scale = (k, k, 1)
bpy.context.view_layer.update()
bb = [z.matrix_world @ Vector(c) for c in z.bound_box]
z.location.x -= (min(b.x for b in bb) + max(b.x for b in bb)) / 2
z.location.z -= min(b.z for b in bb)
z.location.y = 0.17
hw = (max(b.x for b in bb) - min(b.x for b in bb)) / 2
a = math.radians(15)
bx = hw + 2.72 * math.tan(a)
e = empty((bx + 0.29 * math.cos(a) + 0.03, -0.1, 0.29 * math.sin(a) * 0.2), (0, -a, 0))
b, _ = spine(TEX / "iconspine.png", 2.76, 0.4, (0, 0, 0), 0, 0.42, 0.55)
b.parent = e
world("#ffffff", 0.75)
area((-4.5, -6, 7), (0, 0, 1.5), 620, 2.6, col=(1, 0.97, 0.92))
area((6, -6, 2), (0, 0, 1.5), 110, 5, col=(0.92, 0.96, 1))
cx = (-hw + bx + 0.55) / 2
front(4.6, cx, 1.5, 2.4, 14)
shoot()
