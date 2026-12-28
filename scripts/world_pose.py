"""For start_config.sh: where the drone starts in this world, and from where to look at it."""
import json
import math
import os
import sys

x, y, yaw, eye, target = 0.0, 0.0, 0.0, (-8.0, -8.0, 5.0), (0.0, 0.0, 0.5)
if os.path.exists(sys.argv[1]):
    world = json.load(open(sys.argv[1]))
    pad, (w, h) = world['launch_pad'], world['size_m']
    x, y, yaw = pad['x'], pad['y'], pad['yaw']
    eye, target = (-0.45 * w, -0.75 * h, 1.3 * max(w, h)), (w / 2, h / 2, 0.0)
dx, dy, dz = (t - e for t, e in zip(target, eye))
a, b = math.atan2(dy, dx) / 2, math.atan2(-dz, math.hypot(dx, dy)) / 2
print(x, y, math.sin(yaw / 2), math.cos(yaw / 2),
      f'pose: {{position: {{x: {eye[0]:.2f}, y: {eye[1]:.2f}, z: {eye[2]:.2f}}}, orientation: {{x: {-math.sin(a) * math.sin(b):.5f}, '
      f'y: {math.cos(a) * math.sin(b):.5f}, z: {math.sin(a) * math.cos(b):.5f}, w: {math.cos(a) * math.cos(b):.5f}}}}}')
