import copy
import pytest
from fastapi import HTTPException
from plantquest.economy import initial, settle, pairs, LEVELS, BIRD_SHOP_UNLOCK_EVENT

NOW=1793750400

def garden(level):
    state=initial()
    state.update(points=500,experience=LEVELS[level-1],level=level)
    if level>=3:state['didAcknowledgeBirdUnlock']=True
    return state

@pytest.mark.parametrize('level',[1,2])
@pytest.mark.parametrize('kind',['stool','bench','flowerbox','lamp'])
def test_furniture_exchange_requires_bird_shop(level,kind):
    old=garden(level);proposal=copy.deepcopy(old)
    proposal['inventory']=[kind,1]
    with pytest.raises(HTTPException) as error: settle(old,proposal,NOW)
    assert error.value.status_code==422
    assert old['points']==500 and pairs(old['inventory'])=={}

def test_level_three_exchange_and_guide_are_idempotent():
    old=garden(3);proposal=copy.deepcopy(old)
    proposal.update(inventory=['stool',1],acknowledgedFurnitureUnlocks=['stool','birdBath'])
    settled=settle(old,proposal,NOW)
    assert settled['points']==455 and pairs(settled['inventory'])=={'stool':1}
    assert settled['didCompleteBirdShopGuide'] is True
    assert settled['acknowledgedFurnitureUnlocks']==['stool']
    replay=settle(settled,settled,NOW)
    assert replay['points']==455 and pairs(replay['inventory'])=={'stool':1}
    older_client=copy.deepcopy(replay)
    older_client.pop('acknowledgedFurnitureUnlocks');older_client.pop('didCompleteBirdShopGuide')
    restored=settle(replay,older_client,NOW)
    assert restored['acknowledgedFurnitureUnlocks']==['stool'] and restored['didCompleteBirdShopGuide']

def test_unlock_acknowledgement_neither_grants_nor_buys_furniture():
    old=garden(5);proposal=copy.deepcopy(old)
    proposal['acknowledgedFurnitureUnlocks']=['stool','bench','lamp','flowerbox']
    result=settle(old,proposal,NOW)
    assert pairs(result['inventory'])=={} and result['points']==500
    assert result.get('didCompleteBirdShopGuide') is not True

def test_later_furniture_still_requires_its_own_level():
    old=garden(5);proposal=copy.deepcopy(old);proposal['inventory']=['observationDesk',1]
    with pytest.raises(HTTPException):settle(old,proposal,NOW)
    old=garden(6);proposal=copy.deepcopy(old);proposal['inventory']=['observationDesk',1]
    result=settle(old,proposal,NOW)
    assert result['points']==415 and pairs(result['inventory'])=={'observationDesk':1}

@pytest.mark.parametrize('invalid',[[{}],123,'stool'])
def test_malformed_unlock_receipts_are_rejected(invalid):
    old=garden(5);proposal=copy.deepcopy(old);proposal['acknowledgedFurnitureUnlocks']=invalid
    with pytest.raises(HTTPException) as error:settle(old,proposal,NOW)
    assert error.value.status_code==422

def test_client_cannot_finish_purchase_guide_without_a_purchase():
    old=garden(5);proposal=copy.deepcopy(old);proposal['didCompleteBirdShopGuide']=True
    assert settle(old,proposal,NOW)['didCompleteBirdShopGuide'] is False


@pytest.mark.parametrize('level',[3,4])
def test_existing_level_three_and_four_get_station_once(level):
    old=garden(level);old.pop('didAcknowledgeBirdUnlock')
    result=settle(old,copy.deepcopy(old),NOW)
    assert pairs(result['inventory'])=={'birdStation':1}
    assert BIRD_SHOP_UNLOCK_EVENT in result['experienceEvents']
    assert pairs(settle(result,copy.deepcopy(result),NOW)['inventory'])=={'birdStation':1}


def test_previously_granted_station_is_not_duplicated():
    old=garden(5);old.pop('didAcknowledgeBirdUnlock');old['inventory']=['birdStation',1]
    result=settle(old,copy.deepcopy(old),NOW)
    assert pairs(result['inventory'])=={'birdStation':1}
    assert BIRD_SHOP_UNLOCK_EVENT in result['experienceEvents']


def test_station_can_be_placed_in_same_batched_request_as_backfill():
    old=garden(3);old.pop('didAcknowledgeBirdUnlock')
    proposal=copy.deepcopy(old)
    proposal['objects']=[dict(id='newly-unlocked-station',kind='birdStation',anchor=dict(column=2,row=2))]
    proposal['didAcknowledgeBirdUnlock']=True
    result=settle(old,proposal,NOW)
    assert result['objects'][0]['kind']=='birdStation' and pairs(result['inventory']).get('birdStation',0)==0
    assert pairs(settle(result,copy.deepcopy(result),NOW)['inventory']).get('birdStation',0)==0


def test_crossing_level_three_grants_station_without_breaking_inventory_settlement():
    old=garden(2);old['experience']=59
    proposal=copy.deepcopy(old)
    proposal['archives']=[dict(id='new-real-plant',species='ginkgo',isBoundToRealPlant=True,isExample=False,
        recognition=dict(species=dict(speciesId='ginkgo_biloba'),score=.99),photos=[dict(id='camera-photo',origin='camera')])]
    proposal['inventory']=['ginkgo',1,'birdStation',1]
    result=settle(old,proposal,NOW)
    assert result['level']>=3 and pairs(result['inventory'])['birdStation']==1
    assert pairs(settle(result,copy.deepcopy(result),NOW)['inventory'])['birdStation']==1


@pytest.mark.parametrize('kind', ['cherry', 'maple', 'hydrangea', 'sunflower', 'rose', 'camphor'])
def test_discovered_seed_exchange_settles_once(kind):
    old = garden(3)
    old['archives'] = [dict(id='existing-archive', species=kind, isBoundToRealPlant=True, photos=[])]
    old['earnedBadgeIDs'] = ['album-01']
    proposal = copy.deepcopy(old)
    proposal['inventory'] = [kind, 1]
    result = settle(old, proposal, NOW)
    assert result['points'] == 460 and pairs(result['inventory']) == {kind: 1}
    assert settle(result, copy.deepcopy(result), NOW)['points'] == 460


def test_teaching_archive_does_not_unlock_seed_exchange():
    old = garden(3)
    old['archives'] = [dict(id='example-archive', species='ginkgo', isExample=True, isBoundToRealPlant=False, photos=[])]
    proposal = copy.deepcopy(old)
    proposal['inventory'] = ['ginkgo', 1]
    with pytest.raises(HTTPException) as error:
        settle(old, proposal, NOW)
    assert error.value.status_code == 422
