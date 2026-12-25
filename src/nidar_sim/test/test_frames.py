import math

import numpy as np
import pytest

from nidar_sim import frames as f


def quat(yaw=0.0, pitch=0.0, roll=0.0):
    """PX4 attitude quaternion (w, x, y, z) from heading, pitch (nose up +), roll (right down +)."""
    cy, sy, cp, sp, cr, sr = (g(a / 2) for a in (yaw, pitch, roll) for g in (math.cos, math.sin))
    return (cr * cp * cy + sr * sp * sy, sr * cp * cy - cr * sp * sy,
            cr * sp * cy + sr * cp * sy, cr * cp * sy - sr * sp * cy)


def test_positions():
    assert np.allclose(f.enu_ned([1, 2, 3]), [2, 1, -3])        # N=2, E=1, 3 m below -> x=2... and back
    v = np.array([0.3, -1.2, 5])
    assert np.allclose(f.enu_ned(f.enu_ned(v)), v) and np.allclose(f.flu_frd(f.flu_frd(v)), v)


@pytest.mark.parametrize('heading, yaw', [(0, 90), (90, 0), (180, -90), (-90, 180), (45, 45)])
def test_heading(heading, yaw):
    got = math.degrees(f.yaw_enu_ned(math.radians(heading)))
    assert abs((got - yaw + 180) % 360 - 180) < 1e-9
    assert abs(math.degrees(f.wrap(f.yaw_enu_ned(math.radians(yaw)) - math.radians(heading)))) < 1e-9


@pytest.mark.parametrize('heading', [0, 37, 90, 200, -120])
def test_body_axes_point_the_right_way(heading):
    h = math.radians(heading)
    R = f.attitude_px4_to_ros(quat(h))
    fwd = np.array([math.sin(h), math.cos(h), 0])               # ENU direction of that heading
    assert np.allclose(R[:, 0], fwd)                            # base_link x = forward
    assert np.allclose(R[:, 1], [-fwd[1], fwd[0], 0])           # y = left
    assert np.allclose(R[:, 2], [0, 0, 1])                      # z = up
    assert abs(f.wrap(f.quat_yaw(*f.matrix_to_quat(R)) - f.yaw_enu_ned(h))) < 1e-9


def test_pitch_and_roll_signs():
    R = f.attitude_px4_to_ros(quat(0, math.radians(10)))
    assert R[2, 0] > 0                                          # nose up: forward axis points up
    R = f.attitude_px4_to_ros(quat(0, 0, math.radians(10)))
    assert R[2, 1] > 0                                          # right side down: left axis points up


def test_quaternion_round_trip():
    rng = np.random.default_rng(0)
    for q in rng.normal(size=(200, 4)):
        q /= np.linalg.norm(q)
        R = f.quat_to_matrix(*q)
        assert np.allclose(f.quat_to_matrix(*f.matrix_to_quat(R)), R)


def test_wrap():
    for a in np.linspace(-20, 20, 401):
        w = f.wrap(a)
        assert -math.pi < w <= math.pi + 1e-12 and abs(math.sin(w - a)) < 1e-9
