"""PX4 time stamps -> ROS time stamps, never backwards.

Real drone: the agent synchronises PX4's clock with this computer's clock, which is also ROS time.
Simulator: PX4 and ROS both run on simulated time, but PX4's stamps are shifted towards the computer's clock
and lag behind it when the simulation is slow. So the shift between the two is measured and smoothed."""

SMOOTH = 0.05               # weight of a new sample; about 0.1 s with all streams together


class Px4Clock:
    def __init__(self, ros_now, simulated):
        """ros_now: function returning the ROS time in seconds."""
        self.ros_now, self.simulated = ros_now, simulated
        self.shift, self.last = None, {}

    def stamp(self, px4_us, stream):
        """ROS time in seconds, or None when the message should be dropped: no clock yet, PX4's clock
        not synchronised yet, or not newer than the last message of this stream."""
        ros, t = self.ros_now(), px4_us * 1e-6
        if ros < 1.0:
            return None
        if self.simulated:
            new = ros - t
            if self.shift is None or abs(new - self.shift) > 0.5:   # start, or the simulation was paused
                self.shift = new
            self.shift += SMOOTH * (new - self.shift)
            t += self.shift
        elif not -0.05 <= ros - t < 1.0:
            return None
        t = min(t, ros)                                             # never from the future
        last = self.last.get(stream, 0.0)
        if t <= last < t + 1.0:
            return None
        self.last[stream] = t
        return t
