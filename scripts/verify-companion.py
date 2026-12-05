#!/usr/bin/env python3
"""Compile actual companion policy and render its real SwiftUI layers, no simulator."""
from pathlib import Path
import re
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parent.parent
src = root / 'PlantQuest/V6Rebuild'
out = root / 'DesignAssets/Companion/previews'
out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix='plantquest-companion-', dir='/private/tmp') as path:
    temp = Path(path)
    avatar = (src / 'V6AvatarView.swift').read_text()
    crown = avatar[avatar.index('enum V6CompanionCrown:'):avatar.index('/// Avatar images')]
    (temp / 'Crown.swift').write_text('import Foundation\n' + crown)
    for name in ['V6CompanionInteraction.swift', 'V6CompanionArtMetrics.swift']:
        (temp / name).write_text((src / name).read_text())
    args = ['xcrun', 'swiftc', '-swift-version', '5', '-module-cache-path', '/private/tmp/plantquest-companion-modules']
    checker = temp / 'check'
    subprocess.run(args + [str(p) for p in temp.glob('*.swift')] + [str(root / 'scripts/verify-companion.swift'), '-o', str(checker)], check=True)
    subprocess.run([str(checker)], check=True)
    profile = (src / 'V6ProfileView.swift').read_text()
    style = profile[profile.index('enum V6ProfileStyle'):profile.index('/// Canonical My screen')]
    (temp / 'Domain.swift').write_text('import SwiftUI\n' + style + '''
final class V6ExperienceStore: ObservableObject {
    @Published var companionCrown = V6CompanionCrown.sprout
}
''')
    for name in ['V6CompanionArtwork.swift', 'V6GardenBackdrop.swift', 'V6InteractiveCompanion.swift']:
        code = (src / name).read_text()
        code = re.sub(r'Image\("([^"\n]+)"\)', r'Image(nsImage: qaAsset("\1"))', code)
        for expr in ['crown.asset', 'crown.asset + "Headwear"']:
            code = code.replace(f'Image({expr})', f'Image(nsImage: qaAsset({expr}))')
        (temp / name).write_text(code)
    renderer = temp / 'render'
    subprocess.run(args + [str(p) for p in temp.glob('*.swift')] + [str(root / 'scripts/render-companion.swift'), '-o', str(renderer)], check=True)
    subprocess.run([str(renderer), str(out), str(root)], check=True)

names = [p.name.removeprefix('V6Companion').removesuffix('.imageset') for p in sorted((root / 'PlantQuest/Assets.xcassets').glob('V6Companion*.imageset'))
         if 'Headwear' not in p.name and p.name not in ['V6CompanionContactShadow.imageset','V6CompanionBubbleTip.imageset']]
font = ImageFont.load_default(size=14)
for pose in ['standing', 'camera', 'doorway']:
    sheet = Image.new('RGB', (5 * 200, 5 * 260), '#FFF9ED')
    draw = ImageDraw.Draw(sheet)
    for i, name in enumerate(names):
        x, y = (i % 5) * 200, (i // 5) * 260
        source = out / f'{name[0].lower() + name[1:]}-{pose}.png'
        im = Image.open(source).convert('RGB'); im.thumbnail((180,220))
        sheet.paste(im, (x + 10, y + 20))
        draw.text((x + 10,y + 240), name, font=font, fill='#103D4B')
    sheet.save(out / f'{pose}-all-crowns.png')
keep = {f'{pose}-all-crowns.png' for pose in ['standing', 'camera', 'doorway']}
keep |= {'garden-phone-sprout.png', 'garden-phone-ginkgo.png'}
keep |= {f'bubble-{kind}.png' for kind in ['guidance', 'knowledge', 'affection']}
# Keep compact review artifacts in git; all other native renders are reproducible.
for file in out.glob('*.png'):
    if file.name not in keep:
        file.unlink()
print(out)
