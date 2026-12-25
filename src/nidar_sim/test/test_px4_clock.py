import random

from nidar_sim.px4_clock import Px4Clock

START = 1.8e9


def run(ros_of_host, px4_of_host, simulated, n=2000):
    """PX4 measures every 10 ms; the message arrives 5 to 15 ms later."""
    random.seed(1)
    now = [0.0]
    c = Px4Clock(lambda: ros_of_host(now[0]), simulated)
    out = []
    for i in range(n):
        now[0] = i * 0.01 + 0.005 + random.uniform(0, 0.01)
        s = c.stamp(int(px4_of_host(i * 0.01) * 1e6), 'a')
        if s is not None:
            out.append((s, ros_of_host(i * 0.01)))
    assert all(b[0] > a[0] for a, b in zip(out, out[1:]))           # never backwards
    return out


def test_slow_simulation():
    # 80 % speed, the clock arrives in steps of 4 ms, PX4's clock lags the computer by up to half a second
    out = run(lambda t: 50 + int(t * 0.8 / 0.004) * 0.004, lambda t: START + t - min(0.5, 0.1 * t), True)
    assert len(out) > 1900 and max(abs(a - b) for a, b in out[50:]) < 0.04


def test_real_drone_uses_px4_time_directly():
    out = run(lambda t: START + t, lambda t: START + t, False)
    assert len(out) == 2000 and max(abs(a - b) for a, b in out) < 1e-5


def test_bad_clocks_are_refused():
    c = Px4Clock(lambda: START, False)
    assert c.stamp((START - 0.1) * 1e6, 'a') and c.stamp((START - 0.1) * 1e6, 'b')
    assert c.stamp((START - 0.1) * 1e6, 'a') is None                # repeated
    assert c.stamp(5e6, 'a') is None                                # PX4 still counts from its own start
    assert Px4Clock(lambda: 0.0, True).stamp(START * 1e6, 'a') is None      # no simulated clock yet
