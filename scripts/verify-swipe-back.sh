#!/bin/sh
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
verify_dir=$(mktemp -d /private/tmp/plantquest-swipe-check.XXXXXX)
trap 'rm -rf "$verify_dir"' EXIT
python3 - "$repo_dir" "$verify_dir" <<'PY'
from pathlib import Path
import sys
source=(Path(sys.argv[1])/'PlantQuest/V6Rebuild/V6Navigation.swift').read_text()
policy=source[source.index('nonisolated enum V6BackSwipePolicy'):source.index('private struct V6BackSwipeBridge')]
(Path(sys.argv[2])/'Policy.swift').write_text('import Foundation\n'+policy)
PY
xcrun swiftc -swift-version 5 -module-cache-path "$verify_dir/modules" "$verify_dir/Policy.swift" "$repo_dir/scripts/verify-swipe-back.swift" -o "$verify_dir/check"
"$verify_dir/check"
