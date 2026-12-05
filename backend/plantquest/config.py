from dataclasses import dataclass, field
import os
from pathlib import Path

@dataclass
class Settings:
    environment: str = field(default_factory=lambda: os.getenv("PQ_ENV", "production"))
    database_url: str = field(default_factory=lambda: os.getenv("PQ_DATABASE_URL", ""))
    secret: str = field(default_factory=lambda: os.getenv("PQ_SECRET", ""))
    data_key: str = field(default_factory=lambda: os.getenv("PQ_DATA_KEY", ""))
    public_url: str = field(default_factory=lambda: os.getenv("PQ_PUBLIC_URL", "https://plantquest.0517.online").rstrip("/"))
    public_signup: bool = field(default_factory=lambda: os.getenv("PQ_PUBLIC_SIGNUP", "false").lower() == "true")
    open_test_signup: bool = field(default_factory=lambda: os.getenv("PQ_OPEN_TEST_SIGNUP", "false").lower() == "true")
    mail_mode: str = field(default_factory=lambda: os.getenv("PQ_MAIL_MODE", "resend"))
    resend_key: str = field(default_factory=lambda: os.getenv("RESEND_API_KEY", ""))
    mail_from: str = field(default_factory=lambda: os.getenv("PQ_MAIL_FROM", "探植记 <no-reply@mail.0517.online>"))
    media_root: Path = field(default_factory=lambda: Path(os.getenv("PQ_MEDIA_ROOT", "/var/lib/plantquest/media")))
    storage: str = field(default_factory=lambda: os.getenv("PQ_STORAGE", "oss"))
    oss_endpoint: str = field(default_factory=lambda: os.getenv("PQ_OSS_ENDPOINT", ""))
    oss_bucket: str = field(default_factory=lambda: os.getenv("PQ_OSS_BUCKET", ""))
    oss_access_key: str = field(default_factory=lambda: os.getenv("PQ_OSS_ACCESS_KEY_ID", ""))
    oss_secret: str = field(default_factory=lambda: os.getenv("PQ_OSS_ACCESS_KEY_SECRET", ""))
    policy_version: str = field(default_factory=lambda: os.getenv("PQ_POLICY_VERSION", "2026-10-30"))
    support_email: str = field(default_factory=lambda: os.getenv("PQ_SUPPORT_EMAIL", ""))
    operator_name: str = field(default_factory=lambda: os.getenv("PQ_OPERATOR_NAME", ""))
    public_release_approved: bool = field(default_factory=lambda: os.getenv("PQ_PUBLIC_RELEASE_APPROVED", "false").lower() == "true")
    observation_uploads: bool = field(default_factory=lambda: os.getenv("PQ_OBSERVATION_UPLOADS_ENABLED", "false").lower() == "true")
    test_signup_emails: tuple[str, ...] = field(default_factory=lambda: tuple(v.strip().casefold() for v in os.getenv("PQ_TEST_SIGNUP_EMAILS", "").split(',') if v.strip()))
    # Injected clock/transport live on app.state in tests, never on an API route.
    def validate(self):
        if len(self.secret) < 32 or not self.database_url:
            raise ValueError("PQ_SECRET (32+ characters) and PQ_DATABASE_URL are required")
        if self.environment != "test":
            if len(self.data_key) < 32:
                raise ValueError("PQ_DATA_KEY (32+ characters) is required independently of the session signing key")
            if not self.database_url.startswith("postgresql+"):
                raise ValueError("Production requires PostgreSQL")
            if not self.public_url.startswith("https://"):
                raise ValueError("HTTPS public URL required")
            if self.mail_mode != "resend" or (self.public_signup or self.open_test_signup or self.test_signup_emails) and not self.resend_key:
                raise ValueError("Production requires configured Resend delivery")
            if (self.public_signup or self.open_test_signup) and not self.support_email:
                raise ValueError("Configure responsible operator contact before public signup")
            if self.public_signup and (not self.operator_name or not self.public_release_approved):
                raise ValueError("Public release requires confirmed operator identity, policy and hosting prerequisites")
        if self.storage == "local" and self.environment != "test":
            raise ValueError("Local media adapter is restricted to tests")
