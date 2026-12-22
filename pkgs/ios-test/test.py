"""Black-box checks against fake Xcode tools. No simulator required."""

import json
import os
import signal
import subprocess
import sys
import uuid
from concurrent.futures import ThreadPoolExecutor
from itertools import pairwise
from pathlib import Path

bin_dir = Path(sys.argv[1])
home = Path.home()
state = home / ".local/state/ios-test"
templates = state / "Templates"
name = "platform=iOS Simulator,name=iPhone 17 Pro"
model = "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
runtime = "com.apple.CoreSimulator.SimRuntime.iOS-"
devices = {}


def existing(label, version="26-5"):
    udid = str(uuid.uuid4()).upper()
    path = home / f"{udid}.device"
    devices[path] = json.dumps(
        {
            "name": label,
            "deviceTypeIdentifier": model,
            "runtime": runtime + version,
            "udid": udid,
            "isAvailable": True,
        }
    )
    path.write_text(devices[path])
    return udid


def check(tool, *args, status=0, **env):
    result = subprocess.run(
        [bin_dir / tool, *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        env=dict(os.environ, STATUS=str(status), **env),
        timeout=15,
    )
    assert result.returncode == status, result
    actual_tool, actual, targets = json.loads(result.stdout)
    assert actual_tool == ("xcodebuild" if tool == "ios-test" else tool)
    return actual, targets


def check_setup_failure(*args, **env):
    failed = subprocess.run(
        [bin_dir / "ios-test", *args],
        check=False,
        capture_output=True,
        env=dict(os.environ, **env),
        timeout=15,
    )
    assert (
        failed.returncode and not failed.stdout and not list(state.glob("ios-test-*"))
    )


def cache_settings(tool, *args, **overrides):
    keys = [
        "COMPILATION_CACHE_ENABLE_CACHING_DEFAULT",
        "SWIFT_ENABLE_PREFIX_MAPPING",
        "SWIFT_ENABLE_PROJECT_PREFIX_MAPPING",
        "CLANG_ENABLE_PREFIX_MAPPING",
        "CLANG_ENABLE_PROJECT_PREFIX_MAPPING",
        "XCODE_XCCONFIG_FILE",
    ]
    env = {k: v for k, v in os.environ.items() if k not in keys}
    env.update(REPORT_CACHE=" ".join(keys), **overrides)
    return json.loads(subprocess.check_output([bin_dir / tool, *args], env=env))


cache = cache_settings("xcodebuild", "build")
assert cache == cache_settings("xcrun", "--sdk", "iphoneos", "xcodebuild", "archive")
assert cache == cache_settings("ios-test", "-destination", "platform=macOS")
mapping = Path(cache.pop("XCODE_XCCONFIG_FILE")).read_text()
assert all(value == "YES" for value in cache.values())
workspace = '$(inherited) "$(WORKSPACE_DIR:dir:standardizepath)=/^wt"'
for compiler in ("CLANG", "SWIFT"):
    assert f"{compiler}_OTHER_PREFIX_MAPPINGS = {workspace}" in mapping
override = cache_settings(
    "xcodebuild",
    "build",
    XCODE_XCCONFIG_FILE="my config.xcconfig",
    COMPILATION_CACHE_ENABLE_CACHING_DEFAULT="NO",
)
assert override["XCODE_XCCONFIG_FILE"] == "my config.xcconfig"
assert override["COMPILATION_CACHE_ENABLE_CACHING_DEFAULT"] == "NO"
assert not any(cache_settings("xcrun", "swift", "test").values())


base = existing("iPhone 17 Pro")
existing("iPhone 17 Pro", "18-2")
existing("ios-test-" + uuid.uuid4().hex)  # Name alone never authorizes deletion.
by_id = "platform=iOS Simulator,id=" + base
prefix = ["--sdk", "iphonesimulator", "xcodebuild", "test-without-building"]
parallel = ["-parallel-testing-enabled", "YES", "-parallel-testing-worker-count", "2"]
suite = "TrainingAIUITests/TrainingAIUITests"
one = f"-only-testing:{suite}/testOne"

for tool, args in [
    ("xcodebuild", ["build-for-testing", "-destination", name]),
    ("xcodebuild", ["-scheme", "test", "build", "-destination", name]),
    ("xcodebuild", ["test", "-destination", "platform=macOS"]),
    ("xcodebuild", ["test", "-destination", "id=" + str(uuid.uuid4())]),
    (
        "xcodebuild",
        [
            "test-without-building",
            "-xctestrun",
            "/a/AgentDeviceRunner.env.session-X.xctestrun",
            "-destination",
            by_id,
        ],
    ),
    ("xcrun", ["--find", "xcodebuild"]),
    ("xcrun", ["swift", "test"]),
]:
    assert check(tool, *args)[0] == args
unmanaged = ["test", "-destination", name, *parallel, one]
assert check("xcodebuild", *unmanaged, IOS_TEST_ISOLATION="0") == (unmanaged, [])
assert not state.exists()

# Concurrent shards share setup, with distinct devices and no nested workers.
shard_args = [*prefix, *parallel, "-destination", name]
with ThreadPoolExecutor() as pool:
    jobs = [
        pool.submit(check, "xcrun", *shard_args, f"-only-testing:{suite}/test{i}")
        for i in range(4)
    ]
targets = []
for i, job in enumerate(jobs):
    actual, (target,) = job.result()
    assert target["state"] == "Booted" and "slim" in target
    targets.append(target)
    assert actual == [
        *prefix,
        "-parallel-testing-enabled",
        "NO",
        "-destination",
        "platform=iOS Simulator,id=" + target["udid"],
        f"-only-testing:{suite}/test{i}",
    ]
assert len({t["udid"] for t in targets}) == len(jobs)
starts = sorted(t["started"] for t in targets)
assert all(b - a >= 0.2 for a, b in pairwise(starts)), starts
(source_id,) = {t["source"] for t in targets}
source = templates / (source_id + ".device")
pristine = source.read_text()
assert list(templates.glob("*.device")) == [source]

flags = [
    "-parallel-testing-enabled",
    "YES",
    "-parallel-testing-worker-count",
    "8",
    "-only-testing:UITests/Suite/testOne",
    "-resultBundlePath",
    "a b.xcresult",
]
actual, (first,) = check("xcodebuild", "test", "-destination", name, *flags, status=65)
assert actual == [
    "test",
    "-destination",
    "platform=iOS Simulator,id=" + first["udid"],
    *flags,
]
assert first["udid"] != base and first["runtime"] == runtime + "26-5"
assert first["deviceTypeIdentifier"] == model
assert first["source"] == source_id
assert "slim" not in first
assert set(home.glob("*.device")) == devices.keys()

two = ["-only-testing", f"{suite}/testTwo"]
actual, _ = check("ios-test", one, *parallel, *two)
assert actual[1:-2] == [one, "-parallel-testing-enabled", "NO", *two]
actual, _ = check(
    "ios-test",
    "-only-testing",
    suite,
    "-parallel-testing-enabled",
    "YES",
    "-maximum-parallel-testing-workers",
    "3",
)
assert actual[1:-2] == ["-only-testing", suite, "-parallel-testing-enabled", "NO"]
for selection in [
    [],
    ["-only-testing:TrainingAIUITests"],
    ["-only-testing:TrainingAITests"],
    [one, "-only-testing:TrainingAIUITests/Other/testTwo"],
    [one, "-only-testing", "@other-tests.txt"],
    [one, "-destination", "platform=macOS"],
]:
    actual, devices_used = check(
        "xcodebuild", "test", "-destination", name, *parallel, *selection
    )
    assert actual[3:] == [*parallel, *selection]
    assert all("slim" not in d for d in devices_used)

# Xcode must exercise the profiled destination even if the scheme enables workers.
for options in ([], ["-parallel-testing-enabled", "NO"]):
    actual, (device,) = check("ios-test", one, *options, SIMCTL_CHILD_EXAMPLE="1")
    assert ("-parallel-testing-enabled", "NO") in pairwise(actual)
    profile = device["slim"]
    assert {"health", "apps", "store"} <= set(profile["except"])
    assert not {"photos", "widgets"}.intersection(profile["except"])
    assert {"com.apple.assetsd", "com.apple.liveactivitiesd"} <= set(profile["keep"])
    assert not {
        "com.apple." + label
        for label in (
            "mediaanalysisd",
            "mediaanalysisd.service",
            "PosterBoard",
            "chronod",
        )
    }.intersection(profile["keep"])

_, (legacy,) = check("ios-test", one, "-destination", name + ",OS=18.2")
assert "slim" not in legacy
check_setup_failure(one, FAIL_SLIM="1")

actual, (a, b) = check(
    "xcrun",
    *prefix,
    "-destination",
    name + ",OS=18.2,arch=arm64",
    "-destination",
    "id=" + base,
    "-parallel-testing-enabled",
    "NO",
)
assert actual[: len(prefix)] == prefix and actual[-2:] == [
    "-parallel-testing-enabled",
    "NO",
]
assert a["runtime"] == runtime + "18-2" and actual[len(prefix) + 1].endswith(
    ",arch=arm64"
)
assert b["runtime"] == runtime + "26-5" and b["udid"] != base
assert a["source"] != b["source"] == source_id
assert set(home.glob("*.device")) == devices.keys()

# Two jobs can overlap. A killed parent leaves a protected device until its child exits.
for sig in (signal.SIGTERM, signal.SIGKILL):
    with subprocess.Popen(
        [bin_dir / "xcodebuild", "test", "-destination", by_id],
        env=dict(os.environ, HOLD="1"),
        stdout=subprocess.PIPE,
        text=True,
    ) as job:
        _, _, (active,) = json.loads(job.stdout.readline())
        path = home / (active["udid"] + ".device")
        if sig == signal.SIGKILL:
            job.kill()
            job.wait(timeout=10)
        try:
            # Only the device lock should remain held during the test.
            _, (other,) = check("ios-test")
            assert other["udid"] != active["udid"] and path.exists()
        finally:
            if sig == signal.SIGTERM:
                job.terminate()
                job.wait(timeout=10)
            else:
                (home / "release").touch()
        if sig == signal.SIGTERM:
            assert job.returncode == 143 and not path.exists()
        else:
            assert job.stdout.read() == ""
            assert path.exists()
            check("ios-test")
            assert not path.exists()

assert not list(state.glob("ios-test-*"))
assert source.read_text() == pristine

# A manually booted template and a runtime replacement must invalidate the seed.
source.write_text(json.dumps(dict(json.loads(pristine), lastUsedAt="later")))
_, (rebuilt,) = check("ios-test")
assert rebuilt["source"] != source_id and not source.exists()
_, (updated,) = check("ios-test", BUILD="updated")
assert updated["source"] != rebuilt["source"]
assert not (templates / (rebuilt["source"] + ".device")).exists()

# A missing template and an interrupted setup are recoverable.
(templates / (updated["source"] + ".device")).unlink()
check_setup_failure(FAIL_BOOT="1")
assert len(list(templates.glob("*.device"))) == 1
_, (restored,) = check("ios-test")
assert restored["source"] != updated["source"]
assert len(list(templates.glob("*.device"))) == 2
assert {p: p.read_text() for p in home.glob("*.device")} == devices
