"""SIMULATION ONLY. A stand-in ground station: PX4 refuses to arm without one (NAV_DLL_ACT)."""
import os
import time

os.environ['MAVLINK20'] = '1'
from pymavlink import mavutil  # noqa: E402

link = mavutil.mavlink_connection('udpin:127.0.0.1:14550', source_system=255, source_component=190)
sent = 0.0
while True:
    heard = link.recv_match(blocking=True, timeout=1.0)     # we can only answer once PX4 has spoken
    if heard is not None and time.monotonic() - sent > 1.0:
        link.mav.heartbeat_send(mavutil.mavlink.MAV_TYPE_GCS, mavutil.mavlink.MAV_AUTOPILOT_INVALID, 0, 0, 0)
        sent = time.monotonic()
