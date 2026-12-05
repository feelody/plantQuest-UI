import asyncio, contextlib, html, io, json, secrets, time, hashlib
from pathlib import Path
from contextlib import asynccontextmanager
from typing import Literal
from uuid import UUID
from fastapi import FastAPI, Depends, HTTPException, Request, UploadFile, Response
from fastapi.responses import HTMLResponse
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, EmailStr, Field, ConfigDict, StrictBool
from sqlalchemy import create_engine, select, update, delete
from sqlalchemy.orm import sessionmaker
from sqlalchemy.exc import IntegrityError
from sqlalchemy.pool import StaticPool
import jwt
from .config import Settings
from .models import Base, User, Session, Challenge, Guardian, ChildConsent, Garden, Media, Mutation, Outbox, uid
from .security import digest, cipher, passwords, DUMMY_HASH, password_valid, rate_limit
from .mail import enqueue, deliver_one, verification_html
from .privacy import CHILD_POLICY_VERSION, document, render_html

class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
class Credentials(Strict):
    email: EmailStr
    password: str = Field(max_length=128)
class ChildDeclaration(Strict):
    agrees: StrictBool
    isGuardian: StrictBool
    policyVersion: str
class Registration(Credentials):
    ageBand: Literal["under14", "14plus"]
    guardianGrant: str | None = None
    acceptedPolicy: str
    childConsent: ChildDeclaration | None = None
class EmailRequest(Strict):
    email: EmailStr
class CodeRequest(Strict):
    challengeId: UUID
    code: str = Field(pattern=r"^\d{6}$")
class ResetRequest(CodeRequest):
    password: str = Field(max_length=128)
class Verification(ResetRequest): pass
class Refresh(Strict):
    refreshToken: str = Field(max_length=200)
class GuardianRequest(EmailRequest): pass
class GuardianApproval(Strict):
    token: str = Field(max_length=200)
    agrees: bool
    adultGuardian: bool
    policyVersion: str
class ProfileUpdate(Strict):
    version: int = Field(ge=0)
    displayName: str = Field(min_length=1, max_length=40)
    city: str = Field(max_length=80)
    presetAvatar: str = Field(max_length=40, default="sprout")
    clearAvatar: bool = False
class Confirmation(Strict):
    password: str = Field(max_length=128)
class DataReset(Confirmation):
    requestId: UUID
    confirmed: StrictBool


def create_app(settings=None, mail_transport=None, clock=time.time):
    settings = settings or Settings(); settings.validate()
    args = {"check_same_thread": False} if settings.database_url.startswith("sqlite") else {}
    options = {"poolclass": StaticPool} if ":memory:" in settings.database_url else {}
    engine = create_engine(settings.database_url, connect_args=args, pool_pre_ping=True, hide_parameters=True, **options)
    factory = sessionmaker(engine, expire_on_commit=False)
    Base.metadata.create_all(engine)
    async def worker():
        while True:
            from .maintenance import cleanup
            await asyncio.to_thread(cleanup, factory, settings, clock())
            if settings.resend_key or mail_transport:
                await asyncio.to_thread(deliver_one, factory, settings, mail_transport, clock())
            await asyncio.sleep(2)
    @asynccontextmanager
    async def lifespan(app):
        from .deletion import replay
        await asyncio.to_thread(replay,factory,settings)
        task = asyncio.create_task(worker()) if settings.environment != "test" else None
        yield
        if task:
            task.cancel()
            with contextlib.suppress(asyncio.CancelledError): await task
        engine.dispose()
    app = FastAPI(title="PlantQuest Account and Sync API", version="1.0.0", lifespan=lifespan,
                  docs_url="/docs" if settings.environment == "test" else None, redoc_url=None)
    app.state.settings = settings; app.state.factory = factory; app.state.clock = clock
    app.state.mail_transport = mail_transport
    @app.exception_handler(RequestValidationError)
    async def invalid_input(request,exc):
        # FastAPI's default validation response echoes input, including secrets.
        return JSONResponse(status_code=422,content={"detail":"输入格式不正确，请检查后重试"})
    def db_session():
        with factory() as db:
            try:
                yield db; db.commit()
            except Exception:
                db.rollback(); raise
    def now(): return clock()
    def email(value): return str(value).strip().casefold()
    def throttle(db, request, action, address="", count=10, period=600):
        # Never trust forwarding headers from arbitrary clients; uvicorn trusts loopback only.
        ip = request.client.host if request.client else "unknown"
        rate_limit(db, action+":ip:"+ip, count*5, period, now(), settings.data_key or settings.secret)
        if address: rate_limit(db, action+":email:"+address, count, period, now(), settings.data_key or settings.secret)
        db.commit()  # failed requests must still consume the throttle budget
    def seal(text): return cipher(settings.data_key or settings.secret).encrypt(text.encode()).decode()
    def unseal(text): return cipher(settings.data_key or settings.secret).decrypt(text.encode()).decode()
    def profile(user,db):
        consent=None
        if user.age_band=="under14":
            row=db.get(ChildConsent,user.id)
            legacy=db.get(Guardian,user.guardian_id) if user.guardian_id else None
            if row:consent=dict(approvedAt=row.approved_at,policyVersion=row.policy_version,method=row.method,identityVerified=False)
            elif legacy:consent=dict(approvedAt=legacy.approved_at,policyVersion=legacy.policy_version,method="guardian_email",identityVerified=False)
        return dict(id=user.id, email=unseal(user.email_cipher), displayName=unseal(user.display_name), city=unseal(user.city),
                    presetAvatar=user.preset_avatar, avatarId=user.avatar_id, version=user.version,childConsent=consent)
    def tokens(db, user, family=None):
        raw = secrets.token_urlsafe(48)
        row = Session(id=uid(), user_id=user.id, refresh_hash=digest(raw,settings.data_key or settings.secret), family=family or uid(), expires_at=now()+30*86400)
        db.add(row); db.flush()
        claims={"sub":user.id,"sid":row.id,"iss":"plantquest","aud":"plantquest-ios","iat":int(now()),"exp":int(now()+900)}
        return dict(accessToken=jwt.encode(claims,settings.secret,algorithm="HS256"),refreshToken=raw,expiresAt=now()+900,user=profile(user,db))
    def authenticated(request: Request, db=Depends(db_session)):
        header = request.headers.get("authorization", "")
        if not header.startswith("Bearer "): raise HTTPException(401,"请登录")
        try:
            claims = jwt.decode(header[7:], settings.secret, algorithms=["HS256"], audience="plantquest-ios", issuer="plantquest", options={"verify_exp":False,"verify_iat":False})
            if claims["exp"] <= now(): raise ValueError()
            session = db.get(Session, claims["sid"])
            # Serialize authenticated work against deletion for the same owner.
            user = db.scalar(select(User).where(User.id==claims["sub"]).with_for_update())
            if not session or session.revoked or session.user_id != claims["sub"] or session.expires_at <= now() or not user or user.deleted_at or not user.verified: raise ValueError()
            return user
        except (jwt.InvalidTokenError, KeyError, ValueError): raise HTTPException(401,"登录已失效，请重新登录")
    def find_user(db, address, hashed=False): return db.scalar(select(User).where(User.email==(address if hashed else digest(address,settings.data_key or settings.secret)), User.deleted_at.is_(None)))
    def new_challenge(db,address,purpose,send=True):
        db.execute(update(Challenge).where(Challenge.email==digest(address,settings.data_key or settings.secret), Challenge.purpose==purpose, Challenge.used.is_(False)).values(used=True))
        code=f"{secrets.randbelow(1000000):06d}"; identifier=uid()
        row=Challenge(id=identifier,email=digest(address,settings.data_key or settings.secret),purpose=purpose,code_hash=digest(identifier+":"+code,settings.data_key or settings.secret),expires_at=now()+600)
        db.add(row)
        if send:
            title="验证邮箱" if purpose=="verify" else "重置密码"
            enqueue(db,settings,address,"探植记 · "+title,f"你的{title}验证码是 {code}，10分钟内有效，仅可使用一次。\n若重新获取，请使用最新邮件中的验证码。\n如果不是你本人操作，请忽略。\n请勿向他人透露验证码或密码。",now(),html_body=verification_html(title,code))
        return {"challengeId":identifier,"message":"如果该邮箱可接收此请求，我们将发送验证码。"}
    def use_challenge(db,payload,purpose):
        row=db.scalar(select(Challenge).where(Challenge.id==str(payload.challengeId)).with_for_update())
        if not row or row.used or row.expires_at<=now() or row.purpose!=purpose or row.attempts>=5: raise HTTPException(400,"验证码无效或已过期")
        row.attempts+=1
        if not secrets.compare_digest(row.code_hash,digest(row.id+":"+payload.code,settings.data_key or settings.secret)):
            db.commit(); raise HTTPException(400,"验证码无效或已过期")
        row.used=True
        return row
    @app.middleware("http")
    async def security_headers(request,call_next):
        # Nginx also enforces upload limits before the request reaches Python.
        try: length=int(request.headers.get("content-length","0"))
        except ValueError: return Response(status_code=400)
        if length>12*1024*1024: return Response(status_code=413)
        response=await call_next(request)
        response.headers["Cache-Control"]="no-store"
        response.headers["X-Content-Type-Options"]="nosniff"
        response.headers["Referrer-Policy"]="no-referrer"
        response.headers["Content-Security-Policy"]="default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'"
        return response
    @app.get("/health")
    def health(): return {"status":"ok","publicSignup":settings.public_signup or settings.open_test_signup}
    @app.get("/api/v1/capabilities")
    def capabilities():
        configured=settings.storage=='local' and settings.environment=='test' or all([settings.oss_endpoint,settings.oss_bucket,settings.oss_access_key,settings.oss_secret])
        return {"avatarUpload":bool(configured),"photoBackup":bool(configured and settings.observation_uploads),
                "registrationMode":"public" if settings.public_signup else "open_test" if settings.open_test_signup else "test" if settings.test_signup_emails else "closed"}
    def signup_allowed(address=None):
        if settings.public_signup or settings.open_test_signup:return
        if address and address in settings.test_signup_emails:return
        raise HTTPException(503,"测试版仅向受邀邮箱开放" if settings.test_signup_emails else "公开注册尚未开放")
    @app.post("/api/v1/auth/register",status_code=202)
    def register(payload:Registration,request:Request,db=Depends(db_session)):
        address=email(payload.email)
        if payload.ageBand!="under14":signup_allowed(address)
        throttle(db,request,"register",address,count=3,period=3600)
        if payload.acceptedPolicy!=settings.policy_version: raise HTTPException(422,"请先阅读并同意当前隐私政策")
        password_valid(payload.password)
        guardian=None
        declaration=payload.childConsent
        if payload.ageBand=="under14":
            if declaration is not None:
                if not declaration.agrees or not declaration.isGuardian or declaration.policyVersion!=CHILD_POLICY_VERSION:
                    raise HTTPException(422,"请由监护人阅读并明确同意当前儿童隐私保护指引")
                signup_allowed(address)
            else:
                # Compatibility for older App builds already using email consent.
                guardian=db.scalar(select(Guardian).where(Guardian.grant_hash==digest(payload.guardianGrant or "",settings.data_key or settings.secret),Guardian.used.is_(False),Guardian.approved_at.is_not(None),Guardian.expires_at>now(),Guardian.policy_version==settings.policy_version).with_for_update())
                if not guardian:raise HTTPException(403,"请先完成监护人同意")
                signup_allowed(unseal(guardian.email))
        elif declaration is not None:
            raise HTTPException(422,"儿童授权仅适用于不满14岁的账号")
        user=find_user(db,address)
        if user and user.verified:
            # Never change an existing account's password during registration.
            return new_challenge(db,address,"verify",send=not user.verified)
        if guardian:
            guardian.used=True
            guardian.grant_cipher=None
        if user:
            # An email owner chooses the final password at verification. A prior
            # unverified registration must never install an attacker's password.
            if user.guardian_id and user.guardian_id != (guardian.id if guardian else None):
                db.execute(delete(Guardian).where(Guardian.id==user.guardian_id))
            user.age_band=payload.ageBand;user.guardian_id=guardian.id if guardian else None
        else:
            user=User(id=uid(),email=digest(address,settings.data_key or settings.secret),email_cipher=seal(address),display_name=seal("小禾"),city=seal(""),password_hash=passwords.hash(payload.password),created_at=now(),age_band=payload.ageBand,guardian_id=guardian.id if guardian else None)
            db.add(user);db.flush()
        db.execute(delete(ChildConsent).where(ChildConsent.user_id==user.id))
        if declaration is not None:
            db.add(ChildConsent(user_id=user.id,policy_version=CHILD_POLICY_VERSION,approved_at=now(),method="guardian_declaration_single_email"))
        return new_challenge(db,address,"verify")
    @app.post("/api/v1/auth/verify-email")
    def verify_email(payload:Verification,request:Request,db=Depends(db_session)):
        throttle(db,request,"verify",count=30)
        password_valid(payload.password)
        row=use_challenge(db,payload,"verify"); user=find_user(db,row.email,hashed=True)
        if not user or user.verified: raise HTTPException(400,"验证失败")
        user.password_hash=passwords.hash(payload.password)
        user.verified=True;db.flush()
        return tokens(db,user)
    @app.post("/api/v1/auth/login")
    def login(payload:Credentials,request:Request,db=Depends(db_session)):
        address=email(payload.email);throttle(db,request,"login",address,count=8)
        user=find_user(db,address)
        valid=passwords.verify(payload.password,user.password_hash if user else DUMMY_HASH)
        if not user or not valid: raise HTTPException(401,"邮箱或密码不正确")
        if not user.verified: raise HTTPException(403,"请先验证邮箱")
        return tokens(db,user)
    @app.post("/api/v1/auth/request-code",status_code=202)
    def request_code(payload:EmailRequest,request:Request,purpose:Literal["verify","reset"],db=Depends(db_session)):
        address=email(payload.email);throttle(db,request,"send-code",address,count=1,period=60)
        user=find_user(db,address)
        return new_challenge(db,address,purpose,send=bool(user and (purpose=="reset" and user.verified or purpose=="verify" and not user.verified)))
    @app.post("/api/v1/auth/reset-password")
    def reset_password(payload:ResetRequest,request:Request,db=Depends(db_session)):
        throttle(db,request,"reset",count=20);password_valid(payload.password)
        row=use_challenge(db,payload,"reset");user=find_user(db,row.email,hashed=True)
        if not user or not user.verified: raise HTTPException(400,"重置失败")
        user.password_hash=passwords.hash(payload.password)
        db.execute(update(Session).where(Session.user_id==user.id).values(revoked=True))
        return {"message":"密码已更新，请重新登录"}
    @app.post("/api/v1/auth/refresh")
    def refresh(payload:Refresh,db=Depends(db_session)):
        row=db.scalar(select(Session).where(Session.refresh_hash==digest(payload.refreshToken,settings.data_key or settings.secret)).with_for_update())
        if not row: raise HTTPException(401,"登录已失效")
        if row.revoked:
            db.execute(update(Session).where(Session.family==row.family).values(revoked=True));db.commit()
            raise HTTPException(401,"登录凭证已被使用，请重新登录")
        user=db.get(User,row.user_id)
        if row.expires_at<=now() or not user or user.deleted_at: raise HTTPException(401,"登录已失效")
        row.revoked=True;db.flush()
        return tokens(db,user,row.family)
    @app.post("/api/v1/auth/logout")
    def logout(payload:Refresh,db=Depends(db_session)):
        row=db.scalar(select(Session).where(Session.refresh_hash==digest(payload.refreshToken,settings.data_key or settings.secret)))
        if row: db.execute(update(Session).where(Session.family==row.family).values(revoked=True))
        return {"message":"已退出登录"}
    @app.get("/api/v1/me")
    def me(user=Depends(authenticated),db=Depends(db_session)): return profile(user,db)
    @app.patch("/api/v1/me")
    def update_profile(payload:ProfileUpdate,user=Depends(authenticated),db=Depends(db_session)):
        changed=db.execute(update(User).where(User.id==user.id,User.version==payload.version).values(display_name=seal(payload.displayName),city=seal(payload.city),preset_avatar=payload.presetAvatar,version=User.version+1))
        if changed.rowcount!=1: raise HTTPException(409,"资料已在其他设备更新，请刷新")
        db.expire(user)
        if payload.clearAvatar:user.avatar_id=None
        return profile(user,db)
    @app.post("/api/v1/me/delete")
    def delete_account(payload:Confirmation,request:Request,user=Depends(authenticated),db=Depends(db_session)):
        throttle(db,request,"delete-account",user.email,count=5)
        # Throttling commits its budget; re-lock after that commit so a concurrent
        # sync cannot restore data between the authorization check and deletion.
        db.refresh(user,with_for_update=True)
        if user.deleted_at is not None:raise HTTPException(401,"账号已注销")
        if not passwords.verify(payload.password,user.password_hash): raise HTTPException(401,"密码不正确")
        from .deletion import remember,purge
        remember(settings,user.id,now())
        purge(db,settings,user,now())
        return {"message":"账号已注销，媒体将在清理周期中删除"}
    @app.post("/api/v1/me/data/reset")
    def reset_account_data(payload:DataReset,request:Request,user=Depends(authenticated),db=Depends(db_session)):
        throttle(db,request,"reset-account-data",user.email,count=5)
        db.refresh(user,with_for_update=True)
        if user.deleted_at is not None:raise HTTPException(401,"账号已注销")
        if not payload.confirmed:raise HTTPException(422,"请先确认清除范围")
        if not passwords.verify(payload.password,user.password_hash):raise HTTPException(403,"密码不正确")
        from .data_reset import reset_garden
        return reset_garden(db,settings,user,str(payload.requestId),now())
    @app.post("/api/v1/me/child-consent/withdraw")
    def withdraw_child_consent(payload:Confirmation,request:Request,user=Depends(authenticated),db=Depends(db_session)):
        throttle(db,request,"withdraw-child-consent",user.email,count=5)
        db.refresh(user,with_for_update=True)
        if user.deleted_at is not None:raise HTTPException(401,"账号已注销")
        if user.age_band!="under14":raise HTTPException(409,"该账号没有儿童授权")
        if not passwords.verify(payload.password,user.password_hash):raise HTTPException(403,"密码不正确")
        from .deletion import remember,purge
        remember(settings,user.id,now());purge(db,settings,user,now())
        return {"message":"已撤回授权并注销云端账号，云端资料进入删除流程"}
    @app.post("/api/v1/guardian/request",status_code=202)
    def guardian_request(payload:GuardianRequest,request:Request,db=Depends(db_session)):
        address=email(payload.email);signup_allowed(address);throttle(db,request,"guardian",address,count=2,period=3600)
        poll=secrets.token_urlsafe(32);approval=secrets.token_urlsafe(32)
        row=Guardian(id=uid(),email=seal(address),poll_hash=digest(poll,settings.data_key or settings.secret),approval_hash=digest(approval,settings.data_key or settings.secret),expires_at=now()+86400,policy_version=settings.policy_version)
        db.add(row)
        enqueue(db,settings,address,"探植记 · 监护人同意请求",f"请由监护人阅读说明并决定是否允许儿童创建探植记账号。未同意前不会启用儿童云端账号。\n{settings.public_url}/guardian?token={approval}\n链接24小时有效。如非本人操作请忽略。",now(),ttl=86400)
        return {"pollToken":poll,"message":"已发送监护人确认请求"}
    @app.get("/guardian",response_class=HTMLResponse)
    def guardian_page(token:str=""):
        token=html.escape(token,quote=True)
        return f'''<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1"><meta charset="utf-8"><title>探植记 · 监护人确认</title><main style="max-width:560px;margin:40px auto;padding:24px;font:18px sans-serif"><h1>儿童账号与资料说明</h1><p>探植记保存邮箱、昵称、头像、城市及花园与观察记录。观察照片当前仅保存在设备，iCloud 备份将在后续提供。账号邮件由 Resend 投递。</p><p>你可以在账号中管理资料、删除云端照片或注销账号。联系：{html.escape(settings.support_email or '运营联系信息尚未配置，请暂勿确认')}</p><p>本页面版本：{html.escape(settings.policy_version)}。查看邮件不会自动同意。</p><form method="post" action="{html.escape(settings.public_url,quote=True)}/guardian/approve"><input type="hidden" name="token" value="{token}"><label><input name="agrees" type="checkbox" required>我已成年，是该儿童的监护人，并已阅读和同意上述数据处理说明。</label><p><button>确认同意</button></p></form></main>'''
    def approve_guardian(db,token):
        row=db.scalar(select(Guardian).where(Guardian.approval_hash==digest(token,settings.data_key or settings.secret),Guardian.expires_at>now(),Guardian.used.is_(False)).with_for_update())
        if not row: raise HTTPException(400,"链接已失效")
        if row.approved_at is None:
            grant=secrets.token_urlsafe(32);row.grant_hash=digest(grant,settings.data_key or settings.secret)
            row.grant_cipher=cipher(settings.data_key or settings.secret).encrypt(grant.encode()).decode();row.approved_at=now()
        return {"message":"已确认，请返回儿童的设备继续注册"}
    @app.post("/api/v1/guardian/approve")
    def guardian_approve(payload:GuardianApproval,db=Depends(db_session)):
        if not payload.agrees or not payload.adultGuardian or payload.policyVersion!=settings.policy_version: raise HTTPException(422,"需要监护人明确同意当前说明")
        return approve_guardian(db,payload.token)
    @app.post("/guardian/approve",response_class=HTMLResponse)
    async def guardian_form(request:Request,db=Depends(db_session)):
        form=await request.form()
        if form.get("agrees")!="on": raise HTTPException(422,"请明确同意")
        result=approve_guardian(db,str(form.get("token","")))
        return '<meta charset="utf-8"><p>'+result["message"]+'</p>'
    @app.post("/api/v1/guardian/status")
    def guardian_status(payload:dict,db=Depends(db_session)):
        row=db.scalar(select(Guardian).where(Guardian.poll_hash==digest(str(payload.get("pollToken","")),settings.data_key or settings.secret),Guardian.expires_at>now(),Guardian.used.is_(False)))
        if not row: raise HTTPException(400,"请求已失效")
        return {"approved":row.approved_at is not None,"grantToken":cipher(settings.data_key or settings.secret).decrypt(row.grant_cipher.encode()).decode() if row.grant_cipher else None}
    @app.get("/api/v1/privacy")
    def privacy_document(kind:Literal["general","children"]="general"):
        return document(settings,kind)
    @app.get("/privacy",response_class=HTMLResponse)
    def privacy_page():
        return render_html(document(settings))
    @app.get("/privacy/children",response_class=HTMLResponse)
    def children_privacy_page():
        return render_html(document(settings,"children"))
    from .sync import install_sync
    install_sync(app,settings,db_session,authenticated,clock)
    return app
