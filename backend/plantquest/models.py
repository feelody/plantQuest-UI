import uuid
from sqlalchemy import String, Text, Float, Integer, Boolean, JSON, ForeignKey, UniqueConstraint
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

class Base(DeclarativeBase): pass

def uid(): return str(uuid.uuid4())

class User(Base):
    __tablename__ = "pq_users"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    email: Mapped[str] = mapped_column(String(254), unique=True)
    email_cipher: Mapped[str] = mapped_column(Text)
    password_hash: Mapped[str] = mapped_column(Text)
    verified: Mapped[bool] = mapped_column(Boolean, default=False)
    display_name: Mapped[str] = mapped_column(Text)
    city: Mapped[str] = mapped_column(Text)
    avatar_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
    preset_avatar: Mapped[str] = mapped_column(String(40), default="sprout")
    version: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[float] = mapped_column(Float)
    guardian_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
    age_band: Mapped[str] = mapped_column(String(16))
    deleted_at: Mapped[float | None] = mapped_column(Float, nullable=True)

class Session(Base):
    __tablename__ = "pq_sessions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"), index=True)
    refresh_hash: Mapped[str] = mapped_column(String(64), unique=True)
    family: Mapped[str] = mapped_column(String(36))
    expires_at: Mapped[float] = mapped_column(Float)
    revoked: Mapped[bool] = mapped_column(Boolean, default=False)

class Challenge(Base):
    __tablename__ = "pq_challenges"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    email: Mapped[str] = mapped_column(String(254), index=True)
    purpose: Mapped[str] = mapped_column(String(20))
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[float] = mapped_column(Float)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    used: Mapped[bool] = mapped_column(Boolean, default=False)

class Guardian(Base):
    __tablename__ = "pq_guardians"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    email: Mapped[str] = mapped_column(String(254))
    poll_hash: Mapped[str] = mapped_column(String(64), unique=True)
    approval_hash: Mapped[str] = mapped_column(String(64), unique=True)
    grant_hash: Mapped[str | None] = mapped_column(String(64), nullable=True, unique=True)
    grant_cipher: Mapped[str | None] = mapped_column(Text, nullable=True)
    approved_at: Mapped[float | None] = mapped_column(Float, nullable=True)
    used: Mapped[bool] = mapped_column(Boolean, default=False)
    expires_at: Mapped[float] = mapped_column(Float)
    policy_version: Mapped[str] = mapped_column(String(40))

class ChildConsent(Base):
    """An explicit declaration, not verified proof of a guardian relationship."""
    __tablename__ = "pq_child_consents"
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"), primary_key=True)
    policy_version: Mapped[str] = mapped_column(String(40))
    approved_at: Mapped[float] = mapped_column(Float)
    method: Mapped[str] = mapped_column(String(40))

class Outbox(Base):
    __tablename__ = "pq_mail_outbox"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    recipient_hash: Mapped[str] = mapped_column(String(64), index=True)
    encrypted_payload: Mapped[str] = mapped_column(Text)
    expires_at: Mapped[float] = mapped_column(Float)
    next_attempt: Mapped[float] = mapped_column(Float, default=0)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    sent_at: Mapped[float | None] = mapped_column(Float, nullable=True)
    provider_id: Mapped[str | None] = mapped_column(String(100), nullable=True)

class Limit(Base):
    __tablename__ = "pq_rate_limits"
    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    count: Mapped[int] = mapped_column(Integer, default=0)
    reset_at: Mapped[float] = mapped_column(Float)

class Garden(Base):
    __tablename__ = "pq_gardens"
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"), primary_key=True)
    revision: Mapped[int] = mapped_column(Integer, default=0)
    snapshot: Mapped[str] = mapped_column(Text, default="")
    imported: Mapped[bool] = mapped_column(Boolean, default=False)
    backup_enabled: Mapped[bool] = mapped_column(Boolean, default=False)
    photo_exclusions: Mapped[str] = mapped_column(Text, default="")

class Mutation(Base):
    __tablename__ = "pq_mutations"
    __table_args__ = (UniqueConstraint("user_id", "request_id"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"), index=True)
    request_id: Mapped[str] = mapped_column(String(36))
    payload_hash: Mapped[str] = mapped_column(String(64))
    response: Mapped[str] = mapped_column(Text)

class LegacyClaim(Base):
    __tablename__ = "pq_legacy_claims"
    source_id: Mapped[str] = mapped_column(String(36), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"))

class Media(Base):
    __tablename__ = "pq_media"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    user_id: Mapped[str] = mapped_column(ForeignKey("pq_users.id"), index=True)
    kind: Mapped[str] = mapped_column(String(16))
    object_key: Mapped[str] = mapped_column(String(180), unique=True)
    size: Mapped[int] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[float] = mapped_column(Float)
    client_photo_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
