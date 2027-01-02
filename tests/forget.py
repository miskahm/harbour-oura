"""A fake BlueZ service on a private session bus, never the phone or system bus."""
import ctypes
import json
import time
import os
from pathlib import Path
import subprocess
import sys
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
# Sailfish provides libglib and dbus-python without PyGObject.
iterate = ctypes.CDLL("libglib-2.0.so.0").g_main_context_iteration
iterate.argtypes = [ctypes.c_void_p, ctypes.c_int]

DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.bluez", bus=bus, do_not_queue=True)
adapter = "/org/bluez/hci1"
ring = adapter + "/dev_00_00_00_00_00_01"
service = "98ed0001-a541-11e4-b6a0-0002a5d5c51b"
calls = []
pair_calls = []


class Manager(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.ObjectManager", out_signature="a{oa{sa{sv}}}")
    def GetManagedObjects(self):
        def device(uuid):
            return {"org.bluez.Device1": {"UUIDs": dbus.Array([uuid], signature="s"),
                                          "Paired": dbus.Boolean(True)}}
        objects = {adapter: {"org.bluez.Adapter1": {"Powered": dbus.Boolean(mode != "off")}},
                   adapter + "/dev_00_00_00_00_00_02": device(service)}
        if mode not in ("absent", "off"):
            objects[ring] = device("other" if mode == "wrong" else service)
        if mode == "ambiguous":
            objects[ring.replace("hci1", "hci2")] = device(service)
        return objects


class Adapter(dbus.service.Object):
    @dbus.service.method("org.bluez.Adapter1", in_signature="o")
    def RemoveDevice(self, path):
        calls.append(str(path))
        if mode == "denied" or (mode == "phone" and len(calls) == 1):
            raise dbus.exceptions.DBusException("denied", name="org.bluez.Error.NotAuthorized")


class Ring(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, interface, prop):
        assert interface == "org.bluez.Device1"
        if prop == "UUIDs":
            return dbus.Array([service], signature="s")
        if prop == "Paired":
            return dbus.Boolean(False)
        raise dbus.exceptions.DBusException("unknown property")

    @dbus.service.method("org.bluez.Device1")
    def Pair(self):
        pair_calls.append(ring)
        raise dbus.exceptions.DBusException("denied", name="org.freedesktop.DBus.Error.AuthFailed")


device = Ring(name, ring)
manager = Manager(name, "/")
controller = Adapter(name, adapter)


def run(args, env, log=None):
    deadline = time.monotonic() + 25
    with subprocess.Popen(args, env=env, stdout=log, stderr=log) as child:
        try:
            while child.poll() is None:
                iterate(None, 0)
                if log:
                    output = Path(log.name).read_text(errors="replace")
                    if "QA RECOVERY_CANCEL_OK" in output or "QA FORGET_ERROR" in output:
                        break
                if time.monotonic() > deadline:
                    raise RuntimeError("timeout")
                time.sleep(.02)
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()
    return child.returncode


if sys.argv[1] == "--phone":
    mode = "phone"
    base = Path.cwd() / "state" / "forget"
    data = base / "harbour-oura" / "harbour-oura"
    data.mkdir(parents=True)
    env = dict(os.environ, HOME=str(base), XDG_DATA_HOME=str(base),
               DBUS_SYSTEM_BUS_ADDRESS=os.environ["DBUS_SESSION_BUS_ADDRESS"],
               DBUS_SESSION_BUS_ADDRESS=os.environ["QA_UI_BUS"])
    if env["DBUS_SYSTEM_BUS_ADDRESS"] == env["DBUS_SESSION_BUS_ADDRESS"]:
        raise RuntimeError("requires private test bus")
    # No real adapter is exposed to this process. A denied BlueZ Pair must
    # fail before the application generates or installs a ring key.
    test_key = base / "unpaired.key"
    response = base / "pair-response.log"
    with response.open("w") as stream:
        result = run(["/usr/bin/harbour-oura", "--oura-helper", "pair",
                      "--address", ring.split("/org/bluez/")[1], "--key-file",
                      str(test_key), "--timeout", "2"], env, stream)
    failure = json.loads(response.read_text())
    assert result != 0 and not failure["ok"] and failure["error"]["code"] == "ble_error"
    assert "Settings" in failure["error"]["message"]
    assert pair_calls == [ring] and not test_key.exists()
    print("QA SYSTEM_PAIR_DENIED_OK")
    settings = data / "settings.json"
    settings.write_text(json.dumps(dict(activityReviews={"1798126200":"confirmed"}, cvaProfile=dict(age=42, sex="F", heightCm=162, weightKg=63.5,
                                                        ringSize=8, useForEstimates=True),
                                        ringName="QA isolated ring", setupDone=True, ringBattery=100, batteryTime=1000, lastSync=1000,
                                        ringAddress="hci0/dev_00_00_00_00_00_01")))
    key = data / "oura.key"
    key.write_text("0" * 32)
    key.chmod(0o600)
    log = base / "forget.log"
    try:
        with log.open("w") as stream:
            run(["/usr/bin/harbour-oura"], env, stream)
    finally:
        lines = log.read_text(errors="replace").splitlines()
        for line in lines:
            if "QA " in line or line.startswith(("W ", "C ", "F ")):
                print(line[:200])
    assert not any(line.startswith(("W ", "C ", "F ")) for line in lines)
    assert all(any("QA " + marker + "_OK" in line for line in lines)
               for marker in ["CANCEL", "DENIED", "FORGOT", "RECOVERY_CANCEL"])
    assert calls == [ring, ring] and not key.exists()
    saved = json.loads(settings.read_text())
    assert "activityReviews" not in saved
    assert "cvaProfile" not in saved
    assert not saved["setupDone"] and not saved["ringAddress"] and not saved["ringName"]
    assert "ringBattery" not in saved and "batteryTime" not in saved and "lastSync" not in saved
    print("QA FORGET_PERSISTENCE_OK")
    sys.exit(0)


for mode in ("paired", "denied", "absent", "off", "wrong", "ambiguous", "keyOnly", "recovery", "scheduler", "workout"):
    calls.clear()
    env = dict(os.environ, DBUS_SYSTEM_BUS_ADDRESS=os.environ["DBUS_SESSION_BUS_ADDRESS"],
               OURA_TEST_BUS="1", XDG_DATA_HOME=str(Path(sys.argv[1]).parent / mode))
    result = run([sys.argv[1], mode], env)
    assert result == 0, mode
    assert calls == ([ring] if mode in ("paired", "denied", "recovery") else []), (mode, calls)
    print(mode, "passed")
