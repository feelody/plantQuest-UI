#!/usr/bin/env python3
"""Compile actual CoreGraphics/ImageIO preprocessing on macOS; no app/device launch."""
from pathlib import Path
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parent.parent
with tempfile.TemporaryDirectory(prefix='plantquest-image-check.', dir='/private/tmp') as temporary:
    target = Path(temporary)
    source = (repo / 'PlantQuest/V6Rebuild/V6CoreMLRecognizer.swift').read_text()
    # Exclude actor/model inference; use the unchanged image implementation and error type.
    image = ('import Foundation\nimport CoreGraphics\nimport CoreVideo\nimport ImageIO\n'
             + source[source.index('nonisolated enum V6RecognitionError'):source.index('/// Serial actor')]
             + source[source.index('nonisolated enum V6ModelImage'):])
    (target / 'Image.swift').write_text(image)
    executable = target / 'check'
    subprocess.run(['xcrun', 'swiftc', '-O', '-swift-version', '5', '-module-cache-path', str(target / 'modules'),
                    str(repo / 'PlantQuest/V6Rebuild/V6RecognitionPolicy.swift'), str(target / 'Image.swift'),
                    str(repo / 'scripts/verify-image-preprocessing.swift'), '-o', str(executable)], check=True)
    if len(sys.argv) == 3 and sys.argv[1] == '--benchmark':
        subprocess.run(['/usr/bin/time', '-l', str(executable), str(repo), str(target), sys.argv[2]], check=True)
    else:
        subprocess.run([str(executable), str(repo), str(target), *sys.argv[1:]], check=True)
