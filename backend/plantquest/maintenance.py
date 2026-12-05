"""Bounded cleanup; failures leave the media row for a subsequent retry."""
from sqlalchemy import select, delete, or_
from .models import User, Media, Challenge, Guardian, Outbox, Limit

def cleanup(factory,settings,now):
    from .sync import Storage
    with factory() as db:
        ids=select(User.id).where(User.deleted_at.is_not(None))
        for media in db.scalars(select(Media).where(or_(Media.user_id.in_(ids),Media.kind=='deleted')).limit(20)):
            try:Storage(settings).delete(media.object_key)
            except Exception:continue
            db.delete(media)
        db.execute(delete(Challenge).where(Challenge.expires_at<now-86400))
        db.execute(delete(Guardian).where(Guardian.expires_at<now,Guardian.used.is_(False)))
        db.execute(delete(Outbox).where(Outbox.expires_at<now))
        db.execute(delete(Limit).where(Limit.reset_at<now))
        db.commit()
