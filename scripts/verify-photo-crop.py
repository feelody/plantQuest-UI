#!/usr/bin/env python3
"""Verify actual normalized crop math without UIKit, a device or a simulator."""
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parent.parent
source = (repo / 'PlantQuest/V6Rebuild/V6PhotoCropView.swift').read_text()
geometry = source[:source.index('/// The photo stays still')].replace('import UIKit\n', '').replace('import SwiftUI\n', '')
with tempfile.TemporaryDirectory(prefix='plantquest-crop-', dir='/private/tmp') as temporary:
    target = Path(temporary)
    (target / 'Geometry.swift').write_text(geometry)
    executable = target / 'check'
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '5', '-module-cache-path', str(target / 'modules'),
                    str(target / 'Geometry.swift'), str(repo / 'scripts/verify-photo-crop.swift'), '-o', str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
