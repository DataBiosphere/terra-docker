"""Checks that the image directories, config/conf.json, build_all.sh and the publish workflow agree.

Run from the repo root: python3 scripts/check_config.py
"""
import json
import os
import re
import sys

CONF = "config/conf.json"
BUILD_ALL = "build_all.sh"
PUBLISH = ".github/workflows/publish.yml"


def image_dirs():
  return sorted(d for d in os.listdir(".") if os.path.isfile(os.path.join(d, "Dockerfile")))


def build_all_images():
  match = re.search(r"^images=\(([^)]*)\)", open(BUILD_ALL).read(), re.M)
  return re.findall(r'"([^"]+)"', match.group(1)) if match else []


def publish_options():
  # The options of the workflow_dispatch "image" input: the "- name" lines after "options:".
  match = re.search(r"^( *)options:\n((?:\1  - .+\n)+)", open(PUBLISH).read(), re.M)
  return re.findall(r"- (\S+)", match.group(2)) if match else []


def main():
  errors = []
  dirs = image_dirs()
  names = [image["name"] for image in json.load(open(CONF))["image_data"]]

  duplicates = sorted({n for n in names if names.count(n) > 1})
  if duplicates:
    errors.append(f"{CONF} has duplicate entries: {duplicates}")

  missing_conf = [d for d in dirs if d not in names]
  if missing_conf:
    errors.append(f"image directories with no {CONF} entry: {missing_conf}")

  build_all = build_all_images()
  if sorted(build_all) != dirs:
    errors.append(f"{BUILD_ALL} builds {build_all}, but the image directories are {dirs}")
  if build_all and build_all[0] != "terra-core":
    errors.append(f"{BUILD_ALL} must build terra-core first, because the other images use it")

  options = publish_options()
  if sorted(options) != dirs:
    errors.append(f"{PUBLISH} offers {options}, but the image directories are {dirs}")

  for error in errors:
    print(f"ERROR: {error}")
  if errors:
    sys.exit(1)
  print(f"OK: {', '.join(dirs)}")


if __name__ == "__main__":
  main()
