import json
import os
import sys
import time
import uuid
from itertools import pairwise
from pathlib import Path


def save(path, device):
    staging = path.with_suffix(".tmp")
    staging.write_text(json.dumps(device))
    staging.replace(path)


args = sys.argv[1:]
tool = Path(sys.argv[0]).name
home = Path.home()
if os.getenv("REPORT_CACHE"):
    print(json.dumps({key: os.getenv(key) for key in os.environ["REPORT_CACHE"].split()}))
    sys.exit(0)

if tool == "simslim":
    action, udid, flag, profile = args
    assert (action, flag) == ("on", "--profile")
    path = home / f"{udid}.device"
    record = json.loads(path.read_text())
    assert "source" in record and "slim" not in record
    assert record["state"] == "Shutdown" and not record.get("used")
    assert not any(k.startswith("SIMCTL_CHILD_") for k in os.environ)
    if os.getenv("FAIL_SLIM"):
        sys.exit(1)
    save(path, dict(record, slim=json.loads(Path(profile).read_text()), state="Booted"))
elif tool == "xcrun" and args[0] == "simctl":
    store = home
    if args[1] == "--set":
        store = Path(args[2])
        assert store == home / ".local/state/ios-test/Templates"
        args = args[2:]
    action, *params = args[1:]
    if action == "list":
        runtimes = []
        devices = {}
        records = []
        for path in store.glob("*.device"):
            try:
                records.append(json.loads(path.read_text()))
            except FileNotFoundError:
                continue  # A concurrent run just deleted its clone.
        for version in ("18.2", "26.5"):
            runtime = "com.apple.CoreSimulator.SimRuntime.iOS-" + version.replace(
                ".", "-"
            )
            runtimes.append(
                {
                    "identifier": runtime,
                    "version": version,
                    "isAvailable": True,
                    "buildversion": os.getenv("BUILD", "original"),
                }
            )
            devices[runtime] = [d for d in records if d["runtime"] == runtime]
        print(json.dumps({"runtimes": runtimes, "devices": devices}))
    elif action == "create":
        assert store != home
        name, model, runtime = params
        udid = str(uuid.uuid4()).upper()
        save(
            store / f"{udid}.device",
            {
                "name": name,
                "deviceTypeIdentifier": model,
                "runtime": runtime,
                "udid": udid,
                "isAvailable": True,
                "state": "Shutdown",
            },
        )
        print(udid)
    elif action in ("bootstatus", "shutdown", "clone"):
        assert store != home
        path = store / f"{params[0]}.device"
        record = json.loads(path.read_text())
        if action == "bootstatus":
            assert params[1:] == ["-b"] and record["state"] == "Shutdown"
            assert "ready" not in record
            if os.getenv("FAIL_BOOT"):
                sys.exit(1)
            time.sleep(0.1)
            record.update(state="Booted", ready=True)
        elif action == "shutdown":
            assert record["state"] == "Booted"
            record.update(state="Shutdown")
        else:
            source, name, destination = params
            assert Path(destination) == home / "Library/Developer/CoreSimulator/Devices"
            assert record["state"] == "Shutdown" and record["ready"]
            udid = str(uuid.uuid4()).upper()
            path = home / f"{udid}.device"
            record.update(name=name, udid=udid, source=source)
            print(udid)
        save(path, record)
    elif action == "delete":
        (udid,) = params
        (store / f"{udid}.device").unlink()
    else:
        raise AssertionError(args)
else:
    targets = []
    for key, value in pairwise(args):
        if key == "-destination" and value.startswith("platform=iOS Simulator,id="):
            udid = value.partition("id=")[2].partition(",")[0]
            path = home / f"{udid}.device"
            device = json.loads(path.read_text())
            if "source" in device:
                assert not device.get("used")
                save(path, dict(device, used=True))
                device["started"] = time.monotonic()
            targets.append(device)
    print(json.dumps([tool, args, targets]), flush=True)
    if os.getenv("HOLD"):
        while not (home / "release").exists():
            time.sleep(0.02)
    sys.exit(int(os.getenv("STATUS", "0")))
