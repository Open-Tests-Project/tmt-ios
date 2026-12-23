#!/bin/sh
# Checks the shared files, then runs the tests of both packages.
set -e
cd "$(dirname "$0")/.."
# The files taken from the shared repository are the ones shared.json records.
python3 scripts/shared_files.py check
(cd OpenTestsKit && swift test)
(cd TMTCore && swift test)
