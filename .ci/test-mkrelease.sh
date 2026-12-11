#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
fixture="${tmpdir}/fixture"
archive="${tmpdir}/manifest-regression.7z"
epoch=2000-01-01

mkdir -p "${fixture}/fonts-thai/TH Chara" "${fixture}/fonts-thai/FC-Luxurious" "${fixture}/fonts-thai/ภาษาไทย"
printf 'thai font fixture\n' >"${fixture}/fonts-thai/TH Chara/TH-Chara Font.ttf"
printf 'double space fixture\n' >"${fixture}/fonts-thai/FC-Luxurious/FC  Luxurious.otf"
printf 'unicode fixture\n' >"${fixture}/fonts-thai/ภาษาไทย/ตัวอย่าง ฟอนต์.otf"
printf 'punctuation fixture\n' >"${fixture}/fonts-thai/font (regular) [v2].otf"
printf 'leading dash fixture\n' >"${fixture}/fonts-thai/-leading-name.otf"

(
    cd "${fixture}"
    echo "7-Zip hash listing fixture:"
    7z -ba h .
    "${repo_root}/tools/mkrelease.sh" --epoch="${epoch}" --manifest=metadata/package.index "${archive}" .
)

python3 - "${archive}" <<'PY'
import subprocess
import sys
from pathlib import Path

archive = sys.argv[1]
listing = subprocess.check_output(["7z", "l", "-slt", archive], text=True)
entries = {
    (entry[2:] if entry.startswith("./") else entry)
    for line in listing.splitlines()
    if line.startswith("Path = ")
    for entry in [line.removeprefix("Path = ")]
}
entries.discard(str(Path(archive).resolve()))
expected = {
    "fonts-thai/TH Chara/TH-Chara Font.ttf",
    "fonts-thai/FC-Luxurious/FC  Luxurious.otf",
    "fonts-thai/ภาษาไทย/ตัวอย่าง ฟอนต์.otf",
    "fonts-thai/font (regular) [v2].otf",
    "fonts-thai/-leading-name.otf",
    "metadata/package.index",
}
missing = sorted(expected - entries)
if missing:
    raise SystemExit("Archive lost or corrupted paths: " + repr(missing))
if entries != expected:
    raise SystemExit("Unexpected archive entries: " + repr(sorted(entries - expected)))
index_text = subprocess.check_output(
    ["7z", "x", "-so", archive, "metadata/package.index"], text=True
)
index_entries = {
    line[2:] if line.startswith("./") else line
    for line in index_text.splitlines()
}
if not expected.issubset(index_entries):
    raise SystemExit("Internal package.index is incomplete: " + repr(sorted(expected - index_entries)))
print(f"Verified all {len(expected)} unusual filename fixtures and the embedded manifest.")
PY

# An unchanged archive must be recognized by the -slt manifest comparison.
touch -d "@946684800" "${archive}"
(
    cd "${fixture}"
    "${repo_root}/tools/mkrelease.sh" --epoch="${epoch}" --manifest=metadata/package.index "${archive}" .
)
if [[ "$(stat -c %Y "${archive}")" != "946684800" ]]; then
    echo "ERROR: unchanged archive was rebuilt instead of recognized as identical." >&2
    exit 1
fi

# Newline and edge-whitespace names cannot be represented safely in the
# line-based 7z/tar manifest; they must fail closed before archive creation.
printf 'invalid fixture\n' >"${fixture}/bad
name.ttf"
if output=$(
    cd "${fixture}"
    "${repo_root}/tools/mkrelease.sh" --epoch="${epoch}" "${tmpdir}/newline.tar.gz" . 2>&1
); then
    echo "ERROR: newline filename was not rejected." >&2
    exit 1
fi
grep -Fq "filename contains a line break" <<<"${output}" || {
    echo "ERROR: newline filename was not rejected by the preflight guard: ${output}" >&2
    exit 1
}
rm -f "${fixture}/bad
name.ttf"
printf 'invalid fixture\n' >"${fixture}/ leading-space.ttf"
if output=$(
    cd "${fixture}"
    "${repo_root}/tools/mkrelease.sh" --epoch="${epoch}" "${tmpdir}/whitespace.tar.gz" . 2>&1
); then
    echo "ERROR: leading-whitespace filename was not rejected." >&2
    exit 1
fi
grep -Fq "leading/trailing whitespace" <<<"${output}" || {
    echo "ERROR: whitespace filename was not rejected by the preflight guard: ${output}" >&2
    exit 1
}

echo "Release manifest regression tests passed."
