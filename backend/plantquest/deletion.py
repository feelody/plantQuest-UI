"""Encrypted, fsynced deletion journal survives restoring an older database.

The journal and data key must be recovered before starting a restored instance.
No mailbox, photos, names or passwords are written into this journal.
"""
import fcntl, json, os
from pathlib import Path
from sqlalchemy import select, delete, update
from .models import User, Session, Challenge, Outbox, Mutation, Guardian, Garden, ChildConsent
from .security import cipher, digest

def journal_path(settings):
    return settings.media_root.parent/'deletions.log'

def remember(settings,user_id,now,**details):
    path=journal_path(settings);path.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
    value=cipher(settings.data_key or settings.secret).encrypt(json.dumps({'id':user_id,'at':now,**details}).encode())+b'\n'
    with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_APPEND,0o600),'ab') as file:
        fcntl.flock(file,fcntl.LOCK_EX);file.write(value);file.flush();os.fsync(file.fileno())

def purge(db,settings,user,now):
    secure=cipher(settings.data_key or settings.secret)
    seal=lambda text:secure.encrypt(text.encode()).decode()
    db.execute(update(Session).where(Session.user_id==user.id).values(revoked=True))
    db.execute(delete(Challenge).where(Challenge.email==user.email))
    db.execute(delete(Outbox).where(Outbox.recipient_hash==user.email))
    db.execute(delete(Mutation).where(Mutation.user_id==user.id))
    db.execute(delete(Garden).where(Garden.user_id==user.id))
    db.execute(delete(ChildConsent).where(ChildConsent.user_id==user.id))
    if user.guardian_id:
        guardian=db.get(Guardian,user.guardian_id)
        if guardian:
            key=digest(secure.decrypt(guardian.email.encode()).decode(),settings.data_key or settings.secret)
            db.execute(delete(Outbox).where(Outbox.recipient_hash==key))
            db.delete(guardian)
    user.guardian_id=None;user.age_band='deleted'
    user.deleted_at=now;user.display_name=seal('已注销');user.city=seal('');user.avatar_id=None
    user.email_cipher=seal('');user.email=f'deleted-{user.id}@invalid.local';user.password_hash='deleted'

def replay(factory,settings):
    path=journal_path(settings)
    if not path.exists():return
    secure=cipher(settings.data_key or settings.secret)
    with path.open('rb') as file, factory() as db:
        fcntl.flock(file,fcntl.LOCK_SH)
        for line in file:
            value=json.loads(secure.decrypt(line.strip()))
            user=db.scalar(select(User).where(User.id==value['id']).with_for_update())
            if user and user.deleted_at is None:
                if value.get('kind')=='garden-reset':
                    from .data_reset import apply_reset
                    apply_reset(db,settings,user,value['revision'],value['requestId'],value['at'])
                else:purge(db,settings,user,value['at'])
        db.commit()
