"""Authoritative seasonal batches and deterministic, persisted merchant visits."""
import copy
import json
import os
import secrets
import uuid
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo
from fastapi import HTTPException

ROOT = Path(os.getenv('PQ_CONTENT_ROOT', Path(__file__).resolve().parents[2]))
CATALOG = json.loads((ROOT / 'PlantQuest/Resources/Content/v6-harvest.json').read_text())
MATERIALS = {m['id']: m for m in CATALOG['materials']}
FURNITURE = {f['id']: f for f in CATALOG['furniture']}
EPOCH = 978307200
TZ = ZoneInfo('Asia/Shanghai')


def reject_action(message):
    raise HTTPException(409, dict(code='harvest_action_rejected', message=message))


def season(material, city, now):
    year = datetime.fromtimestamp(now, TZ).year
    windows = material['windows'].get(city, material['windows']['default'])
    for y in (year - 1, year):
        for index, (start, last) in enumerate(windows):
            a = datetime(y, start // 100, start % 100, tzinfo=TZ).timestamp()
            b = (datetime(y + (last < start), last // 100, last % 100, tzinfo=TZ) + timedelta(days=1)).timestamp()
            if a <= now < b:
                return f"{material['id']}:{y}:{index}", a, b
    return None


def productive_seconds(identifier, start, end, tasks):
    intervals = sorted((max(start, t['issuedAt'] + EPOCH), min(end, t.get('recoveredAt', end - EPOCH) + EPOCH))
                       for t in tasks if t.get('plantID') == identifier
                       and t.get('definition', {}).get('template') == 'environmentAdjustment')
    cursor, paused = start, 0
    for a, b in intervals:
        lower = max(cursor, a)
        if b > lower:
            paused += b - lower
            cursor = b
    return max(0, end - start - paused)


def visit(journey, now):
    arrival = journey['firstArrivedAt'] + EPOCH
    if now < arrival or now - arrival >= 200 * 366 * 86400:
        return None
    rng, index, previous = journey['seed'], 0, []

    def random(count):
        nonlocal rng
        rng = (1664525 * rng + 1013904223) & 0xffffffff
        return rng % count

    while True:
        shuffled = list(FURNITURE)
        for i in range(len(shuffled) - 1, 0, -1):
            j = random(i + 1)
            shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
        offers = [k for k in shuffled if k not in previous][:2]
        offers += [k for k in shuffled if k not in offers][:3 - len(offers)]
        next_arrival = arrival + (CATALOG['minArrivalDays'] + random(CATALOG['maxArrivalDays'] - CATALOG['minArrivalDays'] + 1)) * 86400
        if now < next_arrival:
            return dict(index=index, arrivesAt=arrival, leavesAt=arrival + CATALOG['visitHours'] * 3600,
                        nextArrivesAt=next_arrival, offers=offers)
        previous, arrival, index = offers, next_arrival, index + 1


def settle_harvest(old, state, now, intents, stock, award):
    # These fields always start at the confirmed state, never client balances.
    materials = dict(old.get('harvestMaterials') or {})
    journey = copy.deepcopy(old.get('merchantJourney'))
    previous = {o['id']: o for o in old.get('objects', []) + (old.get('retrievedPlants') or [])}
    was_placed = {o['id'] for o in old.get('objects', [])}
    placed = {o['id'] for o in state.get('objects', [])}
    if any(o['id'] in intents and o['kind'] not in MATERIALS for o in state.get('objects', [])):
        reject_action('这株植物没有可收获的种实')
    for obj in state.get('objects', []) + (state.get('retrievedPlants') or []):
        material = MATERIALS.get(obj['kind'])
        if not material:
            obj.pop('harvestBatch', None)
            continue
        prior = previous.get(obj['id'], {})
        obj.pop('harvestBatch', None)
        if obj['id'] not in placed and obj['id'] not in was_placed:
            if prior.get('harvestBatch'):obj['harvestBatch'] = copy.deepcopy(prior['harvestBatch'])
            continue
        window = season(material, state.get('city', ''), now) if obj.get('growth', 0) >= 100 else None
        if window:
            key, start, _ = window
            batch = copy.deepcopy(prior.get('harvestBatch'))
            if not batch or batch['season'] != key:
                maturity = prior.get('growthUpdatedAt', now - EPOCH) + EPOCH if prior.get('growth', 0) >= 100 else now
                batch = dict(season=key, elapsed=0,
                             checkedAt=max(start, maturity, prior.get('lastHarvestAt', start - EPOCH) + EPOCH) - EPOCH,
                             ready=False)
            if obj['id'] not in was_placed:
                batch['checkedAt'] = now - EPOCH
            if not batch['ready'] and now >= batch['checkedAt'] + EPOCH:
                batch['elapsed'] = min(material['intervalHours'] * 3600,
                                       batch['elapsed'] + productive_seconds(obj['id'], batch['checkedAt'] + EPOCH, now, state.get('taskInstances') or []))
                batch['checkedAt'] = now - EPOCH
                batch['ready'] = batch['elapsed'] >= material['intervalHours'] * 3600
            obj['harvestBatch'] = batch
        if obj['id'] in intents:
            if not obj.get('harvestBatch', {}).get('ready'):
                reject_action('种实还没到收获时间')
            materials[material['id']] = materials.get(material['id'], 0) + material['amount']
            obj['lastHarvestAt'] = now - EPOCH
            obj['harvestBatch'].update(elapsed=0, checkedAt=now - EPOCH, ready=False)
            award('harvest:' + obj['id'] + ':' + str(now), p=20)
            if not journey:
                journey = dict(seed=secrets.randbelow(0xffffffff) + 1, firstArrivedAt=now - EPOCH)
    receipt = state.get('merchantRedemption')
    old_receipt = old.get('merchantRedemption')
    if receipt != old_receipt and receipt is not None:
        if not isinstance(receipt, dict) or not isinstance(receipt.get('id'), str):
            raise HTTPException(422, '兑换记录无效')
        try:uuid.UUID(receipt['id'])
        except (ValueError, AttributeError):raise HTTPException(422, '兑换记录无效')
        if type(receipt.get('visitIndex')) is not int or receipt['visitIndex'] < 0:
            raise HTTPException(422, '到访记录无效')
        item = FURNITURE.get(receipt.get('kind'))
        current = visit(journey, now) if journey else None
        if not current or not current['arrivesAt'] <= now < current['leavesAt']:
            reject_action('行商已经启程')
        if not item or receipt.get('visitIndex') != current['index'] or item['id'] not in current['offers']:
            reject_action('行商货物已经更新')
        if any(materials.get(k, 0) < count for k, count in item['recipe'].items()):
            reject_action('种实不足')
        for kind, count in item['recipe'].items():
            materials[kind] -= count
        stock(item['id'], 1)
        state['merchantRedemption'] = receipt
    elif old_receipt:
        state['merchantRedemption'] = copy.deepcopy(old_receipt)
    else:
        state.pop('merchantRedemption', None)
    if materials or old.get('harvestMaterials') is not None:
        state['harvestMaterials'] = materials
    else:
        state.pop('harvestMaterials', None)
    if journey:
        state['merchantJourney'] = journey
    else:
        state.pop('merchantJourney', None)
