#!/bin/sh
# Checks the shared files and the measuring files, then runs the tests of both packages.
set -e
cd "$(dirname "$0")/.."
# The files taken from the shared repository are the ones shared.json records.
python3 scripts/shared_files.py check
# The files that measure are the ones measurement.json records, and the
# measurement version in the code is the one it names.
python3 scripts/measurement.py check
# The release files name commits whose code has their versions.
python3 scripts/release.py check
(cd OpenTestsKit && swift test)
(cd TMTCore && swift test)
