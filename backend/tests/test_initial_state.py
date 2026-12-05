import copy
import pytest
from fastapi import HTTPException
from plantquest.economy import initial, settle, TASKS, EPOCH


def initial_archive():
    field=lambda value, source='manualCorrection': dict(value=value, suggestedValue='green', suggestionSource='photoRecognition', source=source)
    record=dict(id='initial-1', speciesID='ginkgo_biloba', nickname='校门前的银杏', confirmedAt=815040000,
                photoIDs=['photo-1'], photoStageIDs=['green'], seasonalStageIDs=['yellow'], modelVersion='fixture',
                growth=field('maturePlant'), leaf=field('yellow'), reproductive=field(None))
    archive=dict(id='archive-1', species='ginkgo', nickname=record['nickname'], isExample=False, isBoundToRealPlant=True,
                 recognition=dict(species=dict(speciesId='ginkgo_biloba'), score=.99), photos=[dict(id='photo-1',origin='camera')],
                 initialStateHistory=[record])
    return archive


def test_initial_state_saved_once_and_revisit_keeps_history():
    old=initial(); proposal=copy.deepcopy(old); archive=initial_archive(); proposal['archives']=[archive]; proposal['inventory']=['ginkgo',1]
    result=settle(old,proposal,1793491200)
    assert result['archives'][0]['initialStateHistory']==archive['initialStateHistory']
    assert settle(result,result,1793491201)['points']==result['points']
    revisit=copy.deepcopy(result)
    revisit['archives'][0]['photos'].append(dict(id='revisit-1',origin='camera',isRevisit=True,observationNote='今天叶子更黄了'))
    next_state=settle(result,revisit,1793577600)
    assert next_state['archives'][0]['initialStateHistory']==archive['initialStateHistory']


def test_older_client_cannot_drop_initial_history():
    old=initial(); old['archives']=[initial_archive()]
    proposal=copy.deepcopy(old); del proposal['archives'][0]['initialStateHistory']
    assert settle(old,proposal,1793491200)['archives'][0]['initialStateHistory']==old['archives'][0]['initialStateHistory']


def test_initial_history_is_immutable():
    old=initial(); old['archives']=[initial_archive()]
    proposal=copy.deepcopy(old); proposal['archives'][0]['initialStateHistory'][0]['leaf']['value']='green'
    with pytest.raises(HTTPException,match='历史不可覆盖'):settle(old,proposal,1793491200)


@pytest.mark.parametrize('change', ['species', 'photos', 'unconfirmed', 'dimension', 'source'])
def test_initial_state_requires_matching_identity_and_valid_fields(change):
    old=initial(); proposal=copy.deepcopy(old); proposal['archives']=[initial_archive()]; proposal['inventory']=['ginkgo',1]
    record=proposal['archives'][0]['initialStateHistory'][0]
    if change=='species':record['speciesID']='acer_palmatum'
    if change=='photos':record['photoIDs']=['unrelated-photo']
    if change=='unconfirmed':record.pop('confirmedAt')
    if change=='dimension':record['leaf']['value']='sapling'
    if change=='source':record['leaf']['source']='made-up'
    with pytest.raises(HTTPException):settle(old,proposal,1793491200)


def test_uncertain_fields_are_valid_and_stool_movement_is_sticky():
    old=initial(); proposal=copy.deepcopy(old); proposal['archives']=[initial_archive()]; proposal['inventory']=['ginkgo',1]
    record=proposal['archives'][0]['initialStateHistory'][0]
    for name in ['growth','leaf','reproductive']:record[name]['value']=None
    result=settle(old,proposal,1793491200)
    assert all(result['archives'][0]['initialStateHistory'][0][name]['value'] is None for name in ['growth','leaf','reproductive'])
    result['didMoveFirstGardenFurniture']=True
    proposal=copy.deepcopy(result); proposal['didMoveFirstGardenFurniture']=False
    assert settle(result,proposal,1793491201)['didMoveFirstGardenFurniture'] is True


def test_default_preset_is_not_mislabeled_as_photo_or_manual_evidence():
    old=initial(); proposal=copy.deepcopy(old); proposal['archives']=[initial_archive()]; proposal['inventory']=['ginkgo',1]
    record=proposal['archives'][0]['initialStateHistory'][0]
    record['growth'].update(value='maturePlant',suggestedValue='maturePlant',suggestionSource='defaultPreset',source='defaultPreset')
    result=settle(old,proposal,1793491200)
    assert result['archives'][0]['initialStateHistory'][0]['growth']['source']=='defaultPreset'


@pytest.mark.parametrize('origin', ['camera', 'library'])
def test_revisit_snapshot_and_old_photo_survive_cloud_settlement(origin):
    old=initial(); old['archives']=[initial_archive()]
    proposal=copy.deepcopy(old)
    snapshot=copy.deepcopy(old['archives'][0]['initialStateHistory'][0])
    snapshot.update(id='state-revisit', photoIDs=['revisit-photo'], confirmedAt=815126400, preferredStageID='green')
    snapshot['growth'].update(value='maturePlant', source='previousObservation')
    snapshot['leaf'].update(value='green', source='manualCorrection')
    snapshot['reproductive'].update(value='notSeen', source='manualCorrection')
    photo=dict(id='revisit-photo', origin=origin, isRevisit=origin=='camera',
               observationNote='生长阶段：成株；叶片状态：盛叶；花果状态：未见花果。',
               machineStageIDs=['yellow'], confirmedState=snapshot)
    proposal['archives'][0]['photos'].append(photo)
    result=settle(old,proposal,1793577600)
    assert result['archives'][0]['photos'][-1]==photo
    assert result['archives'][0]['photos'][0]==old['archives'][0]['photos'][0]
    assert result['archives'][0]['initialStateHistory']==old['archives'][0]['initialStateHistory']
    assert settle(result,result,1793577601)['points']==result['points']
    assert ('revisit:revisit-photo' in result.get('experienceEvents',[])) == (origin=='camera')


def revisit_archive():
    archive=initial_archive()
    archive['species']='hydrangea'; archive['recognition']['species']['speciesId']='hydrangea_macrophylla'
    del archive['initialStateHistory']
    field=lambda value:dict(value=value,source='manualCorrection')
    state=dict(id='state-2',speciesID='hydrangea_macrophylla',photoIDs=['photo-2'],previousPhotoID='photo-1',
               confirmedAt=815040000,preferredStageID='flower',growth=field('maturePlant'),leaf=field('unfolding'),reproductive=field('flower'))
    archive['photos'].append(dict(id='photo-2',origin='camera',capturedAt=815040000,confirmedState=state))
    return archive


def test_old_client_cannot_erase_or_overwrite_revisit_snapshot():
    old=initial();old['archives']=[revisit_archive()]
    proposal=copy.deepcopy(old);del proposal['archives'][0]['photos'][1]['confirmedState']
    assert settle(old,proposal,1793491200)['archives'][0]['photos'][1]['confirmedState']==old['archives'][0]['photos'][1]['confirmedState']
    proposal=copy.deepcopy(old);proposal['archives'][0]['photos'][1]['confirmedState']['leaf']['value']=None
    with pytest.raises(HTTPException,match='历史不可覆盖'):settle(old,proposal,1793491200)


@pytest.mark.parametrize('invalid', ['identity','photo','dimension','preview','baseline'])
def test_invalid_revisit_snapshot_rejected(invalid):
    old=initial();archive=revisit_archive();proposal=copy.deepcopy(old)
    record=archive['photos'][1]['confirmedState']
    if invalid=='identity':record['speciesID']='ginkgo_biloba'
    if invalid=='photo':record['photoIDs']=['foreign-photo']
    if invalid=='dimension':record['leaf']['value']='flower'
    if invalid=='preview':record['preferredStageID']='sapling'
    if invalid=='baseline':record['previousPhotoID']='foreign-photo'
    old['archives']=[copy.deepcopy(archive)];del old['archives'][0]['photos'][1]['confirmedState']
    proposal['archives']=[archive]
    with pytest.raises(HTTPException):settle(old,proposal,1793491200)


@pytest.mark.parametrize('origin', ['camera','library'])
def test_followup_accepts_any_confirmed_dimension_and_confirmation_date(origin):
    old=initial();old['archives']=[revisit_archive()]
    photo=old['archives'][0]['photos'][1];photo['origin']=origin
    photo['capturedAt']-=40*86400  # A restored draft is dated by its confirmation.
    proposal=copy.deepcopy(old)
    proposal['taskInstances']=[dict(id='followup',archiveID='archive-1',issueLetterID='letter-2',
                                   definition=copy.deepcopy(TASKS['hydrangea-flowerhead']),cycleID='evidence:photo-2')]
    now=photo['confirmedState']['confirmedAt']+EPOCH+8*86400
    assert settle(old,proposal,now)['taskInstances'][0]['id']=='followup'
    with pytest.raises(HTTPException,match='依据已失效'):settle(old,proposal,now-7*86400)
