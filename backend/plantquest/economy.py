"""Server-owned balances. Snapshot uploads never assign points or inventory.

Gameplay is represented by validated transitions, with receipts settled once per
revision. On-device species/observation assertions remain child-authored evidence,
not server-certified botanical facts.
"""
import copy, math, uuid, os
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo
from pathlib import Path
import json
from fastapi import HTTPException
from .harvest import FURNITURE as MERCHANT_FURNITURE, settle_harvest

ROOT=Path(os.getenv('PQ_CONTENT_ROOT',Path(__file__).resolve().parents[2]))
PLANTS={p['id']:p for p in json.loads((ROOT/'PlantQuest/Resources/Content/v6-plants.json').read_text())['plants']}
TASKS={t['id']:t for t in json.loads((ROOT/'PlantQuest/Resources/Content/v6-tasks.json').read_text())['tasks']}
CONTRACT=json.loads((ROOT/'PlantQuest/Models/recognition-contract.json').read_text())
ALIASES={mid:p['id'] for p in PLANTS.values() for mid in p['modelIDs']}
GRID=json.loads((ROOT/'PlantQuest/Resources/Content/v6-garden-grid.json').read_text())
GRID_CELLS={(cell['column'],cell['row']) for cell in GRID['cells']}
GRID_ORDER=sorted(GRID_CELLS,key=lambda cell:(cell[1],cell[0]))
FURNITURE_FOOTPRINTS=dict(bench=(3,3),flowerbox=(3,3),observationDesk=(3,3),toolRack=(3,3),trellis=(3,3),well=(3,3),lamp=(2,2),birdBath=(2,2),birdStation=(2,2),fountain=(4,4),swing=(4,4),stool=(1,1),sign=(1,1))
FURNITURE_FOOTPRINTS.update({key:(item['columns'],item['rows']) for key,item in MERCHANT_FURNITURE.items()})
TZ=ZoneInfo('Asia/Shanghai'); EPOCH=978307200
LEVELS=[0,20,60,120,200,300,420,560,720,900]
PRICES={k:p['garden'].get('seedPrice') for k,p in PLANTS.items() if p.get('garden')}
PRICES.update(bench=90,flowerbox=70,lamp=65,observationDesk=85,stool=45,birdBath=75)
BIRD_SHOP_LEVEL=3
BIRD_SHOP_UNLOCK_EVENT="unlock:bird-shop"
REQUIRED=dict(stool=3,bench=3,flowerbox=3,lamp=3,sign=3,birdStation=3,observationDesk=6,toolRack=6,birdBath=7,well=7,trellis=8,fountain=9,swing=10)
COOLDOWNS=[600,1800,5400,16200,48600]

def pairs(value):
    if isinstance(value,dict): return dict(value)
    if isinstance(value,list) and len(value)%2==0: return dict(zip(value[::2],value[1::2]))
    return {}
def by_id(items):
    result={}
    for x in items or []:
        if not isinstance(x,dict) or not x.get('id') or x['id'] in result: raise HTTPException(422,'记录 ID 无效或重复')
        result[x['id']]=x
    return result

def preserve_initial_states(archive, previous):
    history=by_id(archive.get('initialStateHistory'))
    old_history=by_id((previous or {}).get('initialStateHistory'))
    for identifier,record in old_history.items():
        if identifier in history and history[identifier]!=record:
            raise HTTPException(422,'已确认的初始状态历史不可覆盖')
        history[identifier]=record
    species=(archive.get('recognition') or {}).get('species',{}).get('speciesId')
    plant=PLANTS.get(archive.get('species'),{})
    stages={stage['id']:stage for stage in plant.get('twinStages',[]) if not stage.get('referenceOnly')}
    photos={photo['id'] for photo in archive.get('photos',[])}
    for record in history.values():
        photo_ids=record.get('photoIDs')
        if record.get('speciesID')!=species or not isinstance(photo_ids,list) or not photo_ids or any(not isinstance(value,str) for value in photo_ids) or not set(photo_ids)<=photos:
            raise HTTPException(422,'初始状态与植物照片不匹配')
        if not isinstance(record.get('confirmedAt'),(int,float)) or not math.isfinite(record['confirmedAt']):
            raise HTTPException(422,'初始状态尚未确认')
        for name,dimensions,extras in [('growth',{'growth'},{'maturePlant'}),('leaf',{'leaf'},set()),('reproductive',{'flower','reproductive','seed'},{'notSeen'})]:
            field=record.get(name,{})
            if not isinstance(field,dict):raise HTTPException(422,'植物初始状态无效')
            value=field.get('value')
            if value is not None and not isinstance(value,str):raise HTTPException(422,'植物初始状态无效')
            if value is not None and value not in extras and stages.get(value,{}).get('dimension') not in dimensions:
                raise HTTPException(422,'植物初始状态无效')
            if field.get('source') not in {'photoRecognition','seasonalEstimate','defaultPreset','manualCorrection','uncertain'}:
                raise HTTPException(422,'植物初始状态来源无效')
    if history:archive['initialStateHistory']=list(history.values())

def preserve_revisit_states(archive, previous):
    old_photos=by_id((previous or {}).get('photos'))
    photos=by_id(archive.get('photos'))
    plant=PLANTS.get(archive.get('species'),{})
    species=(archive.get('recognition') or {}).get('species',{}).get('speciesId')
    stages={s['id']:s for s in plant.get('twinStages',[]) if not s.get('referenceOnly')}
    sources={'photoRecognition','seasonalEstimate','defaultPreset','manualCorrection','uncertain','previousObservation'}
    for identifier,photo in photos.items():
        old_state=old_photos.get(identifier,{}).get('confirmedState')
        record=photo.get('confirmedState')
        if old_state is not None:
            if record is not None and record!=old_state:raise HTTPException(422,'已确认的回访状态历史不可覆盖')
            record=photo['confirmedState']=copy.deepcopy(old_state)
        if record is None:continue
        if not isinstance(record,dict) or record.get('photoIDs')!=[identifier] or record.get('speciesID') not in ([species] if species else [plant.get('id'),*plant.get('modelIDs',[])]):
            raise HTTPException(422,'回访状态与植物照片不匹配')
        confirmed=record.get('confirmedAt')
        if type(confirmed) not in (int,float) or not math.isfinite(confirmed):raise HTTPException(422,'回访状态尚未确认')
        prior=record.get('previousPhotoID')
        if prior is not None and (not isinstance(prior,str) or prior not in photos or prior==identifier):raise HTTPException(422,'回访对照照片无效')
        selected=set()
        for name,dimensions,extras in [('growth',{'growth'},{'maturePlant'}),('leaf',{'leaf'},set()),('reproductive',{'flower','reproductive','seed'},{'notSeen'})]:
            field=record.get(name)
            if not isinstance(field,dict) or not isinstance(field.get('source'),str) or field['source'] not in sources:raise HTTPException(422,'回访状态来源无效')
            value=field.get('value')
            if value is not None:
                if not isinstance(value,str) or (value not in extras and stages.get(value,{}).get('dimension') not in dimensions):raise HTTPException(422,'植物回访状态无效')
                if value in stages:selected.add(value)
        preferred=record.get('preferredStageID')
        if preferred is not None and (not isinstance(preferred,str) or preferred not in selected):raise HTTPException(422,'回访分身预览无效')

def observed_revisit_stages(photo):
    state=photo.get('confirmedState')
    if state is not None:return {state[name].get('value') for name in ['growth','leaf','reproductive']}
    legacy=photo.get('observedStageID')
    return {legacy} if isinstance(legacy,str) else set()

def level(xp): return max(i+1 for i,t in enumerate(LEVELS) if xp>=t)
def day(t): return datetime.fromtimestamp(t,TZ).date()
def cycle(t):
    date=datetime.fromtimestamp(t,TZ); reset=date.replace(hour=23,minute=59,second=0,microsecond=0)
    return reset if date>=reset else reset-timedelta(days=1)
def initial():
    return dict(layoutVersion=3,points=0,experience=0,level=1,dugCells=[],objects=[],inventory=[],archives=[],pendingPhotos=[],didCompleteGinkgoExample=False,didCompleteFirstGardenGuide=False,didRewardFirstRealGinkgo=False,earnedBadgeIDs=[],earnedBadgeDates={},displayName='小禾',city='',isLocallySignedIn=False,invitedFriendNames=[],isGardenPublic=False,likedFriendGarden=False)

def footprint(obj,anchor=None):
    kind=obj.get('kind');plant=PLANTS.get(kind)
    fp=(plant or {}).get('garden',{}).get('footprint')
    w,h=(fp['columns'],fp['rows']) if fp else FURNITURE_FOOTPRINTS.get(kind,(0,0))
    if kind in MERCHANT_FURNITURE and obj.get('facesRight'):w,h=h,w
    c,r=anchor or (obj['anchor']['column'],obj['anchor']['row'])
    return {(c+x,r+y) for x in range(w) for y in range(h)}

def normalize_layout(snapshot):
    """One-time deterministic relocation; never changes balances or plant progress."""
    state=copy.deepcopy(snapshot)
    if (state.get('layoutVersion') or 2)>=GRID['version']:return state
    occupied=set();pending=[];objects=state.get('objects') or []
    blocked={(c['column'],c['row']) for c in state.get('blockedWaterCells') or []}
    for index,obj in enumerate(objects):
        cells=footprint(obj)
        if cells<=GRID_CELLS and not cells&occupied and not cells&blocked:occupied|=cells
        else:pending.append(index)
    pending.sort(key=lambda i:(-len(footprint(objects[i])),str(objects[i]['id']).lower()))
    returned=set();inventory=pairs(state.get('inventory'))
    for index in pending:
        obj=objects[index];c,r=obj['anchor']['column'],obj['anchor']['row']
        def distance(cell):
            dc,dr=cell[0]-c,cell[1]-r
            return (4*(dc-dr)**2+(dc+dr)**2,cell[1],cell[0])
        anchor=next((cell for cell in sorted(GRID_ORDER,key=distance)
                     if footprint(obj,cell)<=GRID_CELLS and not footprint(obj,cell)&(occupied|blocked)),None)
        if anchor is not None:
            obj['anchor']={'column':anchor[0],'row':anchor[1]};occupied|=footprint(obj)
        else:
            returned.add(obj['id']);inventory[obj['kind']]=inventory.get(obj['kind'],0)+1
            if obj['kind'] in PLANTS:
                stored=state.get('retrievedPlants') or [];state['retrievedPlants']=stored
                if not any(p['id']==obj['id'] for p in stored):stored.append(copy.deepcopy(obj))
    if returned:
        state['objects']=[obj for obj in objects if obj['id'] not in returned]
        state['inventory']=[v for pair in sorted(inventory.items()) for v in pair]
    dug={(c['column'],c['row']) for c in state.get('dugCells') or []}&GRID_CELLS
    paved={(c['column'],c['row']) for c in state.get('pavedCells') or []}&GRID_CELLS
    for obj in state.get('objects') or []:
        if obj['kind'] in PLANTS:dug|=footprint(obj);paved-=footprint(obj)
        else:dug-=footprint(obj)
    encode=lambda cells:[{'column':c,'row':r} for c,r in sorted(cells,key=lambda c:(c[1],c[0]))]
    state['dugCells']=encode(dug)
    if state.get('pavedCells') is not None:state['pavedCells']=encode(paved)
    state['layoutVersion']=GRID['version']
    return state

def validate_snapshot(data):
    if not isinstance(data,dict) or len(json.dumps(data,ensure_ascii=False))>4*1024*1024: raise HTTPException(422,'存档过大或无效')
    seen=data.get('acknowledgedFurnitureUnlocks')
    if seen is not None and (not isinstance(seen,list) or len(seen)>100 or any(not isinstance(k,str) for k in seen)):
        raise HTTPException(422,'家具引导记录无效')
    def walk(value):
        if isinstance(value,float) and not math.isfinite(value): raise HTTPException(422,'存档数值无效')
        if isinstance(value,dict):
            for k,v in value.items():
                if k=='imagePath' and isinstance(v,str) and (v.startswith('/') or '..' in v.split('/')): raise HTTPException(422,'不能上传本机文件路径')
                walk(v)
        elif isinstance(value,list):
            for x in value: walk(x)
    walk(data)
    if len(data.get('objects',[]))>1000 or len(data.get('archives',[]))>5000 or len(data.get('taskInstances',[]))>20000: raise HTTPException(422,'记录数量超限')
    by_id(data.get('objects'));by_id(data.get('archives'));by_id(data.get('taskInstances'))
    if (data.get('contentSchemaVersion') or 0)>1: raise HTTPException(422,'存档版本不受支持')

def settle(old,proposal,now,reason=''):
    validate_snapshot(proposal)
    # Legacy clients may only submit cells from the previous published layout.
    # They cannot use migration to turn arbitrary coordinates into valid land.
    if (proposal.get('layoutVersion') or 2)<3:
        ranges=[(0,5),(0,7),(-1,8),(-2,9),(-1,10),(-1,11),(0,13),(0,13),(1,14),(2,14),(3,15),(4,16),(5,17),(7,17),(8,17),(10,17),(11,17),(12,17),(13,16)]
        legacy={(c,r) for r,(a,b) in enumerate(ranges) for c in range(a,b+1)}
        requested={(c['column'],c['row']) for c in (proposal.get('dugCells') or [])+(proposal.get('pavedCells') or [])}
        requested|=set().union(*(footprint(obj) for obj in proposal.get('objects') or []))
        if not requested<=legacy:raise HTTPException(422,'地块越界')
    if (proposal.get('layoutVersion') or 2)>GRID['version']:raise HTTPException(422,'花园布局版本较新，请更新服务')
    s=normalize_layout(proposal); old=normalize_layout(old or initial())
    s['didCompleteBirdShopGuide']=old.get('didCompleteBirdShopGuide') is True
    # Device-local queues and paths never become another device's pending UI.
    for key in ['competitionTimeOffset','competitionSchemaVersion','competitionPhotosID','observationDrafts']:
        s.pop(key,None)
    points=int(old.get('points',0)); xp=int(old.get('experience') or 0)
    inventory={k:int(v) for k,v in pairs(old.get('inventory')).items()}
    events=set(old.get('experienceEvents') or []); badges=set(old.get('earnedBadgeIDs') or [])
    def stock(kind,amount): inventory[kind]=inventory.get(kind,0)+amount
    def award(key,p=0,x=0):
        nonlocal points,xp
        if key in events: return
        events.add(key);points+=p;xp+=x
        if x: events.add('xp:'+key)
    objects=by_id(s.get('objects')); before=by_id(old.get('objects'))
    retrieved=by_id(old.get('retrievedPlants'))
    # Validate placement bounds and collisions from authoritative footprints.
    occupied=set()
    furniture=FURNITURE_FOOTPRINTS
    care_count=old.get('careRewardPoints',0) if old.get('careRewardDay') is not None and day(old['careRewardDay']+EPOCH)==day(now) else 0
    care_performed=False; harvested=False; harvest_intents=set()
    for identifier,o in objects.items():
        kind=o.get('kind'); plant=PLANTS.get(kind)
        if not (plant and plant.get('capabilities',{}).get('planting') or kind in furniture): raise HTTPException(422,'未知花园物件')
        fp=plant['garden']['footprint'] if plant else None
        w,h=(fp['columns'],fp['rows']) if fp else furniture[kind]
        if kind in MERCHANT_FURNITURE and o.get('facesRight'):w,h=h,w
        anchor=o.get('anchor',{});r,c=anchor.get('row'),anchor.get('column')
        if not isinstance(r,int) or not isinstance(c,int): raise HTTPException(422,'位置无效')
        for y in range(r,r+h):
            for x in range(c,c+w):
                if (x,y) not in GRID_CELLS or (x,y) in occupied: raise HTTPException(422,'位置越界或重叠')
                occupied.add((x,y))
        previous=before.get(identifier) or retrieved.get(identifier)
        if previous and previous['kind']!=kind: raise HTTPException(422,'不能改变物件身份')
        if identifier not in before:
            stock(kind,-1)
            if previous:
                o.update({k:previous[k] for k in ['growth','preciseGrowth','plantedAt','lastCareAt','careCount','lastHarvestAt'] if k in previous})
                o['growthUpdatedAt']=now-EPOCH;o.pop('growthPausedAt',None)
            else:
                o.update(growth=0,preciseGrowth=0,plantedAt=now-EPOCH,growthUpdatedAt=now-EPOCH)
                for k in ['lastCareAt','careCount','lastHarvestAt','growthPausedDuration','growthPausedAt']:o.pop(k,None)
            if plant: award('plant-species:'+kind,x=5)
        elif plant:
            base=float(previous.get('preciseGrowth',previous.get('growth',0)))
            checkpoint=float(previous.get('growthUpdatedAt',now-EPOCH))+EPOCH
            stop=float(previous.get('lastCareAt',previous.get('plantedAt',now-EPOCH)))+EPOCH+172800+float(previous.get('growthPausedDuration',0))
            duration=min(345600,max(86400,16*math.log1p(20 if plant['category']=='tree' else 4)*3600))
            growth=min(100,base+max(0,min(now,stop)-checkpoint)*100/duration)
            care=o.get('lastCareAt')!=previous.get('lastCareAt')
            if care:
                last=previous.get('lastCareAt'); count=int(previous.get('careCount') or 1) if last is not None and cycle(last+EPOCH)==cycle(now) else 0
                if count and now<min(last+EPOCH+COOLDOWNS[min(count-1,4)],(cycle(now)+timedelta(days=1)).timestamp()): raise HTTPException(409,'照料冷却尚未结束')
                growth=min(100,growth+(6 if reason=='施肥' else 4));o['lastCareAt']=now-EPOCH;o['careCount']=count+1;o['growthPausedDuration']=0
                care_performed=True
                if care_count<20:
                    award('care:'+identifier+':'+str(uuid.uuid4()),p=2);care_count+=2
            else:
                for k in ['lastCareAt','careCount','growthPausedDuration']:
                    if k in previous:o[k]=previous[k]
                    else:o.pop(k,None)
            o.update(growth=int(growth),preciseGrowth=growth,growthUpdatedAt=now-EPOCH,plantedAt=previous.get('plantedAt',now-EPOCH))
            if o.get('lastHarvestAt')!=previous.get('lastHarvestAt'):
                harvest_intents.add(identifier);harvested=True
                if 'lastHarvestAt' in previous:o['lastHarvestAt']=previous['lastHarvestAt']
                else:o.pop('lastHarvestAt',None)
            for threshold,amount,name in [(15,10,'sprout'),(40,15,'sapling'),(80,20,'mature')]:
                if previous.get('growth',0)<threshold<=growth:award('growth:'+kind+':'+name,x=amount)
    for identifier,o in before.items():
        if identifier not in objects: stock(o['kind'],1)
    # A retrieved plant's maturity comes from the confirmed server record.
    # Client-supplied retrievedPlants must never turn a fresh seed into a mature tree.
    retained={key:copy.deepcopy(o) for key,o in retrieved.items() if key not in objects}
    for identifier,o in before.items():
        if identifier not in objects and o['kind'] in PLANTS:
            retained[identifier]=copy.deepcopy(o)
            retained[identifier]['growthPausedAt']=now-EPOCH
    s['retrievedPlants']=list(retained.values())
    old_archives=by_id(old.get('archives'));archives=by_id(s.get('archives'))
    old_species={a.get('species') for a in old_archives.values() if a.get('isBoundToRealPlant')}
    old_species.update(e.split(':',1)[1] for e in events if e.startswith('discovered:'))
    for kind in old_species:events.add('discovered:'+kind)
    if not old.get('didCompleteGinkgoExample') and s.get('didCompleteGinkgoExample'):
        if not any(a.get('isExample') and a.get('species')=='ginkgo' for a in archives.values()):raise HTTPException(422,'缺少教学记录')
        stock('ginkgo',1);award('welcome',50,20)
    elif old.get('didCompleteGinkgoExample'):s['didCompleteGinkgoExample']=True
    # One small teaching gift per account, settled from the server receipt.
    # Replays, another device, or an older client cannot duplicate it.
    if s.get('didCompleteGinkgoExample') and s.get('didReceiveFirstGardenFurniture'):
        if 'first-decoration-gift' not in events:
            stock('stool',1);award('first-decoration-gift')
    if old.get('didReceiveFirstGardenFurniture'):s['didReceiveFirstGardenFurniture']=True
    if old.get('didPlaceFirstGardenFurniture'):s['didPlaceFirstGardenFurniture']=True
    if old.get('didMoveFirstGardenFurniture'):s['didMoveFirstGardenFurniture']=True
    all_old_photos={p['id']:p for a in old_archives.values() for p in a.get('photos',[])}
    for identifier,a in archives.items():
        old_a=old_archives.get(identifier)
        if old_a and a.get('species')!=old_a.get('species'):raise HTTPException(422,'档案物种不可直接更换')
        preserve_initial_states(a,old_a)
        preserve_revisit_states(a,old_a)
        if not old_a and a.get('isBoundToRealPlant'):
            recognition=a.get('recognition') or {};label=recognition.get('species',{}).get('speciesId')
            if ALIASES.get(label)!=a.get('species') or label in CONTRACT['blockedSpeciesIds'] or recognition.get('score',0)<CONTRACT['confirmThreshold']: raise HTTPException(422,'物种身份不受支持或需补证')
            if not a.get('photos') or any(p.get('origin')=='example' for p in a['photos']):raise HTTPException(422,'真实档案需要自己的记录')
            if a['species'] not in old_species:
                old_species.add(a['species']);events.add('discovered:'+a['species']);stock(a['species'],1)
                award('species:'+label,10 if a['species']=='ginkgo' and old.get('didCompleteGinkgoExample') else 30,10 if a['species']=='ginkgo' and old.get('didCompleteGinkgoExample') else 30)
            else:award('specimen:'+identifier,10,10)
        for p in a.get('photos',[]):
            if p['id'] not in all_old_photos and p.get('isRevisit') and p.get('origin')=='camera' and a.get('isBoundToRealPlant'):
                if not (p.get('observationNote') or '').strip():raise HTTPException(422,'回访需要描述')
                award('revisit:'+p['id'],40,20)
    tasks=by_id(s.get('taskInstances')); old_tasks=by_id(old.get('taskInstances'))
    cycles=set()
    for identifier,t in tasks.items():
        definition=TASKS.get(t.get('definition',{}).get('id'))
        if not definition:raise HTTPException(422,'未知任务')
        old_t=old_tasks.get(identifier)
        if old_t and any(t.get(k)!=old_t.get(k) for k in ['archiveID','plantID','cycleID','issueLetterID']):raise HTTPException(422,'不能修改任务归属')
        if definition['template']=='observation':
            archive=archives.get(t.get('archiveID'))
            if not archive or archive.get('species') not in definition['speciesIDs']:raise HTTPException(422,'任务对象不匹配')
            cycle_id=t.get('cycleID') or 'legacy'
            key=(archive['id'],definition['id'],cycle_id)
            if key in cycles:raise HTTPException(422,'同周期任务重复')
            cycles.add(key)
            if not old_t:
                if cycle_id not in ['manual','legacy']:
                    valid=False;dt=datetime.fromtimestamp(now,TZ);mmdd=dt.month*100+dt.day
                    for w in definition.get('schedule',{}).get('windows',[]):
                        if cycle_id==f"window:{w['id']}:{dt.year}" and archive.get('observationCity')==w['city'] and w['startMonthDay']<=mmdd<=w['endMonthDay']:valid=True
                    if cycle_id.startswith('evidence:'):
                        photo=next((p for p in archive.get('photos',[]) if 'evidence:'+p['id']==cycle_id),None)
                        follow=definition.get('schedule',{}).get('evidenceFollowUp')
                        if photo and follow and (photo.get('origin')=='camera' or (photo.get('origin')=='library' and photo.get('confirmedState'))) and observed_revisit_stages(photo).intersection(follow['observedStageIDs']):
                            source_date=max(photo.get('capturedAt',now-EPOCH),(photo.get('confirmedState') or {}).get('confirmedAt',photo.get('capturedAt',now-EPOCH)))
                            elapsed=(now-(source_date+EPOCH))/86400
                            valid=follow['afterDays']<=elapsed<follow['expiresAfterDays']
                    if not valid:raise HTTPException(422,'任务邀请依据已失效')
            if t.get('virtualFinding') and not (old_t or {}).get('virtualFinding'):
                if (old_t or {}).get('realRecordID') or not t.get('readAt') or t.get('skippedAt') or t.get('expiredAt'):raise HTTPException(422,'此任务不能提交数字发现')
                award('letter-observation:'+t['issueLetterID'],10,10)
        if definition['template']=='environmentAdjustment' and t.get('adjustedAt') and not (old_t or {}).get('adjustedAt'):
            if t.get('plantID') not in objects:raise HTTPException(422,'环境任务对象不存在')
            reward=definition['rewards']['adjustment'];award('environment:'+identifier,reward['points'],reward['experience'])
        # A copied or tampered reward definition never changes server payouts.
        t['definition']=copy.deepcopy(definition)
    # Historical tasks/claims survive local deletions to prevent reward farming.
    s['taskInstances']=list(tasks.values())+[t for key,t in old_tasks.items() if key not in tasks]
    eligible=set()
    plants=[o for o in objects.values() if o['kind'] in PLANTS]
    if any(a.get('isBoundToRealPlant') for a in archives.values()):eligible.add('album-01')
    if plants:eligible.add('album-03')
    if any(p.get('isRevisit') and p.get('origin')=='camera' for a in archives.values() for p in a.get('photos',[])):eligible.add('album-05')
    if any(o.get('growth',0)>=15 for o in plants):eligible.add('album-06')
    if any(o.get('lastCareAt') for o in plants):eligible.add('album-09')
    if harvested:eligible.add('album-12')
    if any(o.get('growth',0)>=100 for o in plants):eligible.update(['album-19','album-24'])
    if len({o['kind'] for o in objects.values() if o['kind'] not in PLANTS})>=3:eligible.add('album-32')
    if s.get('didCompleteGinkgoExample'):eligible.add('album-33')
    for b in eligible-badges:award('badge:'+b,30,5)
    new_badges=eligible-badges;badges|=eligible
    dates=pairs(old.get('earnedBadgeDates'))
    for b in new_badges:dates[b]=now-EPOCH
    # Placing/retrieving is settled before purchases. The remaining increase
    # must be a known unlocked shop purchase, not a free inventory assignment.
    settle_harvest(old,s,now,harvest_intents,stock,award)
    just_granted_station=False
    if level(xp)>=BIRD_SHOP_LEVEL and BIRD_SHOP_UNLOCK_EVENT not in events:
        already_received=old.get('didAcknowledgeBirdUnlock') is True or old.get('didCompleteBirdShopGuide') is True or pairs(old.get('inventory')).get('birdStation',0)>0 or any(o.get('kind')=='birdStation' for o in before.values())
        if not already_received:
            stock('birdStation',1);just_granted_station=True
        events.add(BIRD_SHOP_UNLOCK_EVENT)
    requested=pairs(proposal.get('inventory'))
    for kind in set(inventory)|set(requested):
        if not isinstance(requested.get(kind,0),int) or requested.get(kind,0)<0:raise HTTPException(422,'库存无效')
        extra=requested.get(kind,0)-inventory.get(kind,0)
        # Older clients may not yet display this server-granted unlock.
        if kind=='birdStation' and just_granted_station:extra=max(0,extra)
        if extra<0:raise HTTPException(422,'库存减少没有对应物件')
        if extra:
            price=PRICES.get(kind)
            if not price or extra>100 or kind in PLANTS and kind not in old_species or level(xp)<max(BIRD_SHOP_LEVEL,REQUIRED.get(kind,1)):raise HTTPException(422,'库存增加没有合法来源')
            points-=price*extra;stock(kind,extra)
            if kind not in PLANTS:s['didCompleteBirdShopGuide']=True
    if old.get('didCompleteBirdShopGuide'):s['didCompleteBirdShopGuide']=True
    s['acknowledgedFurnitureUnlocks']=sorted(set(old.get('acknowledgedFurnitureUnlocks') or []) | {
        k for k in s.get('acknowledgedFurnitureUnlocks') or [] if k in PRICES and k not in PLANTS and level(xp)>=REQUIRED[k]
    })
    # Every newly dug soil cell costs 2; removing soil is free.
    old_cells={(x['column'],x['row']) for x in old.get('dugCells',[])}
    cells={(x['column'],x['row']) for x in s.get('dugCells',[])}
    paved={(x['column'],x['row']) for x in s.get('pavedCells') or []}
    for c,r in cells|paved:
        if type(c) is not int or type(r) is not int or (c,r) not in GRID_CELLS:raise HTTPException(422,'地块越界')
    if cells & paved:raise HTTPException(422,'土壤和道路不能重叠')
    points-=2*len(cells-old_cells)
    if points<0 or any(v<0 for v in inventory.values()):raise HTTPException(409,'积分或库存不足')
    s.update(points=points,experience=xp,level=level(xp),inventory=[v for pair in sorted(inventory.items()) for v in pair],experienceEvents=sorted(events),earnedBadgeIDs=sorted(badges),earnedBadgeDates=dates)
    if care_performed:s.update(careRewardDay=datetime.fromtimestamp(now,TZ).replace(hour=0,minute=0,second=0,microsecond=0).timestamp()-EPOCH,careRewardPoints=care_count)
    else:
        for k in ['careRewardDay','careRewardPoints']:
            if k in old:s[k]=old[k]
            else:s.pop(k,None)
    # Keep old receipts and accept new UI receipts only within settled earnings.
    prior=by_id(old.get('pendingRewardReceipts'));receipts=by_id(s.get('pendingRewardReceipts'))
    allowed_points=max(0,points-int(old.get('points',0)));allowed_xp=max(0,xp-int(old.get('experience') or 0))
    for key,r in list(receipts.items()):
        if key in prior:continue
        rp=sum(l.get('points',0) for l in r.get('lines',[]));rx=sum(l.get('experience',0) for l in r.get('lines',[]))
        if rp<0 or rx<0 or rp>allowed_points or rx>allowed_xp:receipts.pop(key,None)
        else:allowed_points-=rp;allowed_xp-=rx
    s['pendingRewardReceipts']=list(receipts.values())
    return s
