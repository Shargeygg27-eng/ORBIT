#!/usr/bin/env python3
import pathlib, plistlib, zipfile, sys, hashlib, re
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p) as z:
    assert z.testzip() is None
    names=set(z.namelist())
    app="Payload/ORBIT.app/"
    ext=app+"PlugIns/OrbitTunnel.appex/"
    for name in [app+"ORBIT",app+"Info.plist",ext+"OrbitTunnel",ext+"Info.plist",app+"OrbitEarthDay.jpg",app+"OrbitEarthNight.jpg"]:
        assert name in names,name
    for root in [app,ext]:
        for file in ["geoip.dat","geosite.dat","orbit-geo-catalog.json"]:
            assert root+file in names,root+file
    a=plistlib.loads(z.read(app+"Info.plist"))
    e=plistlib.loads(z.read(ext+"Info.plist"))
    assert e["CFBundleIdentifier"].startswith(a["CFBundleIdentifier"]+".")
    assert e["NSExtension"]["NSExtensionPointIdentifier"]=="com.apple.networkextension.packet-tunnel"
    assert a["MinimumOSVersion"].startswith("17.")
    assert a.get("NSFaceIDUsageDescription")
    assert a.get("CFBundleShortVersionString") == e.get("CFBundleShortVersionString") == "1.0.0"
    assert a.get("OrbitFerrumVersion") == "0.10.1"
    project = (pathlib.Path(__file__).resolve().parent.parent / "project.yml").read_text()
    versions = re.findall(r"^\s*CURRENT_PROJECT_VERSION:\s*['\"]?([0-9.]+)['\"]?\s*$", project, re.MULTILINE)
    assert len(versions) == 1, "Expected exactly one project build version"
    expected = versions[0]
    assert a.get("CFBundleVersion") == e.get("CFBundleVersion") == expected, (
        f"Expected build {expected}; app={a.get('CFBundleVersion')}, extension={e.get('CFBundleVersion')}"
    )
    print("Verified build:", expected)
    if len(sys.argv) > 2:
        assert a.get("OrbitSourceRevision") == sys.argv[2]
    print("Source revision:", a.get("OrbitSourceRevision"))
    import json
    integrity = json.loads(z.read(app+"orbit-resource-integrity.json"))
    for name, digest in integrity.items(): assert hashlib.sha256(z.read(app+name)).hexdigest()==digest, name
    print("Cloud layer:", app+"OrbitCloudAlpha.png" in names)
    print("IPA layout, metadata and ZIP integrity verified.")
print("SHA256:",hashlib.sha256(p.read_bytes()).hexdigest())
