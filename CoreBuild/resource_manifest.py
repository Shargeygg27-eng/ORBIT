import pathlib, hashlib, json, sys
root = pathlib.Path(sys.argv[1])
names = ["OrbitEarthDay.jpg","OrbitEarthNight.jpg","geoip.dat","geosite.dat","orbit-geo-catalog.json"]
if (root/"OrbitCloudAlpha.png").is_file(): names.append("OrbitCloudAlpha.png")
manifest = {name: hashlib.sha256((root/name).read_bytes()).hexdigest() for name in names}
(root/"orbit-resource-integrity.json").write_text(json.dumps(manifest,sort_keys=True))
