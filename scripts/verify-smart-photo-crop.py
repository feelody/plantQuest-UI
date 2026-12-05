#!/usr/bin/env python3
"""Verify the shipped crop selection policy on Mac without running Vision or a simulator."""
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parent.parent
source = (repo / 'PlantQuest/V6Rebuild/V6SmartPhotoCrop.swift').read_text()
source = source.replace('import UIKit', 'import CoreVideo\nimport ImageIO')
source = source.replace('nonisolated enum', 'enum')
source = source[:source.index('    static func analyze')] + source[source.index('    private static func detect'):]
source = source[:source.index('    private static func exifOrientation')] + '}\n'
with tempfile.TemporaryDirectory(prefix='plantquest-smart-crop-', dir='/private/tmp') as temporary:
    target = Path(temporary)
    (target / 'SmartCrop.swift').write_text(source)
    executable = target / 'check'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(target / 'modules'),
                    str(target / 'SmartCrop.swift'), str(repo / 'scripts/verify-smart-photo-crop.swift'),
                    '-o', str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
