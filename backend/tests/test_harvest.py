import copy
import json
import uuid
from datetime import datetime
import pytest
from fastapi import HTTPException
from sqlalchemy import select
from plantquest.economy import initial, settle, pairs
from plantquest.harvest import MATERIALS, FURNITURE, EPOCH, TZ, visit, productive_seconds
from plantquest.models import Garden
from plantquest.security import cipher
from test_api import env, register, headers


def at(month, day, year=2026):
    return datetime(year, month, day, 9, tzinfo=TZ).timestamp()


NOW = at(10, 1)


def mature(kind='ginkgo', checkpoint=None):
    return dict(id=str(uuid.uuid4()), kind=kind, anchor=dict(column=5, row=5), facesRight=False,
                growth=100, preciseGrowth=100, plantedAt=at(9, 1) - EPOCH,
                growthUpdatedAt=(checkpoint or at(9, 25)) - EPOCH)


def garden(kind='ginkgo', checkpoint=None):
    state = initial()
    state.update(city='杭州', didCompleteFirstGardenGuide=True, objects=[mature(kind, checkpoint)])
    state['earnedBadgeIDs'] = ['album-03', 'album-06', 'album-12', 'album-19', 'album-24']
    return state


def harvest(state, now=NOW):
    proposal = copy.deepcopy(state)
    proposal['objects'][0]['lastHarvestAt'] = now - EPOCH
    return settle(state, proposal, now, '收获果实')


@pytest.mark.parametrize('kind', list(MATERIALS))
def test_each_species_collects_only_one_offline_batch(kind):
    old = garden(kind)
    result = harvest(old)
    assert result['harvestMaterials'] == {kind: MATERIALS[kind]['amount']}
    assert result['points'] == 20
    assert result['merchantJourney']['firstArrivedAt'] == NOW - EPOCH
    assert result['objects'][0]['harvestBatch']['elapsed'] == 0
    assert settle(result, result, NOW)['harvestMaterials'] == result['harvestMaterials']
    with pytest.raises(HTTPException): harvest(result, NOW + 1)
    interval = MATERIALS[kind]['intervalHours'] * 3600
    second = harvest(result, NOW + interval)
    assert second['harvestMaterials'][kind] == MATERIALS[kind]['amount'] * 2
    assert second['points'] == 40


@pytest.mark.parametrize('kind', list(MATERIALS))
def test_out_of_season_clears_uncollected_batch_but_retains_wallet(kind):
    old = harvest(garden(kind))
    result = settle(old, old, at(1, 1, 2027))
    assert 'harvestBatch' not in result['objects'][0]
    assert result['harvestMaterials'] == old['harvestMaterials']
    with pytest.raises(HTTPException): harvest(result, at(1, 1, 2027))


def test_client_cannot_forge_materials_journey_or_ready_batch():
    old = garden(checkpoint=NOW)
    fake = copy.deepcopy(old)
    fake.update(harvestMaterials={'ginkgo': 999}, merchantJourney={'seed': 42, 'firstArrivedAt': 0})
    fake['objects'][0]['harvestBatch'] = dict(season='ginkgo:2026:0', elapsed=999999, checkedAt=0, ready=True)
    result = settle(old, fake, NOW)
    assert not result.get('harvestMaterials') and not result.get('merchantJourney')
    fake['objects'][0]['lastHarvestAt'] = NOW - EPOCH
    with pytest.raises(HTTPException): settle(old, fake, NOW)


def test_damage_intervals_are_unioned():
    tasks = [dict(plantID='p', definition={'template': 'environmentAdjustment'}, issuedAt=at(10, 2)-EPOCH, recoveredAt=at(10, 4)-EPOCH),
             dict(plantID='p', definition={'template': 'environmentAdjustment'}, issuedAt=at(10, 3)-EPOCH, recoveredAt=at(10, 5)-EPOCH)]
    assert productive_seconds('p', at(10, 1), at(10, 7), tasks) == 3 * 86400


def wallet():
    old = initial()
    old.update(harvestMaterials={key: 100 for key in MATERIALS}, merchantJourney={'seed': 42, 'firstArrivedAt': NOW - EPOCH})
    return old


def proposal_for(old, kind, index=0):
    proposal = copy.deepcopy(old)
    proposal['merchantRedemption'] = dict(id=str(uuid.uuid4()), visitIndex=index, kind=kind)
    stock = pairs(old['inventory'])
    stock[kind] = stock.get(kind, 0) + 1
    proposal['inventory'] = stock
    return proposal


def test_shared_prng_and_offline_visit_schedule():
    journey = wallet()['merchantJourney']
    current = visit(journey, NOW)
    assert current['offers'] == ['ginkgoRocker', 'cherryScreen', 'ginkgoLantern']
    assert current['nextArrivesAt'] - NOW == 4 * 86400
    seen = set()
    for _ in range(60):
        seen.update(current['offers'])
        assert current['leavesAt'] - current['arrivesAt'] == 48 * 3600
        assert 3 * 86400 <= current['nextArrivesAt'] - current['arrivesAt'] <= 5 * 86400
        next_visit = visit(journey, current['nextArrivesAt'])
        assert len(set(next_visit['offers']) - set(current['offers'])) >= 2
        current = next_visit
    assert len(seen) == 6
    assert visit(journey, current['arrivesAt']) == current


def test_exchange_repeats_and_replay_does_not_charge_again():
    old = wallet()
    result = settle(old, proposal_for(old, 'ginkgoRocker'), NOW, '行商兑换')
    assert pairs(result['inventory'])['ginkgoRocker'] == 1
    assert result['harvestMaterials']['ginkgo'] == 88 and result['harvestMaterials']['camphor'] == 96
    assert result['points'] == 0
    assert settle(result, result, NOW) == result
    second = settle(result, proposal_for(result, 'ginkgoRocker'), NOW, '行商兑换')
    assert pairs(second['inventory'])['ginkgoRocker'] == 2 and second['harvestMaterials']['ginkgo'] == 76
    older_client = copy.deepcopy(second)
    for key in ['harvestMaterials', 'merchantJourney', 'merchantRedemption']:older_client.pop(key)
    preserved = settle(second, older_client, NOW)
    assert preserved['harvestMaterials'] == second['harvestMaterials']
    assert preserved['merchantRedemption'] == second['merchantRedemption']


@pytest.mark.parametrize('kind,index,when', [('mapleCabinet', 0, NOW), ('ginkgoRocker', 1, NOW), ('ginkgoRocker', 0, NOW+48*3600)])
def test_absent_stale_or_unlisted_offer_is_atomic(kind, index, when):
    old = wallet(); before = copy.deepcopy(old)
    with pytest.raises(HTTPException):settle(old, proposal_for(old, kind, index), when)
    assert old == before


def test_insufficient_materials_and_points_cannot_buy_special_furniture():
    old = wallet();old['harvestMaterials'] = {}
    with pytest.raises(HTTPException):settle(old, proposal_for(old, 'ginkgoRocker'), NOW)
    old.update(points=10000, experience=900, level=10)
    fake = copy.deepcopy(old);fake['inventory'] = {'ginkgoRocker': 1}
    with pytest.raises(HTTPException):settle(old, fake, NOW)


def test_screen_rotated_footprint_is_validated():
    old = initial()
    screen = dict(id=str(uuid.uuid4()), kind='cherryScreen', anchor=dict(column=6,row=7), facesRight=False, growth=0)
    stool = dict(id=str(uuid.uuid4()), kind='stool', anchor=dict(column=6,row=9), facesRight=False, growth=0)
    old['objects'] = [screen, stool]
    proposal = copy.deepcopy(old);proposal['objects'][0]['facesRight'] = True
    with pytest.raises(HTTPException):settle(old, proposal, NOW)
    old['objects'] = [screen];proposal['objects'] = [proposal['objects'][0]]
    assert settle(old, proposal, NOW)['objects'][0]['facesRight'] is True


def test_bag_time_is_paused_and_resumes():
    old = garden(checkpoint=NOW)
    old['objects'][0]['harvestBatch'] = dict(season='ginkgo:2026:0', elapsed=24*3600, checkedAt=NOW-EPOCH, ready=False)
    proposal = copy.deepcopy(old);proposal['objects'] = [];proposal['inventory'] = {'ginkgo': 1}
    saved = settle(old, proposal, NOW+12*3600)
    assert saved['retrievedPlants'][0]['harvestBatch']['elapsed'] == 36*3600
    after_week = settle(saved, saved, NOW+7*86400)
    assert after_week['retrievedPlants'][0]['harvestBatch']['elapsed'] == 36*3600
    proposal = copy.deepcopy(after_week);proposal['objects'] = [copy.deepcopy(after_week['retrievedPlants'][0])];proposal['inventory'] = {'ginkgo': 0}
    returned = settle(after_week, proposal, NOW+7*86400)
    assert returned['objects'][0]['harvestBatch']['elapsed'] == 36*3600
    assert not returned['objects'][0]['harvestBatch']['ready']
    assert harvest(returned, NOW+7*86400+36*3600)['harvestMaterials']['ginkgo'] == 3


@pytest.mark.parametrize('value', [dict(id='bad', visitIndex=0, kind='ginkgoRocker'),
                                   dict(id=str(uuid.uuid4()), visitIndex=True, kind='ginkgoRocker')])
def test_malformed_redemption_is_rejected(value):
    old = wallet();proposal = proposal_for(old, 'ginkgoRocker');proposal['merchantRedemption'] = value
    with pytest.raises(HTTPException):settle(old, proposal, NOW)


def test_api_replay_reuses_confirmed_exchange(env):
    app, client, clock, _ = env
    tokens = register(env)
    clock[0] = NOW
    client.get('/api/v1/garden', headers=headers(tokens))
    old = wallet()
    with app.state.factory() as db:
        row = db.scalar(select(Garden))
        row.snapshot = cipher(app.state.settings.data_key or app.state.settings.secret).encrypt(json.dumps(old).encode()).decode()
        db.commit()
    body = dict(requestId=str(uuid.uuid4()), expectedRevision=0, snapshot=proposal_for(old, 'ginkgoRocker'), reason='行商兑换')
    first = client.post('/api/v1/garden/mutations', headers=headers(tokens), json=body)
    assert first.status_code == 200, first.text
    replay = client.post('/api/v1/garden/mutations', headers=headers(tokens), json=body)
    assert replay.json() == first.json()
    assert first.json()['snapshot']['harvestMaterials']['ginkgo'] == 88
    assert client.get('/api/v1/garden', headers=headers(tokens)).json()['revision'] == 1
