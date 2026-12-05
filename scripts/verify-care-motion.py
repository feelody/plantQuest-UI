#!/usr/bin/env python3
"""Compile actual care tracks and Canvas on macOS. No simulator or device."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parent.parent
src = root / 'PlantQuest/V6Rebuild'
stub = '''import SwiftUI
struct V6GardenObject { let id: UUID; let root: CGPoint }
enum V6GardenProjection {
    static func scale(in size: CGSize) -> CGFloat { size.width / 440 * 1.5 }
    static func point(for object: V6GardenObject, in size: CGSize) -> CGPoint { object.root }
}
'''
with tempfile.TemporaryDirectory(prefix='plantquest-care-', dir='/private/tmp') as path:
    target = Path(path)
    (target / 'Domain.swift').write_text(stub)
    for name in ['V6CareMotion.swift', 'V6CareMotionTracks.swift']:
        (target / name).write_text((src / name).read_text())
    args = ['xcrun', 'swiftc', '-swift-version', '5', '-module-cache-path', '/private/tmp/plantquest-care-modules']
    state = root / 'scripts/verify-care-motion.swift'
    executable = target / 'check'
    subprocess.run(args + [str(p) for p in sorted(target.glob('*.swift'))] + [str(state), '-o', str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
    rendering = (src / 'V6CareEffectsFrame.swift').read_text()
    rendering = rendering.replace('Image(asset)', 'Image(nsImage: qaAsset(asset))')
    for name in ['V6CareWateringCan', 'V6Care17Fertilizer']:
        rendering = rendering.replace(f'Image("{name}")', f'Image(nsImage: qaAsset("{name}"))')
    (target / 'V6CareEffectsFrame.swift').write_text(rendering)
    renderer = target / 'render'
    subprocess.run(args + [str(p) for p in sorted(target.glob('*.swift'))] + [str(root / 'scripts/render-care-motion.swift'), '-o', str(renderer)], check=True)
    subprocess.run([str(renderer), str(root), str(root / 'DesignAssets/CareMotion/previews')], check=True)

# Assemble labels outside SwiftUI's headless text rendering; every tile below
# remains the actual native Canvas export, without editing its scene pixels.
from PIL import Image, ImageDraw, ImageFont
out = root / 'DesignAssets/CareMotion/previews'
for kind, times in [('water', [0,80,200,360,480,600]), ('fertilizer', [0,70,160,280,400,500])]:
    sheet = Image.new('RGB', (1396, 656), 'white')
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=17)
    for index, ms in enumerate(times):
        x, y = 20 + (index % 3) * 458, 20 + (index // 3) * 318
        draw.text((x, y), f'{kind} · {ms} ms', font=font, fill='black')
        sheet.paste(Image.open(out / f'{kind}-{ms}.png').convert('RGB'), (x, y + 28))
    sheet.save(out / f'{kind}-six-frames.png')
