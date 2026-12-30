"""PATH entry points for disposable Xcode test destinations on macOS."""

import json
import os
import re
import signal
import subprocess
import sys
import time
import uuid
from contextlib import ExitStack, contextmanager
from itertools import pairwise
from pathlib import Path

ACTIONS = {"test", "test-without-building"}
TOOLS = Path(sys.argv[1])
START_INTERVAL = float(sys.argv[2])
SIMSLIM, SLIM_PROFILE, CLONE_PREFIX = sys.argv[3:6]
STATE = Path.home() / ".local/state/ios-test"
TEMPLATES = STATE / "Templates"
PRIVATE = ("--set", TEMPLATES)
DEVICES = Path.home() / "Library/Developer/CoreSimulator/Devices"


def test_command(tool, args):
    if tool == "ios-test":
        tool = "xcodebuild"
        if not ACTIONS.intersection(args):
            args = ["test", *args]
        if "-destination" not in args:
            args = [*args, "-destination", "platform=iOS Simulator,name=iPhone 17 Pro"]
    prefix = [TOOLS / tool]
    if tool == "xcrun":
        if "xcodebuild" not in args:
            return prefix, args, False
        index = args.index("xcodebuild")
        options = args[:index]
        if any(arg in ("-f", "--find", "-find") for arg in options):
            return prefix, args, False
        prefix.extend(args[: index + 1])
        args = args[index + 1 :]
    # A target, scheme or directory called "test" isn't a test action.
    parameters = {
        "-scheme",
        "-target",
        "-project",
        "-workspace",
        "-configuration",
        "-testPlan",
        "-derivedDataPath",
        "-resultBundlePath",
        "-only-testing",
    }
    testing = any(
        arg in ACTIONS and (i == 0 or args[i - 1] not in parameters)
        for i, arg in enumerate(args)
    )
    runner = any(
        flag == "-xctestrun" and Path(path).name.startswith("AgentDeviceRunner.")
        for flag, path in pairwise(args)
    )
    return prefix, args, testing and not runner and "-enumerate-tests" not in args


def training_ui_shard(args):
    """Return arguments for one TrainingAI UI class on one device, or None."""
    if args.count("-destination") != 1 or args.count("-parallel-testing-enabled") > 1:
        return None

    selected = []
    result = []
    tokens = iter(args)
    for arg in tokens:
        if arg == "-parallel-testing-enabled":
            if next(tokens, "") not in ("YES", "NO"):
                return None
            result.extend((arg, "NO"))
        elif arg in (
            "-parallel-testing-worker-count",
            "-maximum-parallel-testing-workers",
        ):
            if not next(tokens, "").isdecimal():
                return None
        elif arg == "-only-testing":
            test = next(tokens, "")
            selected.append(test)
            result.extend((arg, test))
        elif arg.startswith("@"):
            return None  # A response file may select other classes.
        else:
            if arg.startswith("-only-testing:"):
                selected.append(arg.partition(":")[2])
            result.append(arg)

    if not selected or not all(
        re.fullmatch(r"TrainingAIUITests/TrainingAIUITests(?:/[^/]+)?", test)
        for test in selected
    ):
        return None
    # Xcode's parallel workers would clone away the per-device service settings.
    if "-parallel-testing-enabled" not in result:
        result.extend(("-parallel-testing-enabled", "NO"))
    return result


def simulator_env():
    return {k: v for k, v in os.environ.items() if not k.startswith("SIMCTL_CHILD_")}


def simctl(*args, fds=(), timeout=None):
    return subprocess.check_output(
        [TOOLS / "xcrun", "simctl", *args],
        text=True,
        pass_fds=fds,
        timeout=timeout,
        env=simulator_env(),
    ).strip()


def destinations(args):
    """Use only the requested device type and runtime. Never read its data path."""
    specs = {}
    for index, (flag, value) in enumerate(pairwise(args), 1):
        if flag != "-destination":
            continue
        spec = {
            k.strip(): v.strip()
            for part in value.split(",")
            for k, sep, v in [part.partition("=")]
            if sep
        }
        if spec.get("platform") == "iOS Simulator" or (
            "platform" not in spec and "id" in spec
        ):
            specs[index] = spec
    if not specs:
        return {}

    inventory = json.loads(simctl("list", "-j"))
    available = [
        (runtime, device)
        for runtime in inventory["runtimes"]
        if runtime["isAvailable"] and ".iOS-" in runtime["identifier"]
        for device in inventory["devices"].get(runtime["identifier"], [])
        if device["isAvailable"]
    ]
    result = {}
    for index, spec in specs.items():
        version = spec.get("OS", "latest")
        matches = set()
        for runtime, device in available:
            if version not in ("latest", runtime["version"]):
                continue
            if "id" in spec:
                if device["udid"].lower() != spec["id"].lower():
                    continue
            elif device["name"] != spec.get("name"):
                continue
            matches.add(
                (
                    tuple(map(int, runtime["version"].split("."))),
                    device["deviceTypeIdentifier"],
                    runtime["identifier"],
                    runtime["buildversion"],
                )
            )
        if not matches and "platform" not in spec:
            continue  # An id-only physical device or another platform.
        if not matches or spec.keys() - {"platform", "OS", "id", "name", "arch"}:
            raise ValueError("cannot resolve iOS simulator destination safely")
        newest, model, runtime, build = max(matches)
        if sum(m[0] == newest for m in matches) > 1:
            raise ValueError("ambiguous iOS simulator destination, specify an id")
        arch = ",arch=" + spec["arch"] if "arch" in spec else ""
        result[index] = (model, runtime, build, arch, newest)
    return result


def templates(runtime):
    devices = json.loads(simctl(*PRIVATE, "list", "devices", "-j"))["devices"]
    return {d["udid"]: d for d in devices.get(runtime, [])}


def settle(runtime, udid):
    # bootstatus can finish while iOS is still unpacking hundreds of MB of assets.
    # Give it up to a minute, stopping after three quiet 3-second intervals.
    previous = templates(runtime)[udid].get("dataPathSize")
    if previous is None:
        return
    quiet = 0
    for _ in range(20):
        time.sleep(3)
        size = templates(runtime)[udid]["dataPathSize"]
        quiet = quiet + 1 if abs(size - previous) < 4 * 1024**2 else 0
        if quiet == 3:
            return
        previous = size


def template(model, runtime, build):
    """Initialize once in a private device set, never used as a test destination."""
    TEMPLATES.mkdir(mode=0o700, exist_ok=True)
    record = STATE / f"{model}.{runtime}.template"
    fd = os.open(record, os.O_RDWR | os.O_CREAT | os.O_EXLOCK | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "r+") as receipt:
        saved = receipt.read().splitlines()
        if saved:
            for udid, d in templates(runtime).items():
                if d["name"] != saved[0] or d["deviceTypeIdentifier"] != model:
                    continue
                if len(saved) > 1 and saved[1] != udid:
                    continue
                if len(saved) > 1 and d["state"] != "Shutdown":
                    raise ValueError("private template is in use")
                if saved[2:] == [build, d.get("lastUsedAt", "-")] and d["isAvailable"]:
                    return udid
                # Incomplete setup, a runtime update or a later boot invalidates the copy.
                simctl(*PRIVATE, "delete", udid, fds=(fd,))
                break

        name = f"ios-base-{uuid.uuid4().hex}"
        receipt.seek(0)
        receipt.truncate()
        receipt.write(name + "\n")
        receipt.flush()
        udid = simctl(*PRIVATE, "create", name, model, runtime, fds=(fd,))
        try:
            simctl(*PRIVATE, "bootstatus", udid, "-b", fds=(fd,), timeout=240)
            settle(runtime, udid)
            simctl(*PRIVATE, "shutdown", udid, fds=(fd,))
        except BaseException:
            simctl(*PRIVATE, "delete", udid, fds=(fd,))
            raise
        # Publish only after a successful boot and shutdown.
        used = templates(runtime)[udid].get("lastUsedAt", "-")
        receipt.write(f"{udid}\n{build}\n{used}\n")
        return udid


def remove_slim_profile(udid):
    # SimSlim's per-UDID overrides live outside the deleted device's data folder.
    directory = f"/private/var/tmp/com.apple.CoreSimulator.SimDevice.{udid}"
    try:
        fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            os.unlink("disabled.plist", dir_fd=fd)
        finally:
            os.close(fd)
    except FileNotFoundError:
        pass


def cleanup(path, fd):
    # A crash during cloning can leave only the pre-registered random name.
    expected, _, profile = os.pread(fd, 64, 0).decode().partition("\n")
    devices = json.loads(simctl("list", "devices", "-j"))["devices"]
    matches = [
        d["udid"]
        for group in devices.values()
        for d in group
        if d["name"] == path.name and (not expected or d["udid"] == expected)
    ]
    if len(matches) > 1:
        raise ValueError("ambiguous temporary simulator ownership")
    if matches:
        udid = str(uuid.UUID(matches[0])).upper()
        simctl("delete", udid)
        if profile == "simslim":
            remove_slim_profile(udid)
    path.unlink()


def reclaim():
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    for path in STATE.glob(f"{CLONE_PREFIX}*"):
        if not re.fullmatch(re.escape(CLONE_PREFIX) + "[0-9a-f]{32}", path.name):
            continue
        try:
            fd = os.open(
                path, os.O_RDONLY | os.O_EXLOCK | os.O_NONBLOCK | os.O_NOFOLLOW
            )
        except (BlockingIOError, FileNotFoundError):
            continue  # Another invocation is using or has just removed this device.
        with os.fdopen(fd, "rb"):
            cleanup(path, fd)


@contextmanager
def temporary_device(source):
    path = STATE / f"{CLONE_PREFIX}{uuid.uuid4().hex}"
    # Darwin's O_EXLOCK acquires a per-device lock as the file is opened.
    fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_EXLOCK, 0o600)
    with os.fdopen(fd, "r+b"):
        try:
            udid = simctl(*PRIVATE, "clone", source, path.name, DEVICES, fds=(fd,))
            os.write(fd, udid.encode())
            yield udid, fd
        finally:
            cleanup(path, fd)


def stagger_launch():
    """Space independent simulator test starts without locking the test run."""
    fd = os.open(
        STATE / "last-launch",
        os.O_RDWR | os.O_CREAT | os.O_EXLOCK | os.O_NOFOLLOW,
        0o600,
    )
    with os.fdopen(fd, "r+") as stamp:
        previous = stamp.read()
        if previous.isdecimal():
            elapsed = (time.monotonic_ns() - int(previous)) / 1e9
            # Ignore timestamps from before a reboot.
            if 0 <= elapsed < START_INTERVAL:
                time.sleep(START_INTERVAL - elapsed)
        stamp.seek(0)
        stamp.write(str(time.monotonic_ns()))
        stamp.truncate()


def run(prefix, args, targets, *, training_ui):
    interrupted = 0
    preparing = False
    child = None

    def stop(signum, frame):
        nonlocal interrupted
        interrupted = signum
        if preparing:
            raise SystemExit(128 + signum)
        if child is not None and child.returncode is None:
            try:
                os.kill(child.pid, signum)
            except ProcessLookupError:
                pass

    for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, stop)

    reclaim()
    with ExitStack() as stack:
        fds = []
        slim_udid = None
        for index, (model, runtime, build, arch, version) in targets.items():
            if interrupted:
                return 128 + interrupted
            preparing = True
            source = template(model, runtime, build)
            preparing = False
            udid, fd = stack.enter_context(temporary_device(source))
            fds.append(fd)
            args[index] = f"platform=iOS Simulator,id={udid}{arch}"
            if training_ui and version >= (18, 5):
                slim_udid = udid
                os.write(fd, b"\nsimslim")
        preparing = True
        if interrupted:
            return 128 + interrupted
        stagger_launch()
        if slim_udid:
            subprocess.run(
                [SIMSLIM, "on", slim_udid, "--profile", SLIM_PROFILE],
                env=simulator_env(),
                pass_fds=fds,
                check=True,
                timeout=240,
                stdout=sys.stderr,
            )
        preparing = False
        # Inherited locks protect an active xcodebuild even if its parent is killed.
        child = subprocess.Popen([*prefix, *args], pass_fds=fds)
        if interrupted:
            stop(interrupted, None)
        status = child.wait()
    if interrupted:
        return 128 + interrupted
    return status if status >= 0 else 128 - status


def main(tool, args):
    prefix, args, testing = test_command(tool, args)
    if testing and os.environ.get("IOS_TEST_ISOLATION") != "0":
        shard = training_ui_shard(args)
        test_args = shard if shard is not None else args
        targets = destinations(test_args)
        if targets:
            return run(prefix, test_args, targets, training_ui=shard is not None)
    os.execv(prefix[0], [*prefix, *args])


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[6], sys.argv[7:]))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"ios-test: {error}")
