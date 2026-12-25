"""Frame conversions between ROS (REP 103) and PX4. Pure numpy.

    ROS                                 PX4
    odom      ENU  x East  y North z Up    local  NED  x North y East  z Down
    base_link FLU  x Fwd   y Left  z Up    body   FRD  x Fwd   y Right z Down
    yaw: 0 = East, counter-clockwise +     heading: 0 = North, clockwise +

"North" is PX4's heading zero. Indoors without a trusted compass it is just a fixed
direction, not true north.
"""
import math

import numpy as np

NED_ENU = np.array([[0.0, 1, 0], [1, 0, 0], [0, 0, -1]])    # its own inverse
FRD_FLU = np.diag([1.0, -1, -1])                            # its own inverse


def wrap(a):
    """Angle in radians to (-pi, pi]."""
    return math.pi - (math.pi - a) % (2 * math.pi)


def enu_ned(v):
    """Vector ENU -> NED, or NED -> ENU (the same swap)."""
    return NED_ENU @ np.asarray(v, float)


def flu_frd(v):
    """Vector FLU -> FRD, or FRD -> FLU."""
    return FRD_FLU @ np.asarray(v, float)


def yaw_enu_ned(yaw):
    """Heading ROS -> PX4, or PX4 -> ROS (rad)."""
    return wrap(math.pi / 2 - yaw)


def quat_to_matrix(w, x, y, z):
    n = math.sqrt(w * w + x * x + y * y + z * z)
    w, x, y, z = w / n, x / n, y / n, z / n
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
        [2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
        [2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)]])


def matrix_to_quat(R):
    """-> (w, x, y, z), w >= 0."""
    q = np.array([1 + R[0, 0] + R[1, 1] + R[2, 2], 1 + R[0, 0] - R[1, 1] - R[2, 2],
                  1 - R[0, 0] + R[1, 1] - R[2, 2], 1 - R[0, 0] - R[1, 1] + R[2, 2]])
    k = int(np.argmax(q))
    s = 2 * math.sqrt(q[k])
    if k == 0:
        q = np.array([s / 4, (R[2, 1] - R[1, 2]) / s, (R[0, 2] - R[2, 0]) / s, (R[1, 0] - R[0, 1]) / s])
    elif k == 1:
        q = np.array([(R[2, 1] - R[1, 2]) / s, s / 4, (R[0, 1] + R[1, 0]) / s, (R[0, 2] + R[2, 0]) / s])
    elif k == 2:
        q = np.array([(R[0, 2] - R[2, 0]) / s, (R[0, 1] + R[1, 0]) / s, s / 4, (R[1, 2] + R[2, 1]) / s])
    else:
        q = np.array([(R[1, 0] - R[0, 1]) / s, (R[0, 2] + R[2, 0]) / s, (R[1, 2] + R[2, 1]) / s, s / 4])
    return q if q[0] >= 0 else -q


def attitude_px4_to_ros(q_wxyz):
    """PX4 attitude (FRD -> NED) to ROS rotation matrix (FLU -> ENU)."""
    return NED_ENU @ quat_to_matrix(*q_wxyz) @ FRD_FLU


def quat_yaw(w, x, y, z):
    return math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
