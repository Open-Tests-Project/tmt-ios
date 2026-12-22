#!/bin/sh
# Runs the tests of both packages.
set -e
cd "$(dirname "$0")/.."
(cd OpenTestsKit && swift test)
(cd TMTCore && swift test)
