"""Password-confirmed garden erasure, including replay after backup restore.

Keep profile/avatar/consent and a monotonic garden revision. Reset receipts have
no observation data; retaining them makes delayed retries safe and idempotent.
"""
import json
from sqlalchemy import select, delete, update
from .models import Garden, Mutation, Media
from .security import cipher
from .economy import initial

RESET_RECEIPT = 'account-data-reset'

def apply_reset(db,settings,user,revision,request_id,now):
    secure=cipher(settings.data_key or settings.secret)
    seal=lambda value:secure.encrypt(json.dumps(value,ensure_ascii=False,separators=(',',':')).encode()).decode()
    row=db.scalar(select(Garden).where(Garden.user_id==user.id).with_for_update())
    if row is None:
        row=Garden(user_id=user.id,revision=0);db.add(row);db.flush()
    if row.revision < revision:
        row.snapshot=seal(initial());row.revision=revision
        row.imported=True;row.backup_enabled=False;row.photo_exclusions=seal([])
        # Deny access immediately; physical storage cleanup retries on failure.
        db.execute(update(Media).where(Media.user_id==user.id,Media.kind=='observation').values(kind='deleted'))
        db.execute(delete(Mutation).where(Mutation.user_id==user.id,Mutation.payload_hash!=RESET_RECEIPT))
    result=dict(revision=revision,snapshot=initial(),photoBackupEnabled=False,photoBackupExcludedIDs=[],serverTime=now)
    receipt=db.scalar(select(Mutation).where(Mutation.user_id==user.id,Mutation.request_id==request_id))
    if receipt is None:
        db.add(Mutation(user_id=user.id,request_id=request_id,payload_hash=RESET_RECEIPT,response=seal(result)))
    return result

def reset_garden(db,settings,user,request_id,now):
    receipt=db.scalar(select(Mutation).where(Mutation.user_id==user.id,Mutation.request_id==request_id))
    if receipt:
        if receipt.payload_hash!=RESET_RECEIPT:
            from fastapi import HTTPException
            raise HTTPException(409,'请求编号已用于其他操作')
        return json.loads(cipher(settings.data_key or settings.secret).decrypt(receipt.response.encode()))
    row=db.scalar(select(Garden).where(Garden.user_id==user.id).with_for_update())
    revision=(row.revision if row else 0)+1
    from .deletion import remember
    remember(settings,user.id,now,kind='garden-reset',revision=revision,requestId=request_id)
    return apply_reset(db,settings,user,revision,request_id,now)
