#!/usr/bin/env python3
"""SIMULATION ONLY. The smallest complete flight: take off to 1.5 m, hover, land. A start for your own code.

    source env.sh && python examples/hover.py

How PX4's "offboard" mode works: send the wanted position many times per second, then ask for offboard mode,
then arm. If the messages stop, PX4 lands by itself. Ctrl+C lands too.
This example lacks the safety checks a real drone needs. Don't use it there.
"""
import math
import sys
import time

import rclpy
from px4_msgs.msg import (FailsafeFlags, OffboardControlMode, TrajectorySetpoint, VehicleCommand, VehicleLandDetected, VehicleLocalPosition,
                          VehicleStatus)
from rclpy.node import Node
from rclpy.parameter import Parameter
from rclpy.qos import qos_profile_sensor_data
from rclpy.signals import SignalHandlerOptions

HEIGHT, HOVER, SPEED = 1.5, 10.0, 0.5       # m, s, m/s


def topic(direction, name, msg):
    """PX4 adds the message version to the name: /fmu/out/vehicle_status_v1."""
    version = getattr(msg, 'MESSAGE_VERSION', 0)
    return f'/fmu/{direction}/{name}' + (f'_v{version}' if version else '')


class Hover(Node):
    def __init__(self):
        # the simulator's clock instead of the computer's: on a slow computer the drone needs longer, but flies the same
        super().__init__('hover', parameter_overrides=[Parameter('use_sim_time', value=True)])
        self.position = self.status = self.landed = self.flags = self.target = None
        for name, msg, field in (('vehicle_local_position', VehicleLocalPosition, 'position'), ('vehicle_status', VehicleStatus, 'status'),
                                 ('vehicle_land_detected', VehicleLandDetected, 'landed'), ('failsafe_flags', FailsafeFlags, 'flags')):
            self.create_subscription(msg, topic('out', name, msg), lambda m, f=field: setattr(self, f, m), qos_profile_sensor_data)
        self.mode = self.create_publisher(OffboardControlMode, topic('in', 'offboard_control_mode', OffboardControlMode), 1)
        self.setpoint = self.create_publisher(TrajectorySetpoint, topic('in', 'trajectory_setpoint', TrajectorySetpoint), 1)
        self.commands = self.create_publisher(VehicleCommand, topic('in', 'vehicle_command', VehicleCommand), 1)
        self.create_timer(0.05, self.send_target)

    def send_target(self):
        if self.target is None:
            return
        now, nan = time.time_ns() // 1000, math.nan
        x, y, z, yaw = self.target
        self.mode.publish(OffboardControlMode(timestamp=now, position=True))
        self.setpoint.publish(TrajectorySetpoint(timestamp=now, position=[x, y, z], velocity=[nan] * 3, acceleration=[nan] * 3,
                                                 jerk=[nan] * 3, yaw=yaw, yawspeed=nan))

    def command(self, command, p1=0.0, p2=0.0):
        nan = math.nan
        self.commands.publish(VehicleCommand(
            timestamp=time.time_ns() // 1000, command=command, param1=p1, param2=p2, param4=nan, param5=nan, param6=nan, param7=nan,
            target_system=1, target_component=1, source_system=1, source_component=191, from_external=True))

    def reasons(self):
        # always on without GPS and remote control, and don't matter here
        ignore = ('global_position_invalid', 'global_position_invalid_relaxed', 'home_position_invalid', 'auto_mission_missing',
                  'manual_control_signal_lost')
        on = [f for f in self.flags.get_fields_and_field_types() if getattr(self.flags, f) is True and f not in ignore]
        return '. PX4 reports: ' + (', '.join(on) or 'nothing special, see logs/px4.log')

    def now(self):
        return self.get_clock().now().nanoseconds * 1e-9        # 0 until the simulator sends its time

    def wait_for_simulator(self):
        end = time.monotonic() + 20
        while not self.now() and time.monotonic() < end:
            rclpy.spin_once(self, timeout_sec=0.05)
        return self.now() > 0

    def wait(self, condition, seconds, repeat=None):
        """Keep going until condition() is true. repeat: a command to send again every second."""
        last, moved = self.now(), time.monotonic()
        end, again = last + seconds, 0.0
        while self.now() < end:
            if self.now() != last:
                last, moved = self.now(), time.monotonic()
            elif time.monotonic() - moved > 10:
                print('the simulator stands still')
                return False
            if repeat and self.now() > again:
                repeat()
                again = self.now() + 1.0
            rclpy.spin_once(self, timeout_sec=0.05)
            if condition():
                return True
        return False

    def go_to_height(self, height):
        """Move the target slowly instead of jumping to it."""
        x, y, z, yaw = self.target
        while abs(-height - z) > 0.01:
            z += max(-SPEED * 0.05, min(SPEED * 0.05, -height - z))
            self.target = (x, y, z, yaw)
            self.wait(lambda: False, 0.05)

    def land(self):
        print('landing')
        self.target = None
        ok = self.wait(lambda: self.status.arming_state == VehicleStatus.ARMING_STATE_DISARMED, 40,
                       lambda: self.command(VehicleCommand.VEHICLE_CMD_NAV_LAND))
        print('landed, motors off' if ok else 'NOT LANDED: look at the simulator')
        return ok


def main():
    rclpy.init(signal_handler_options=SignalHandlerOptions.NO)      # Ctrl+C must land, not cut the connection
    n = Hover()
    if not n.wait_for_simulator():
        sys.exit('no simulator found: is scripts/start.sh running, and did you source env.sh? This example is for the simulator only')
    if not n.wait(lambda: n.position and n.status and n.landed and n.flags, 10):
        sys.exit('no data from PX4. See logs/px4.log and logs/agent.log')
    p = n.position
    n.target = (p.x, p.y, p.z, p.heading)
    n.wait(lambda: False, 1.0)                                      # PX4 wants to see targets before offboard mode
    try:
        print('offboard mode')
        if not n.wait(lambda: n.status.nav_state == VehicleStatus.NAVIGATION_STATE_OFFBOARD, 5,
                      lambda: n.command(VehicleCommand.VEHICLE_CMD_DO_SET_MODE, 1.0, 6.0)):
            sys.exit('PX4 refused offboard mode' + n.reasons())
        # PX4 checks its readiness for the current mode, so only now
        if not n.wait(lambda: n.status.pre_flight_checks_pass, 30):
            sys.exit('PX4 is not ready to arm' + n.reasons())
        print('arming')
        if not n.wait(lambda: n.status.arming_state == VehicleStatus.ARMING_STATE_ARMED, 5,
                      lambda: n.command(VehicleCommand.VEHICLE_CMD_COMPONENT_ARM_DISARM, 1.0)):
            sys.exit('PX4 refused to arm' + n.reasons())
        n.wait(lambda: False, 2.0)                                  # let the motors spin up
        print(f'taking off to {HEIGHT} m')
        n.go_to_height(HEIGHT - p.z)                                  # PX4's z points down
        n.wait(lambda: False, HOVER)
        q = n.position
        print(f'height {p.z - q.z:.2f} m, moved {math.hypot(q.x - p.x, q.y - p.y):.2f} m sideways while hovering')
    except KeyboardInterrupt:
        print('Ctrl+C')
    ok = n.land()
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
