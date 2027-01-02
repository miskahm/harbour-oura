"""A fake BlueZ service on a private session bus, never the phone or system bus."""
import os
from pathlib import Path
import subprocess
import sys
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.bluez", bus=bus, do_not_queue=True)
adapter = "/org/bluez/hci1"
ring = adapter + "/dev_00_00_00_00_00_01"
service = "98ed0001-a541-11e4-b6a0-0002a5d5c51b"
calls = []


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
        if mode == "denied":
            raise dbus.exceptions.DBusException("denied", name="org.bluez.Error.NotAuthorized")


manager = Manager(name, "/")
controller = Adapter(name, adapter)
loop = GLib.MainLoop()


def finished():
    if child.poll() is None:
        return True
    loop.quit()
    return False


for mode in ("paired", "denied", "absent", "off", "wrong", "ambiguous", "keyOnly", "recovery"):
    calls.clear()
    env = dict(os.environ, DBUS_SYSTEM_BUS_ADDRESS=os.environ["DBUS_SESSION_BUS_ADDRESS"],
               OURA_TEST_BUS="1", XDG_DATA_HOME=str(Path(sys.argv[1]).parent / mode))
    child = subprocess.Popen([sys.argv[1], mode], env=env)
    GLib.timeout_add(25, finished)
    loop.run()
    assert child.returncode == 0, mode
    assert calls == ([ring] if mode in ("paired", "denied", "recovery") else []), (mode, calls)
    print(mode, "passed")
