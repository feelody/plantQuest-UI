import json, html, time
import httpx
from sqlalchemy import select
from .models import Outbox, uid
from .security import cipher, digest

def verification_html(title,code):
    title=html.escape(title);code=html.escape(code)
    return f'''<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head><body style="margin:0;padding:24px 12px;background:#f5f3eb;color:#103d4b;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0"><tr><td align="center">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background:#fff9ed;border:1px solid #d5e5df;border-radius:24px;overflow:hidden">
<tr><td style="padding:28px 28px 20px;background:#103d4b;color:#fff9ed"><div style="font-size:25px;font-weight:700">探植记</div><div style="margin-top:8px;font-size:13px;color:#d9f3ed">PLANTQUEST · 发现一株植物，种下一座花园</div></td></tr>
<tr><td style="padding:28px"><h1 style="margin:0 0 12px;font-size:24px;line-height:1.5">{title}</h1><p style="margin:0 0 24px;font-size:15px;line-height:1.8">请回到探植记 App，输入下方六位验证码，完成本次操作。</p>
<div style="padding:22px 12px;text-align:center;background:#ddf5f1;border:1px solid #bdded6;border-radius:16px;font-family:Consolas,Menlo,monospace;font-size:34px;font-weight:700;letter-spacing:8px;color:#103d4b">{code}</div>
<p style="margin:18px 0 24px;font-size:14px;color:#57767a;line-height:1.8">十分钟内有效，仅可使用一次。若重新获取，请使用最新邮件中的验证码。</p>
<div style="padding-top:20px;border-top:1px solid #d5e5df;font-size:13px;line-height:1.8;color:#57767a">如果不是你本人操作，请忽略本邮件。<br>请勿向他人透露验证码或密码。</div></td></tr></table>
<p style="margin:18px 0 0;font-size:12px;color:#57767a">探植记 · 账号安全通知</p>
</td></tr></table></body></html>'''

def enqueue(db, settings, email, subject, text, now, ttl=600, html_body=None):
    payload={"to":email,"subject":subject,"text":text}
    if html_body is not None:payload["html"]=html_body
    item = Outbox(id=uid(), recipient_hash=digest(email.casefold(),settings.data_key or settings.secret), encrypted_payload=cipher(settings.data_key or settings.secret).encrypt(json.dumps(payload).encode()).decode(), expires_at=now+ttl, next_attempt=now)
    db.add(item)

def deliver_one(factory, settings, transport=None, now=None):
    now = time.time() if now is None else now
    with factory() as db:
        item = db.scalar(select(Outbox).where(Outbox.sent_at.is_(None), Outbox.next_attempt <= now, Outbox.expires_at > now).order_by(Outbox.next_attempt).with_for_update(skip_locked=True).limit(1))
        if not item: return False
        payload = json.loads(cipher(settings.data_key or settings.secret).decrypt(item.encrypted_payload.encode()))
        item.attempts += 1
        item.next_attempt = now + 60  # lease; same idempotency key survives crashes
        mail_id = item.id
        # Retain the row lock through delivery. Account deletion waits for an
        # already-started delivery and purges all remaining queued messages.
        try:
            if transport:
                provider_id = transport(payload)
            else:
                content={"from":settings.mail_from,"to":[payload["to"]],"subject":payload["subject"],"text":payload["text"]}
                if payload.get("html"):content["html"]=payload["html"]
                response = httpx.post("https://api.resend.com/emails", headers={"Authorization": f"Bearer {settings.resend_key}", "Idempotency-Key": f"plantquest/{mail_id}"},
                    json=content, timeout=15)
                response.raise_for_status(); provider_id = response.json()["id"]
            item.sent_at = now; item.provider_id = provider_id; item.encrypted_payload = ""
        except Exception:
            # Provider responses may contain personal data. Never print them.
            item.next_attempt = now + min(300, 15 * 2**min(item.attempts, 5))
        db.commit()
    return True
