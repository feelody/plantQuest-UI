#!/bin/sh
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
verify_dir=$(mktemp -d /private/tmp/plantquest-content-check.XXXXXX)
trap 'rm -rf "$verify_dir"' EXIT
xcrun swiftc -module-cache-path "$verify_dir/modules" -swift-version 5 "$repo_dir/PlantQuest/V6Rebuild/V6ContentCatalog.swift" "$repo_dir/PlantQuest/V6Rebuild/V6TaskEngine.swift" "$repo_dir/PlantQuest/V6Rebuild/V6ObservationRhythm.swift" "$repo_dir/PlantQuest/V6Rebuild/V6ObservationWeather.swift" "$repo_dir/PlantQuest/V6Rebuild/V6PlantState.swift" "$repo_dir/scripts/verify-local-content.swift" -o "$verify_dir/check"
"$verify_dir/check" "$repo_dir"
