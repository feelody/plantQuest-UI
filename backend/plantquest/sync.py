import copy, hashlib, io, json, uuid
from pathlib import Path
from fastapi import Depends, HTTPException, UploadFile, Response
from pydantic import BaseModel, Field, ConfigDict
from sqlalchemy import select
from PIL import Image, ImageOps, UnidentifiedImageError
from .models import Garden, Mutation, LegacyClaim, Media, uid
from .security import cipher
from .economy import initial, settle, validate_snapshot, pairs, normalize_layout

class Write(BaseModel):
    model_config=ConfigDict(extra='forbid')
    requestId: uuid.UUID
    expectedRevision: int=Field(ge=0)
    snapshot: dict
    reason: str=Field(default='',max_length=80)
    importSourceId: uuid.UUID | None=None
    confirmedImport: bool=False
class BackupSetting(BaseModel):
    enabled: bool

class Storage:
    def __init__(self,settings):
        self.s=settings;self.secure=cipher(settings.data_key or settings.secret)
    def bucket(self):
        if not all([self.s.oss_endpoint,self.s.oss_bucket,self.s.oss_access_key,self.s.oss_secret]):raise HTTPException(503,'照片云备份尚未配置，原照片仍保留本机')
        import oss2
        return oss2.Bucket(oss2.Auth(self.s.oss_access_key,self.s.oss_secret),self.s.oss_endpoint,self.s.oss_bucket)
    def put(self,key,data):
        data=self.secure.encrypt(data)
        if self.s.storage=='local':
            p=self.s.media_root/key;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
        else:self.bucket().put_object(key,data,headers={'Content-Type':'application/octet-stream','x-oss-object-acl':'private'})
    def get(self,key):
        data=(self.s.media_root/key).read_bytes() if self.s.storage=='local' else self.bucket().get_object(key).read()
        return self.secure.decrypt(data)
    def delete(self,key):
        if self.s.storage=='local':(self.s.media_root/key).unlink(missing_ok=True)
        else:self.bucket().delete_object(key)

def install_sync(app,settings,db_session,authenticated,clock):
    secure=cipher(settings.data_key or settings.secret);storage=Storage(settings)
    def seal(value):return secure.encrypt(json.dumps(value,ensure_ascii=False,allow_nan=False,separators=(',',':')).encode()).decode()
    def open_value(value):return json.loads(secure.decrypt(value.encode())) if value else initial()
    def get_garden(db,user):
        row=db.scalar(select(Garden).where(Garden.user_id==user.id).with_for_update())
        if not row:
            row=Garden(user_id=user.id,snapshot=seal(initial()));db.add(row);db.flush()
        return row
    def exclusions(row):return json.loads(secure.decrypt(row.photo_exclusions.encode())) if row.photo_exclusions else []
    def envelope(row):return dict(revision=row.revision,snapshot=normalize_layout(open_value(row.snapshot)),photoBackupEnabled=bool(row.backup_enabled and settings.observation_uploads),photoBackupExcludedIDs=exclusions(row),serverTime=clock())
    @app.get('/api/v1/garden')
    def garden(user=Depends(authenticated),db=Depends(db_session)):
        return envelope(get_garden(db,user))
    @app.post('/api/v1/garden/mutations')
    def mutation(payload:Write,user=Depends(authenticated),db=Depends(db_session)):
        row=get_garden(db,user)  # serialize all requests for this account
        request_id=str(payload.requestId)
        hashed=hashlib.sha256(json.dumps(payload.model_dump(mode='json'),sort_keys=True,allow_nan=False).encode()).hexdigest()
        receipt=db.scalar(select(Mutation).where(Mutation.user_id==user.id,Mutation.request_id==request_id))
        if receipt:
            if receipt.payload_hash!=hashed:raise HTTPException(409,'重复请求的内容不一致')
            return open_value(receipt.response)
        if row.revision!=payload.expectedRevision:raise HTTPException(409,{'message':'花园已在其他设备更新，请刷新后处理本机待同步记录','revision':row.revision})
        try:validate_snapshot(payload.snapshot)
        except (TypeError,ValueError,KeyError,OverflowError):raise HTTPException(422,'存档格式无效')
        if payload.importSourceId:
            if not payload.confirmedImport or row.imported or row.revision!=0:raise HTTPException(409,'旧数据只能在空白云端花园确认导入一次')
            if db.get(LegacyClaim,str(payload.importSourceId)):raise HTTPException(409,'这份旧数据已归属其他账号')
            s=normalize_layout(payload.snapshot)
            # Explicit legacy trust boundary: bounded imported baseline, not validated historical earnings.
            if not isinstance(s.get('points',0),int) or not 0<=s.get('points',0)<=1000000:raise HTTPException(422,'旧积分超出迁移范围')
            if any(not isinstance(n,int) or n<0 or n>9999 for n in pairs(s.get('inventory')).values()):raise HTTPException(422,'旧库存超出迁移范围')
            s.pop('observationDrafts',None);s.pop('pendingRewardReceipts',None)
            # Pre-harvest saves have no trusted material/merchant history.
            for key in ['harvestMaterials','merchantJourney','merchantRedemption']:s.pop(key,None)
            for obj in s.get('objects',[]) + (s.get('retrievedPlants') or []):obj.pop('harvestBatch',None)
            row.imported=True;db.add(LegacyClaim(source_id=str(payload.importSourceId),user_id=user.id))
        else:
            try:s=settle(open_value(row.snapshot),payload.snapshot,clock(),payload.reason)
            except (TypeError,ValueError,KeyError,OverflowError):raise HTTPException(422,'存档格式无效')
        row.snapshot=seal(s);row.revision+=1
        result=envelope(row)
        db.add(Mutation(user_id=user.id,request_id=request_id,payload_hash=hashed,response=seal(result)))
        return result
    @app.patch('/api/v1/photo-backup')
    def backup(payload:BackupSetting,user=Depends(authenticated),db=Depends(db_session)):
        if payload.enabled and not settings.observation_uploads:raise HTTPException(403,'观察照片暂仅保存在本机，iCloud 备份将在后续版本提供')
        if payload.enabled and settings.storage!='local':storage.bucket()
        row=get_garden(db,user);row.backup_enabled=payload.enabled
        return {'enabled':row.backup_enabled}
    @app.get('/api/v1/media')
    def list_media(user=Depends(authenticated),db=Depends(db_session)):
        rows=db.scalars(select(Media).where(Media.user_id==user.id,Media.kind!='deleted')).all()
        return [{'id':r.id,'kind':r.kind,'photoId':r.client_photo_id,'size':r.size} for r in rows]
    @app.post('/api/v1/media')
    def upload(file:UploadFile,kind:str,photoId:uuid.UUID | None=None,restoreDeleted:bool=False,user=Depends(authenticated),db=Depends(db_session)):
        if kind not in ['avatar','observation']:raise HTTPException(422,'图片类型无效')
        if kind=='observation':
            if not settings.observation_uploads:raise HTTPException(403,'观察照片上云暂未开放')
            row=get_garden(db,user)
            if not row.backup_enabled:raise HTTPException(403,'照片备份尚未开启')
            if not photoId:raise HTTPException(422,'缺少照片 ID')
            excluded=exclusions(row)
            if str(photoId) in excluded:
                if not restoreDeleted:raise HTTPException(403,'已删除的云端副本不会自动重新备份，请明确选择备份历史照片')
                row.photo_exclusions=seal([p for p in excluded if p!=str(photoId)])
            snapshot=open_value(row.snapshot)
            if not any(p['id'].casefold()==str(photoId).casefold() for a in snapshot.get('archives',[]) for p in a.get('photos',[])):raise HTTPException(404,'照片记录不存在')
        data=file.file.read(8*1024*1024+1)
        if len(data)>8*1024*1024:raise HTTPException(413,'图片超过8MB')
        try:
            with Image.open(io.BytesIO(data)) as source:
                if source.format not in ['JPEG','PNG','WEBP'] or source.width*source.height>40000000:raise ValueError()
                image=ImageOps.exif_transpose(source).convert('RGB')
                if kind=='avatar':image=ImageOps.fit(image,(512,512))
                buffer=io.BytesIO();image.save(buffer,'JPEG',quality=90)
                cleaned=buffer.getvalue()  # no EXIF, GPS, original filename or metadata
        except (UnidentifiedImageError,ValueError,OSError,Image.DecompressionBombError):raise HTTPException(422,'图片无法读取或尺寸过大')
        existing=db.scalar(select(Media).where(Media.user_id==user.id,Media.kind==kind,Media.client_photo_id==str(photoId))) if photoId else None
        if existing:return {'id':existing.id,'size':existing.size}
        sizes=db.scalars(select(Media.size).where(Media.user_id==user.id)).all()
        if sum(sizes)+len(cleaned)>512*1024*1024:raise HTTPException(413,'当前账号云端图片额度已满')
        identifier=uid();key=f'{user.id}/{kind}/{identifier}.jpg'
        storage.put(key,cleaned)
        row=Media(id=identifier,user_id=user.id,kind=kind,object_key=key,size=len(cleaned),sha256=hashlib.sha256(cleaned).hexdigest(),created_at=clock(),client_photo_id=str(photoId) if photoId else None)
        try:
            db.add(row)
            if kind=='avatar':user.avatar_id=identifier;user.version+=1
            db.flush()
        except Exception:
            storage.delete(key);raise
        return {'id':identifier,'size':len(cleaned)}
    @app.get('/api/v1/media/{identifier}')
    def media(identifier:uuid.UUID,user=Depends(authenticated),db=Depends(db_session)):
        row=db.scalar(select(Media).where(Media.id==str(identifier),Media.user_id==user.id,Media.kind!='deleted'))
        if not row:raise HTTPException(404,'图片不存在')
        try:data=storage.get(row.object_key)
        except FileNotFoundError:raise HTTPException(404,'图片暂不可用')
        return Response(data,media_type='image/jpeg',headers={'Content-Disposition':'inline; filename="photo.jpg"'})
    @app.delete('/api/v1/media/{identifier}')
    def delete_media(identifier:uuid.UUID,user=Depends(authenticated),db=Depends(db_session)):
        row=db.scalar(select(Media).where(Media.id==str(identifier),Media.user_id==user.id,Media.kind!='deleted'))
        if not row:raise HTTPException(404,'图片不存在')
        storage.delete(row.object_key)
        if row.kind=='observation' and row.client_photo_id:
            garden=get_garden(db,user)
            garden.photo_exclusions=seal(sorted(set(exclusions(garden)+[row.client_photo_id])))
        if user.avatar_id==row.id:user.avatar_id=None;user.version+=1
        db.delete(row);return {'message':'云端副本已删除，本机原图不受影响'}
