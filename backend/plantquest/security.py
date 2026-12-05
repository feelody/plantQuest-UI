import hashlib, hmac, secrets, base64
from cryptography.fernet import Fernet
from pwdlib import PasswordHash
from fastapi import HTTPException
from sqlalchemy import select
from .models import Limit

passwords = PasswordHash.recommended()
DUMMY_HASH = passwords.hash("not-a-user-password-" + secrets.token_hex(16))

def digest(value: str, secret: str) -> str:
    return hmac.new(secret.encode(), value.encode(), hashlib.sha256).hexdigest()

def cipher(secret: str):
    return Fernet(base64.urlsafe_b64encode(hashlib.sha256(secret.encode()).digest()))

def rate_limit(db, key: str, limit: int, period: int, now: float, secret: str):
    # Fixed windows make a single atomic increment work across workers/restarts.
    from sqlalchemy.dialects.postgresql import insert as pg_insert
    from sqlalchemy.dialects.sqlite import insert as sq_insert
    window = int(now // period)
    hashed = digest(f"{key}:{window}", secret)
    stmt = (sq_insert if db.bind.dialect.name == "sqlite" else pg_insert)(Limit).values(key=hashed, count=1, reset_at=(window+1)*period)
    stmt = stmt.on_conflict_do_update(index_elements=[Limit.key], set_={"count": Limit.count+1}).returning(Limit.count)
    count = db.execute(stmt).scalar_one()
    if count > limit:
        db.commit()
        raise HTTPException(429, "操作太频繁，请稍后重试")

def password_valid(value: str):
    if len(value) < 10 or len(value) > 128 or not any(c.isalpha() for c in value) or not any(c.isdigit() for c in value):
        raise HTTPException(422, "密码需为10—128位，并包含字母与数字")
