import copy
import json
import uuid
from pathlib import Path

import pytest
from fastapi import HTTPException

from plantquest.economy import initial, settle, normalize_layout, GRID_CELLS
from test_api import env, register, headers


def garden():
    state = initial()
    state['points'] = 100
    return state


def test_extended_lawn_can_be_dug_and_survives_another_sync():
    old = garden()
    proposal = copy.deepcopy(old)
    proposal['dugCells'] = [{'column': c, 'row': r} for r in range(10, 13) for c in range(10, 13)]
    result = settle(old, proposal, 1793491200)
    assert result['dugCells'] == proposal['dugCells']
    assert result['points'] == 82
    assert settle(result, result, 1793491201)['points'] == 82


def test_extended_lawn_accepts_furniture_and_large_plant():
    old = garden()
    old['inventory'] = ['stool', 1, 'ginkgo', 1]
    proposal = copy.deepcopy(old)
    proposal['inventory'] = []
    proposal['objects'] = [
        {'id': 'stool-new-lawn', 'kind': 'stool', 'anchor': {'column': -5, 'row': -1}},
        {'id': 'tree-new-lawn', 'kind': 'ginkgo', 'anchor': {'column': 10, 'row': 10}},
    ]
    assert len(settle(old, proposal, 1793491200)['objects']) == 2


def test_client_and_server_share_every_playable_boundary():
    source = Path(__file__).resolve().parents[2] / 'PlantQuest/Resources/Content/v6-garden-grid.json'
    definition = json.loads(source.read_text())
    cells = {(c['column'], c['row']) for c in definition['cells']}
    assert cells == GRID_CELLS and len(cells) == 185
    assert definition['origin'] == [184, 322] and definition['cellSize'] == [48, 24]
    assert (-5, -1) in cells and (-5, 0) not in cells
    old = garden()
    old['points'] = 10000
    proposal = copy.deepcopy(old)
    proposal['dugCells'] = definition['cells']
    assert len(settle(old, proposal, 1793491200)['dugCells']) == 185
    perimeter = {(c + dc, r + dr) for c, r in cells for dc, dr in [(0, 1), (0, -1), (1, 0), (-1, 0)]} - cells
    for column, row in perimeter:
        invalid = copy.deepcopy(old)
        invalid['dugCells'] = [{'column': column, 'row': row}]
        with pytest.raises(HTTPException, match='地块越界'):
            settle(old, invalid, 1793491200)


def test_old_edge_plant_relocates_without_losing_identity_or_growth():
    old = garden()
    old['layoutVersion'] = 2
    old['objects'] = [dict(id='legacy-tree', kind='ginkgo', anchor=dict(column=13, row=10),
                          growth=63, preciseGrowth=63.5, lastCareAt=123, harvestBatch={'elapsed': 25})]
    old['dugCells'] = [{'column': c, 'row': r} for c in range(13, 16) for r in range(10, 13)]
    migrated = normalize_layout(old)
    obj = migrated['objects'][0]
    assert migrated['layoutVersion'] == 3 and migrated['points'] == old['points']
    assert obj['anchor'] != old['objects'][0]['anchor']
    assert {k: v for k, v in obj.items() if k != 'anchor'} == {k: v for k, v in old['objects'][0].items() if k != 'anchor'}
    assert normalize_layout(migrated) == migrated
    assert old['objects'][0]['anchor'] == dict(column=13, row=10)


def test_full_legacy_garden_returns_plant_to_bag_without_destroying_it():
    old = garden()
    old['layoutVersion'] = 2
    old['objects'] = [dict(id=f'stool-{c}-{r}', kind='stool', anchor=dict(column=c, row=r)) for c, r in sorted(GRID_CELLS)]
    tree = dict(id='no-room-tree', kind='ginkgo', anchor=dict(column=13, row=10), growth=81)
    old['objects'].append(tree)
    result = normalize_layout(old)
    assert len(result['objects']) == 185 and tree in result['retrievedPlants']
    assert dict(zip(result['inventory'][::2], result['inventory'][1::2]))['ginkgo'] == 1
    assert result['points'] == old['points']


def test_legacy_migration_cannot_launder_invalid_coordinates():
    old = garden()
    proposed = copy.deepcopy(old)
    proposed['layoutVersion'] = 2
    proposed['dugCells'] = [{'column': 999, 'row': 999}]
    with pytest.raises(HTTPException, match='地块越界'):
        settle(old, proposed, 1793491200)


def test_saved_legacy_garden_loads_and_syncs_once_through_api(env):
    from sqlalchemy import select
    from plantquest.models import Garden
    from plantquest.security import cipher

    app, client, _, _ = env
    account = register(env)
    client.get('/api/v1/garden', headers=headers(account))
    legacy = garden()
    legacy.update(layoutVersion=2, gardenName='旧花园')
    # An edge stool on the old grid must relocate, with no economy rewards.
    legacy['objects'] = [dict(id=str(uuid.uuid4()), kind='stool', anchor=dict(column=5, row=11), growth=0)]
    with app.state.factory.begin() as db:
        row = db.scalar(select(Garden))
        row.snapshot = cipher(app.state.settings.data_key or app.state.settings.secret).encrypt(json.dumps(legacy).encode()).decode()
    loaded = client.get('/api/v1/garden', headers=headers(account)).json()
    assert loaded['snapshot']['layoutVersion'] == 3
    assert loaded['snapshot']['objects'][0]['anchor'] != legacy['objects'][0]['anchor']
    assert loaded['snapshot']['points'] == 100
    proposal = loaded['snapshot']
    proposal['gardenName'] = '迁移后改名'
    body = dict(requestId=str(uuid.uuid4()), expectedRevision=loaded['revision'], snapshot=proposal)
    result = client.post('/api/v1/garden/mutations', headers=headers(account), json=body)
    assert result.status_code == 200, result.text
    assert result.json()['snapshot']['points'] == 100
    assert client.post('/api/v1/garden/mutations', headers=headers(account), json=body).json() == result.json()
