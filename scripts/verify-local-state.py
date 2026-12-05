#!/usr/bin/env python3
"""Run actual store logic on macOS, without a simulator, app host or UIKit.

Copy unmodified state sources plus the data portions of mixed UI/data files.
Only the unused UIImage avatar payload becomes Data. The optional --render-digging
mode renders actual SwiftUI Canvas frames on macOS with file-based asset resolution.
No simulator or device is launched. Prefix anchors fail loudly if moved.
"""
from pathlib import Path
import argparse
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parent.parent
source = repo / 'PlantQuest/V6Rebuild'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--render-digging', action='store_true')
parser.add_argument('--garden-visibility', action='store_true', help='Render planted objects against actual soil at negative and positive grid coordinates')
parser.add_argument('--garden-grid', action='store_true', help='Verify expanded playable cells and render the actual uniform grid without a simulator')
parser.add_argument('--digging', action='store_true', help='Verify dig timeline and separate paving commands')
parser.add_argument('--revisit', action='store_true', help='Verify revisit plant selection and persistence')
parser.add_argument('--onboarding', action='store_true', help='Verify competition city and teaching persistence')
parser.add_argument('--shop', action='store_true', help='Verify bird shop gates and persistent furniture guidance')
parser.add_argument('--badge-wall', action='store_true', help='Verify all earned badges can be saved and restored on the wall')
parser.add_argument('--harvest', action='store_true', help='Verify seasonal harvest, merchant exchange and collision rules')
parser.add_argument('--competition', action='store_true', help='Verify competition persistence, clock and isolation')
parser.add_argument('--seasons', action='store_true', help='Verify solar-term seasons and competition clock isolation')
parser.add_argument('--audit-fixes', action='store_true', help='Verify regressions found by the code rescan')
parser.add_argument('--state-model', action='store_true', help='Verify optional state model contracts, missing artifacts and archive integration')
parser.add_argument('--phenology', action='store_true', help='Verify continuous forecasts, weather and invitation recalibration')
parser.add_argument('--rhythm', action='store_true', help='Verify observation scheduling and city settings')
parser.add_argument('--twin-observation', action='store_true', help='Verify topic availability, recommended dates and render twin observation sections without a simulator')
parser.add_argument('--archive-links', action='store_true', help='Verify cherry/maple recognition to archive integration')
parser.add_argument('--initial-state', action='store_true', help='Verify user-confirmed initial state and source history')
parser.add_argument('--outbox', action='store_true', help='Verify offline edits, request compaction and acknowledgement rebasing')
parser.add_argument('--cloud', action='store_true', help='Verify cloud account isolation, durable queue and API decoding')
args = parser.parse_args()
with tempfile.TemporaryDirectory(prefix='plantquest-state-check.', dir='/private/tmp') as temporary:
    target = Path(temporary)
    for name in ['V6ExperienceStore.swift', 'V6InitialPlantState.swift', 'V6GardenLayout.swift', 'V6HarvestPolicy.swift', 'V6DigMotion.swift', 'V6ProgressionPolicy.swift', 'V6CompetitionPolicy.swift',
                 'V6ContentCatalog.swift', 'V6TaskEngine.swift', 'V6TaskProgress.swift', 'V6FurnitureExperiencePolicy.swift', 'V6ObservationRhythm.swift', 'V6ObservationWeather.swift',
                 'V6PlantState.swift', 'V6PhenologyCalibration.swift', 'V6PlantStateRecognizer.swift', 'V6CoreMLRecognizer.swift',
                 'V6CloudAccount.swift', 'V6CloudSync.swift', 'V6DesignedSpecies.swift', 'V6RecognitionPolicy.swift', 'V6PhotoFiles.swift', 'V6GardenSeason.swift']:
        shutil.copy2(source / name, target / name)
    if args.audit_fixes:
        for name in ['V6CoreMLRecognizer.swift', 'V6ExampleRecognizer.swift']:
            shutil.copy2(source / name, target / name)
        shutil.copy2(repo / 'PlantQuest/Models/recognition-contract.json', target / 'recognition-contract.json')
    if args.archive_links:
        shutil.copy2(repo / 'PlantQuest/Models/recognition-contract.json', target / 'recognition-contract.json')
    def read(name):
        return (source / name).read_text()
    def write(name, contents):
        (target / name).write_text(contents)
    storage = read('V6Recognition.swift').replace('import UIKit', 'typealias UIImage = Data\nextension Data { func jpegData(compressionQuality: Double) -> Data? { self } }')
    write('PhotoStorage.swift', storage)
    entry = read('V6EntryView.swift')
    write('Authentication.swift', entry[:entry.index('struct V6EntryView: View')])
    demo = read('V6DemoTwoGarden.swift')
    write('DemoData.swift', demo[:demo.index('struct V6DemoSelectionView')])
    shop = read('V6BirdShopView.swift')
    write('ShopData.swift', 'import Foundation\n' + shop[shop.index('enum V6BirdShopCategory'):])
    fence = read('V6Fence.swift')
    write('FenceData.swift', fence[:fence.index('extension V6GardenProjection')])
    home = read('V6GardenHomeView.swift')
    write('Projection.swift', 'import SwiftUI\n' + home[home.index('enum V6GardenProjection {'):home.index('private struct GardenDrag')])
    avatar = read('V6AvatarView.swift')
    write('AvatarData.swift', 'import Foundation\n' + avatar[avatar.index('enum V6PresetAvatar'):avatar.index('struct V6AvatarView')].replace('case photo(UIImage)', 'case photo(Data)'))
    letter = read('V6LetterView.swift')
    write('LetterData.swift', 'import Foundation\n' + letter[letter.index('struct V6GardenLetter'):letter.index('struct V6ObservationImage')])
    journey = read('V6PlantJourneyPages.swift')
    write('ObservationData.swift', 'import Foundation\n' + journey[journey.index('enum V6RevisitIntent'):journey.index('extension V6PlantArchive')]
          + journey[journey.index('extension V6ExperienceStore'):journey.index('enum V6GinkgoObservation')])
    shutil.copy2(repo / 'PlantQuest/Models/plant-state-contract.json', target / 'plant-state-contract.json')
    for name in ['v6-plants.json', 'v6-tasks.json', 'plant-phenology-rules.json', 'v6-harvest.json', 'v6-garden-grid.json']:
        shutil.copy2(repo / 'PlantQuest/Resources/Content' / name, target / name)
    suite = 'render-digging.swift' if args.render_digging else 'verify-digging.swift' if args.digging else 'verify-revisit-selection.swift' if args.revisit else 'verify-cloud-state.swift' if args.cloud else 'verify-archive-links.swift' if args.archive_links else 'verify-state-model-ready.swift' if args.state_model else 'verify-continuous-phenology.swift' if args.phenology else 'verify-observation-rhythm.swift' if args.rhythm else 'verify-onboarding.swift' if args.onboarding else 'verify-seasons.swift' if args.seasons else 'verify-audit-fixes.swift' if args.audit_fixes else 'verify-competition.swift' if args.competition else 'verify-local-state.swift'
    if args.initial_state: suite = 'verify-initial-state.swift'
    if args.outbox: suite = 'verify-cloud-outbox.swift'
    if args.shop: suite = 'verify-bird-shop.swift'
    if args.badge_wall: suite = 'verify-badge-wall.swift'
    if args.twin_observation:
        suite = 'verify-twin-observation.swift'
        shutil.copy2(source / 'V6TwinObservationSections.swift', target / 'TwinObservationSections.swift')
        profile = read('V6ProfileView.swift')
        write('ProfileStyle.swift', 'import SwiftUI\n' + profile[profile.index('enum V6ProfileStyle'):profile.index('/// Canonical My screen')])
    if args.harvest: suite = 'verify-harvest.swift'
    if args.garden_grid: suite = 'verify-garden-grid.swift'
    if args.garden_visibility: suite = 'verify-garden-visibility.swift'
    if args.harvest or args.garden_visibility:
        geometry = read('V6GardenArtworkGeometry.swift')
        write('ArtworkGeometry.swift', geometry[:geometry.index('/// Transparent sprite margins')].replace('import UIKit\n', ''))
    shutil.copy2(repo / 'scripts' / suite, target / 'Check.swift')
    if args.render_digging or args.garden_grid or args.garden_visibility:
        import re
        rendering = read('V6DigEffectsLayer.swift')
        grid = home[home.index('private struct GardenGrid:'):home.index('private struct GardenDockShape:')].replace('private struct GardenGrid:', 'struct GardenGrid:',1)
        def resolve_assets(code):
            code = re.sub(r'Image\("([^"\n]+)"\)', r'Image(nsImage: qaAsset("\1"))', code)
            return code.replace('Image(large ? "V6DigParticle1" : "V6DigParticle2")','Image(nsImage: qaAsset(large ? "V6DigParticle1" : "V6DigParticle2"))')
        write('Renderer.swift', 'import AppKit\n'+resolve_assets(rendering)+'\n'+resolve_assets(grid))
    if args.garden_visibility:
        artwork = home[home.index('struct V6GardenObjectArtwork:'):home.index('struct V6GardenScenePreview:')]
        artwork = artwork.replace('UIImage(named:', 'qaOptionalAsset(named:')
        artwork = re.sub(r'Image\((object.artworkAsset|problem|recovered)\)', r'Image(nsImage: qaAsset(\1))', artwork)
        depth_line = next(line.strip() for line in home.splitlines() if '.zIndex(lifted ?' in line)
        depth = depth_line[len('.zIndex('):-1]
        write('ArtworkRenderer.swift', 'import AppKit\nimport SwiftUI\n' + artwork +
              '\nfunc qaDepth(_ object: V6GardenObject) -> Double { let lifted = false; return ' + depth + ' }\n')
    executable = target / 'check'
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '5', '-module-cache-path', str(target / 'modules'),
                    *map(str, sorted(target.glob('*.swift'))), '-o', str(executable)], check=True)
    subprocess.run([str(executable), str(repo/'backend/tests/fixtures/garden.json')] if args.cloud else [str(executable),str(repo)], check=True)
