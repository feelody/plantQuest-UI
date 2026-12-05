import io, json, re, time, uuid
import pytest
from PIL import Image
from fastapi.testclient import TestClient
from sqlalchemy import select
from plantquest.app import create_app
from plantquest.config import Settings
from plantquest.models import User, Outbox, Challenge, Garden, ChildConsent, Guardian
from plantquest.security import cipher
from plantquest.mail import deliver_one
from plantquest.economy import initial

@pytest.fixture
def env(tmp_path):
    settings=Settings(environment='test',database_url='sqlite:///'+str(tmp_path/'test.sqlite'),secret='private-test-key-'*4,
                      public_signup=True,storage='local',media_root=tmp_path/'media',observation_uploads=True)
    clock=[time.time()];sent=[]
    app=create_app(settings,mail_transport=lambda p:sent.append(p) or 'test-provider-id',clock=lambda:clock[0])
    with TestClient(app) as client:
        yield app,client,clock,sent

def receive(env):
    app,client,clock,sent=env
    assert deliver_one(app.state.factory,app.state.settings,app.state.mail_transport,clock[0])
    return sent[-1]

def register(env,name='alice',**extra):
    app,c,clock,sent=env
    response=c.post('/api/v1/auth/register',json=dict(email=name+'@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30',**extra))
    assert response.status_code==202,response.text
    mail=receive(env);code=re.search(r'\b\d{6}\b',mail['text'])[0]
    result=c.post('/api/v1/auth/verify-email',json=dict(challengeId=response.json()['challengeId'],code=code,password='Plantquest123!'))
    assert result.status_code==200,result.text
    return result.json()

def headers(tokens):return {'Authorization':'Bearer '+tokens['accessToken']}
def write(c,t,s,revision=0,**extra):
    return c.post('/api/v1/garden/mutations',headers=headers(t),json=dict(requestId=str(uuid.uuid4()),expectedRevision=revision,snapshot=s,**extra))

def test_auth_rotation_and_replay(env):
    _,c,clock,_=env;t=register(env)
    assert c.get('/api/v1/me',headers=headers(t)).json()['email']=='alice@example.com'
    newer=c.post('/api/v1/auth/refresh',json={'refreshToken':t['refreshToken']}).json()
    assert c.get('/api/v1/me',headers=headers(t)).status_code==401
    assert c.get('/api/v1/me',headers=headers(newer)).status_code==200
    assert c.post('/api/v1/auth/refresh',json={'refreshToken':t['refreshToken']}).status_code==401
    assert c.get('/api/v1/me',headers=headers(newer)).status_code==401

def test_failed_login_is_limited(env):
    _,c,_,_=env;register(env)
    for _ in range(8):assert c.post('/api/v1/auth/login',json={'email':'alice@example.com','password':'wrong'}).status_code==401
    assert c.post('/api/v1/auth/login',json={'email':'alice@example.com','password':'wrong'}).status_code==429

def test_reset_invalidates_all_sessions(env):
    _,c,_,_=env;t=register(env)
    r=c.post('/api/v1/auth/request-code?purpose=reset',json={'email':'alice@example.com'})
    code=re.search(r'\b\d{6}\b',receive(env)['text'])[0]
    data=dict(challengeId=r.json()['challengeId'],code=code,password='NewPlantquest123!')
    assert c.post('/api/v1/auth/reset-password',json=data).status_code==200
    assert c.post('/api/v1/auth/reset-password',json=data).status_code==400
    assert c.get('/api/v1/me',headers=headers(t)).status_code==401
    assert c.post('/api/v1/auth/login',json={'email':'alice@example.com','password':'Plantquest123!'}).status_code==401
    assert c.post('/api/v1/auth/login',json={'email':'alice@example.com','password':data['password']}).status_code==200

def test_invalid_code_attempts_and_expiry(env):
    _,c,clock,_=env
    data=dict(email='alice@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30')
    r=c.post('/api/v1/auth/register',json=data);mail=receive(env);actual=re.search(r'\b\d{6}\b',mail['text'])[0]
    bad='000000' if actual!='000000' else '111111'
    for _ in range(5):assert c.post('/api/v1/auth/verify-email',json={'challengeId':r.json()['challengeId'],'code':bad,'password':'Plantquest123!'}).status_code==400
    assert c.post('/api/v1/auth/verify-email',json={'challengeId':r.json()['challengeId'],'code':actual,'password':'Plantquest123!'}).status_code==400
    clock[0]+=601
    assert c.post('/api/v1/auth/verify-email',json={'challengeId':r.json()['challengeId'],'code':actual,'password':'Plantquest123!'}).status_code==400

@pytest.mark.parametrize('purpose',['verify','resend','reset'])
def test_native_uppercase_uuid_accepts_correct_email_code(env,purpose):
    _,c,_,_=env
    if purpose=='reset':register(env,'native')
    if purpose in ('verify','resend'):
        response=c.post('/api/v1/auth/register',json=dict(email='native@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30'))
    else:
        response=c.post('/api/v1/auth/request-code?purpose=reset',json={'email':'native@example.com'})
    if purpose=='resend':
        receive(env)
        response=c.post('/api/v1/auth/request-code?purpose=verify',json={'email':'native@example.com'})
    code=re.search(r'\b\d{6}\b',receive(env)['text'])[0]
    # Foundation UUID.uuidString uses uppercase; PostgreSQL string IDs are lowercase.
    payload=dict(challengeId=response.json()['challengeId'].upper(),code=code,password='Plantquest123!')
    route='/api/v1/auth/reset-password' if purpose=='reset' else '/api/v1/auth/verify-email'
    result=c.post(route,json=payload)
    assert result.status_code==200,result.text
    assert c.post(route,json=payload).status_code==400  # still single use


def test_guardian_approval_is_separate_from_viewing_email(env):
    app,c,_,_=env
    payload=dict(email='child@example.com',password='Plantquest123!',ageBand='under14',acceptedPolicy='2026-10-30')
    assert c.post('/api/v1/auth/register',json=payload).status_code==403
    with app.state.factory() as db:assert db.scalar(select(User)) is None
    request=c.post('/api/v1/guardian/request',json={'email':'parent@example.com'}).json()
    mail=receive(env);token=mail['text'].split('token=')[1].split()[0]
    assert c.get('/guardian',params={'token':token}).status_code==200
    assert c.post('/api/v1/guardian/status',json=request).json()['approved'] is False
    approval=dict(token=token,agrees=True,adultGuardian=True,policyVersion='2026-10-30')
    assert c.post('/api/v1/guardian/approve',json=approval).status_code==200
    grant=c.post('/api/v1/guardian/status',json=request).json()['grantToken']
    payload['guardianGrant']=grant
    assert c.post('/api/v1/auth/register',json=payload).status_code==202
    payload['email']='other-child@example.com'
    assert c.post('/api/v1/auth/register',json=payload).status_code==403

def test_encryption_and_no_secret_in_responses(env):
    app,c,_,_=env;t=register(env)
    c.patch('/api/v1/me',headers=headers(t),json=dict(version=0,displayName='隐私昵称',city='杭州市',presetAvatar='sprout'))
    state=initial();state['gardenName']='秘密花园'
    assert write(c,t,state).status_code==200
    with app.state.factory() as db:
        u=db.scalar(select(User));g=db.scalar(select(Garden));mail=db.scalar(select(Outbox))
        assert 'alice@example.com' not in u.email and 'alice@example.com' not in u.email_cipher
        assert '隐私昵称' not in u.display_name and '杭州市' not in u.city
        assert '秘密花园' not in g.snapshot
        assert mail.encrypted_payload==''
        assert u.password_hash.startswith('$argon2id$')
    assert 'password' not in c.get('/api/v1/me',headers=headers(t)).text

def test_revision_idempotence_and_owner_isolation(env):
    _,c,_,_=env;a=register(env);b=register(env,'bob');s=initial();s['gardenName']='A的花园'
    body=dict(requestId=str(uuid.uuid4()),expectedRevision=0,snapshot=s)
    r=c.post('/api/v1/garden/mutations',headers=headers(a),json=body)
    assert r.status_code==200,r.text
    assert c.post('/api/v1/garden/mutations',headers=headers(a),json=body).json()==r.json()
    body['snapshot']['gardenName']='changed'
    assert c.post('/api/v1/garden/mutations',headers=headers(a),json=body).status_code==409
    assert write(c,a,s).status_code==409
    assert c.get('/api/v1/garden',headers=headers(b)).json()['snapshot'].get('gardenName') is None

def test_balances_are_server_owned(env):
    _,c,_,_=env;t=register(env);s=initial();s.update(points=999999,experience=900,level=10)
    r=write(c,t,s)
    assert r.status_code==200,r.text
    assert r.json()['snapshot']['points']==0 and r.json()['snapshot']['level']==1
    s=initial();s['inventory']=['ginkgo',999]
    assert write(c,t,s,revision=1).status_code==422

def test_legacy_import_once_and_global_source_claim(env):
    _,c,_,_=env;a=register(env);b=register(env,'bob');s=initial();s['points']=123
    source=str(uuid.uuid4())
    assert write(c,a,s,importSourceId=source,confirmedImport=True).status_code==200
    assert write(c,a,s,revision=1,importSourceId=source,confirmedImport=True).status_code==409
    assert write(c,b,s,importSourceId=source,confirmedImport=True).status_code==409

def image_bytes():
    output=io.BytesIO();image=Image.new('RGB',(30,40),'green')
    exif=Image.Exif();exif[270]='private-metadata';image.save(output,'JPEG',exif=exif)
    return output.getvalue()

def test_avatar_private_owner_and_metadata_removed(env):
    _,c,_,_=env;a=register(env);b=register(env,'bob')
    r=c.post('/api/v1/media?kind=avatar',headers=headers(a),files={'file':('private.jpg',image_bytes(),'image/jpeg')})
    assert r.status_code==200,r.text
    path='/api/v1/media/'+r.json()['id']
    assert c.get(path).status_code==401
    assert c.get(path,headers=headers(b)).status_code==404
    image=Image.open(io.BytesIO(c.get(path,headers=headers(a)).content))
    assert image.size==(512,512) and not image.getexif()
    assert c.delete(path,headers=headers(b)).status_code==404
    assert c.delete(path,headers=headers(a)).status_code==200
    assert c.get(path,headers=headers(a)).status_code==404

def test_photo_default_off_and_real_file_validation(env):
    _,c,_,_=env;t=register(env)
    r=c.post('/api/v1/media?kind=observation&photoId='+str(uuid.uuid4()),headers=headers(t),files={'file':('photo.jpg',image_bytes(),'image/jpeg')})
    assert r.status_code==403
    assert c.get('/api/v1/media',headers=headers(t)).json()==[]
    assert c.post('/api/v1/media?kind=avatar',headers=headers(t),files={'file':('fake.jpg',b'not an image','image/jpeg')}).status_code==422

def test_logout_delete_and_expiration(env):
    _,c,clock,_=env;t=register(env)
    clock[0]+=901
    assert c.get('/api/v1/me',headers=headers(t)).status_code==401
    newer=c.post('/api/v1/auth/refresh',json={'refreshToken':t['refreshToken']}).json()
    assert c.post('/api/v1/me/delete',headers=headers(newer),json={'password':'Plantquest123!'}).status_code==200
    assert c.get('/api/v1/me',headers=headers(newer)).status_code==401
    assert c.post('/api/v1/auth/refresh',json={'refreshToken':newer['refreshToken']}).status_code==401

def test_public_registration_gate(env):
    app,c,_,_=env;app.state.settings.public_signup=False
    assert c.post('/api/v1/auth/register',json=dict(email='test@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30')).status_code==503

def test_garden_earned_balances_and_clock_cannot_be_uploaded(env):
    _,c,clock,_=env;t=register(env)
    s=initial();s.update(didCompleteGinkgoExample=True,inventory=['ginkgo',1],points=999999)
    s['archives']=[dict(id=str(uuid.uuid4()),species='ginkgo',nickname='示例',isExample=True,isBoundToRealPlant=False,photos=[])]
    r=write(c,t,s);assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert s['points']==80 and s['experience']==25
    s['dugCells']=[dict(row=r,column=k) for r in range(7,10) for k in range(7,10)]
    r=write(c,t,s,revision=1);assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert s['points']==62
    plant=str(uuid.uuid4())
    s['inventory']=['ginkgo',0]
    s['objects']=[dict(id=plant,kind='ginkgo',anchor=dict(row=7,column=7),facesRight=False,growth=100,preciseGrowth=100,plantedAt=-1000000,lastCareAt=-1000000)]
    r=write(c,t,s,revision=2);assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert s['objects'][0]['growth']==0 and s['points']==92
    s['objects'][0]['lastCareAt']=123
    r=write(c,t,s,revision=3,reason='浇水');assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert s['objects'][0]['growth']==4
    assert s['objects'][0]['lastCareAt']==pytest.approx(clock[0]-978307200)
    s['objects'][0]['lastCareAt']=456
    assert write(c,t,s,revision=4,reason='浇水').status_code==409

def test_uploaded_photo_requires_explicit_optin_and_account_record(env):
    _,c,_,_=env;t=register(env);pid=str(uuid.uuid4())
    assert c.patch('/api/v1/photo-backup',headers=headers(t),json={'enabled':True}).status_code==200
    assert c.post('/api/v1/media?kind=observation&photoId='+pid,headers=headers(t),files={'file':('a.jpg',image_bytes(),'image/jpeg')}).status_code==404
    s=initial();s['archives']=[dict(id=str(uuid.uuid4()),species='ginkgo',nickname='旧观察',isExample=False,isBoundToRealPlant=True,photos=[dict(id=pid,origin='camera',imagePath='Photos/'+pid+'.jpg',capturedAt=1)])]
    assert write(c,t,s,importSourceId=str(uuid.uuid4()),confirmedImport=True).status_code==200
    result=c.post('/api/v1/media?kind=observation&photoId='+pid,headers=headers(t),files={'file':('a.jpg',image_bytes(),'image/jpeg')})
    assert result.status_code==200,result.text
    assert c.patch('/api/v1/photo-backup',headers=headers(t),json={'enabled':False}).status_code==200
    assert c.get('/api/v1/media/'+result.json()['id'],headers=headers(t)).status_code==200
    assert c.post('/api/v1/media?kind=observation&photoId='+pid,headers=headers(t),files={'file':('a.jpg',image_bytes(),'image/jpeg')}).status_code==403

def test_deletion_purges_snapshots_and_media(env):
    from plantquest.maintenance import cleanup
    from plantquest.models import Media, Mutation
    app,c,clock,_=env;t=register(env)
    assert write(c,t,initial()).status_code==200
    r=c.post('/api/v1/media?kind=avatar',headers=headers(t),files={'file':('a.jpg',image_bytes(),'image/jpeg')})
    assert r.status_code==200
    assert c.post('/api/v1/me/delete',headers=headers(t),json={'password':'Plantquest123!'}).status_code==200
    cleanup(app.state.factory,app.state.settings,clock[0])
    with app.state.factory() as db:
        assert db.scalar(select(Garden)) is None
        assert db.scalar(select(Media)) is None
        assert db.scalar(select(Mutation)) is None
        assert db.scalar(select(Challenge)) is None

def test_inflight_retries_do_not_duplicate_email(env):
    app,c,clock,sent=env
    c.post('/api/v1/auth/register',json=dict(email='alice@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30'))
    receive(env)
    assert not deliver_one(app.state.factory,app.state.settings,app.state.mail_transport,clock[0])
    assert len(sent)==1

def test_email_owner_replaces_unverified_preregistration_password(env):
    _,c,_,_=env
    r=c.post('/api/v1/auth/register',json=dict(email='victim@example.com',password='Attacker123!',ageBand='14plus',acceptedPolicy='2026-10-30'))
    code=re.search(r'\b\d{6}\b',receive(env)['text'])[0]
    r=c.post('/api/v1/auth/verify-email',json=dict(challengeId=r.json()['challengeId'],code=code,password='OwnerPassword123!'))
    assert r.status_code==200,r.text
    assert c.post('/api/v1/auth/login',json=dict(email='victim@example.com',password='Attacker123!')).status_code==401
    assert c.post('/api/v1/auth/login',json=dict(email='victim@example.com',password='OwnerPassword123!')).status_code==200

def test_public_snapshots_match_native_decode_fixture():
    from pathlib import Path
    fixture=json.loads((Path(__file__).parent/'fixtures/garden.json').read_text())
    assert fixture['snapshot']==initial()

def test_deleted_account_cannot_read_other_or_old_media(env):
    _,c,_,_=env;a=register(env);b=register(env,'bob')
    photo=c.post('/api/v1/media?kind=avatar',headers=headers(a),files={'file':('a.jpg',image_bytes(),'image/jpeg')}).json()['id']
    assert c.get('/api/v1/media/'+photo,headers=headers(b)).status_code==404
    assert c.delete('/api/v1/media/'+photo,headers=headers(b)).status_code==404
    assert c.post('/api/v1/me/delete',headers=headers(a),json={'password':'Plantquest123!'}).status_code==200
    for path in ['/api/v1/me','/api/v1/garden','/api/v1/media/'+photo]:
        assert c.get(path,headers=headers(a)).status_code==401

def test_queued_mail_is_purged_before_delivery_after_deletion(env):
    app,c,clock,sent=env;t=register(env)
    c.post('/api/v1/auth/request-code?purpose=reset',json={'email':'alice@example.com'})
    assert c.post('/api/v1/me/delete',headers=headers(t),json={'password':'Plantquest123!'}).status_code==200
    assert not deliver_one(app.state.factory,app.state.settings,app.state.mail_transport,clock[0])
    assert len(sent)==1

def test_validation_never_echoes_password_or_tokens(env):
    _,c,_,_=env
    secret='PRIVATE-PASSWORD-123'
    r=c.post('/api/v1/auth/register',json=dict(email='invalid',password=secret,ageBand='14plus',acceptedPolicy='2026-10-30'))
    assert r.status_code==422 and secret not in r.text and 'invalid' not in r.text

def test_production_public_gate_requires_explicit_release_configuration():
    options=dict(environment='production',database_url='postgresql+psycopg://unused/unused',secret='a'*64,data_key='b'*64,public_signup=False)
    Settings(**options).validate()  # private service can be installed before email/OSS are configured
    options.update(public_signup=True,resend_key='configured',support_email='2453798@tongji.edu.cn')
    with pytest.raises(ValueError,match='operator'):Settings(**options).validate()

def test_open_test_signup_requires_mail_delivery_and_privacy_contact():
    options=dict(environment='production',database_url='postgresql+psycopg://unused/unused',secret='a'*64,data_key='b'*64,
                 public_signup=False,open_test_signup=True,test_signup_emails=(),resend_key='',support_email='')
    with pytest.raises(ValueError,match='Resend'):Settings(**options).validate()
    options['resend_key']='configured'
    with pytest.raises(ValueError,match='contact'):Settings(**options).validate()
    options['support_email']='support@example.com'
    settings=Settings(**options);settings.validate()
    assert settings.public_release_approved is False

def test_cloud_photo_deletion_is_not_undone_by_automatic_backup(env):
    app,c,_,_=env;t=register(env);pid=str(uuid.uuid4())
    s=initial();s['archives']=[dict(id=str(uuid.uuid4()),species='ginkgo',nickname='树',isExample=False,isBoundToRealPlant=True,photos=[dict(id=pid,origin='camera',imagePath='Photos/'+pid+'.jpg',capturedAt=1)])]
    assert write(c,t,s,importSourceId=str(uuid.uuid4()),confirmedImport=True).status_code==200
    c.patch('/api/v1/photo-backup',headers=headers(t),json={'enabled':True})
    path='/api/v1/media?kind=observation&photoId='+pid
    image={'file':('a.jpg',image_bytes(),'image/jpeg')}
    result=c.post(path,headers=headers(t),files=image).json()
    from plantquest.models import Media
    with app.state.factory() as db:
        media=db.get(Media,result['id'])
        stored=(app.state.settings.media_root/media.object_key).read_bytes()
        assert not stored.startswith(b'\xff\xd8')  # encrypted outside the authenticated API
    assert c.delete('/api/v1/media/'+result['id'],headers=headers(t)).status_code==200
    assert pid in c.get('/api/v1/garden',headers=headers(t)).json()['photoBackupExcludedIDs']
    assert c.post(path,headers=headers(t),files=image).status_code==403
    assert c.post(path+'&restoreDeleted=true',headers=headers(t),files=image).status_code==200
    assert pid not in c.get('/api/v1/garden',headers=headers(t)).json()['photoBackupExcludedIDs']

def test_deletion_journal_reapplies_after_old_database_restore(env):
    from plantquest.deletion import remember,replay,journal_path
    app,c,clock,_=env;t=register(env)
    assert write(c,t,initial()).status_code==200
    remember(app.state.settings,t['user']['id'],clock[0])
    # Simulate an old database that still contains the account.
    journal=journal_path(app.state.settings).read_bytes()
    assert b'alice' not in journal and t['user']['id'].encode() not in journal
    replay(app.state.factory,app.state.settings)
    assert c.get('/api/v1/me',headers=headers(t)).status_code==401
    with app.state.factory() as db:
        assert db.scalar(select(Garden)) is None
        assert db.scalar(select(User)).deleted_at is not None

def test_invalid_nested_snapshot_is_rejected_without_server_error(env):
    _,c,_,_=env;t=register(env)
    for bad in [{'objects':[{'id':[]}]},{'dugCells':[{'column':'bad','row':0}]}]:
        assert write(c,t,dict(initial(),**bad)).status_code==422

def test_observation_uploads_can_be_disabled_independently_of_garden_sync(env):
    app,c,_,_=env;t=register(env)
    app.state.settings.observation_uploads=False
    assert c.get('/api/v1/capabilities').json()=={'avatarUpload':True,'photoBackup':False,'registrationMode':'public'}
    assert c.patch('/api/v1/photo-backup',headers=headers(t),json={'enabled':True}).status_code==403
    assert c.post('/api/v1/media?kind=observation&photoId='+str(uuid.uuid4()),headers=headers(t),files={'file':('a.jpg',image_bytes(),'image/jpeg')}).status_code==403
    assert write(c,t,initial()).status_code==200
    assert c.get('/api/v1/garden',headers=headers(t)).json()['photoBackupEnabled'] is False

def test_test_registration_is_email_allowlisted_and_never_enables_public_signup(env):
    app,c,_,_=env
    app.state.settings.public_signup=False;app.state.settings.test_signup_emails=('alice@example.com',)
    assert c.get('/health').json()['publicSignup'] is False
    assert c.get('/api/v1/capabilities').json()['registrationMode']=='test'
    t=register(env)
    assert t['user']['email']=='alice@example.com'
    data=dict(email='stranger@example.com',password='PrivatePassword123',ageBand='14plus',acceptedPolicy='2026-10-30')
    assert c.post('/api/v1/auth/register',json=data).status_code==503
    assert c.post('/api/v1/guardian/request',json={'email':'parent@example.com'}).status_code==503

def test_test_child_registration_requires_guardian_consent_and_child_email_verification(env):
    app,c,_,_=env
    app.state.settings.public_signup=False;app.state.settings.test_signup_emails=('parent@example.com',)
    data=dict(email='child@example.com',password='PrivatePassword123',ageBand='under14',acceptedPolicy='2026-10-30')
    assert c.post('/api/v1/auth/register',json=data).status_code==403

    with app.state.factory() as db:assert db.scalar(select(User)) is None
    request=c.post('/api/v1/guardian/request',json={'email':'parent@example.com'})
    assert request.status_code==202,request.text
    token=receive(env)['text'].split('token=')[1].split()[0]
    assert c.get('/guardian',params={'token':token}).status_code==200
    assert c.post('/api/v1/guardian/status',json=request.json()).json()['approved'] is False
    assert c.post('/api/v1/guardian/approve',json=dict(token=token,agrees=True,adultGuardian=True,policyVersion='2026-10-30')).status_code==200
    data['guardianGrant']=c.post('/api/v1/guardian/status',json=request.json()).json()['grantToken']
    registration=c.post('/api/v1/auth/register',json=data)
    assert registration.status_code==202,registration.text
    code=re.search(r'\b\d{6}\b',receive(env)['text'])[0]
    assert c.post('/api/v1/auth/login',json={'email':data['email'],'password':data['password']}).status_code==403
    verified=c.post('/api/v1/auth/verify-email',json=dict(challengeId=registration.json()['challengeId'],code=code,password=data['password']))
    assert verified.status_code==200 and verified.json()['user']['email']=='child@example.com'
    data['email']='second-child@example.com'
    assert c.post('/api/v1/auth/register',json=data).status_code==403


def single_email_child(env,address='child@example.com'):
    app,c,clock,_=env
    data=dict(email=address,password='Plantquest123!',ageBand='under14',acceptedPolicy=app.state.settings.policy_version,
              childConsent=dict(agrees=True,isGuardian=True,policyVersion='2026-10-31'))
    response=c.post('/api/v1/auth/register',json=data)
    assert response.status_code==202,response.text
    assert c.post('/api/v1/auth/login',json=dict(email=address,password=data['password'])).status_code==403
    mail=receive(env)
    assert mail['to']==address
    code=re.search(r'\b\d{6}\b',mail['text'])[0]
    result=c.post('/api/v1/auth/verify-email',json=dict(challengeId=response.json()['challengeId'],code=code,password=data['password']))
    assert result.status_code==200,result.text
    return result.json()


@pytest.mark.parametrize('declaration',[
    None,dict(agrees=False,isGuardian=True,policyVersion='2026-10-31'),
    dict(agrees=True,isGuardian=False,policyVersion='2026-10-31'),
    dict(agrees=True,isGuardian=True,policyVersion='old'),
    dict(agrees='true',isGuardian=True,policyVersion='2026-10-31'),
])
def test_single_email_child_requires_explicit_current_guardian_declaration(env,declaration):
    app,c,_,_=env
    response=c.post('/api/v1/auth/register',json=dict(email='child@example.com',password='Plantquest123!',ageBand='under14',acceptedPolicy='2026-10-30',childConsent=declaration))
    assert response.status_code in (403,422)
    with app.state.factory() as db:
        assert db.scalar(select(User)) is None
        assert db.scalar(select(ChildConsent)) is None
        assert db.scalar(select(Outbox)) is None


def test_single_email_child_records_declaration_and_requires_mail_verification(env):
    app,c,clock,sent=env
    tokens=single_email_child(env)
    assert len(sent)==1
    consent=tokens['user']['childConsent']
    assert consent==dict(approvedAt=clock[0],policyVersion='2026-10-31',method='guardian_declaration_single_email',identityVerified=False)
    assert c.get('/api/v1/me',headers=headers(tokens)).json()['childConsent']==consent
    login=c.post('/api/v1/auth/login',json=dict(email='child@example.com',password='Plantquest123!'))
    assert login.status_code==200 and login.json()['user']['childConsent']==consent
    with app.state.factory() as db:
        assert db.scalar(select(Guardian)) is None
        assert db.scalar(select(ChildConsent)).user_id==tokens['user']['id']
    assert c.get('/privacy/children').status_code==200
    assert '2026-10-31' in c.get('/privacy/children').text


def test_single_email_child_testing_still_requires_invited_registration_email(env):
    app,c,_,_=env
    app.state.settings.public_signup=False;app.state.settings.test_signup_emails=('child@example.com',)
    data=dict(email='uninvited@example.com',password='Plantquest123!',ageBand='under14',acceptedPolicy='2026-10-30',
              childConsent=dict(agrees=True,isGuardian=True,policyVersion='2026-10-31'))
    assert c.post('/api/v1/auth/register',json=data).status_code==503
    with app.state.factory() as db:assert db.scalar(select(ChildConsent)) is None
    assert single_email_child(env)['user']['email']=='child@example.com'
    assert c.get('/health').json()['publicSignup'] is False


def test_child_consent_withdrawal_deletes_data_revokes_sessions_and_survives_restore(env):
    from plantquest.deletion import replay
    app,c,clock,_=env;t=single_email_child(env)
    assert write(c,t,initial()).status_code==200
    second=c.post('/api/v1/auth/login',json=dict(email='child@example.com',password='Plantquest123!')).json()
    assert c.post('/api/v1/me/child-consent/withdraw',headers=headers(t),json={'password':'wrong'}).status_code==403
    assert c.get('/api/v1/me',headers=headers(t)).status_code==200
    with app.state.factory() as db:
        # Snapshot represents a pre-withdrawal backup, restored later below.
        user=db.scalar(select(User));saved={column.name:getattr(user,column.name) for column in User.__table__.columns}
    assert c.post('/api/v1/me/child-consent/withdraw',headers=headers(t),json={'password':'Plantquest123!'}).status_code==200
    for session in [t,second]:
        assert c.get('/api/v1/me',headers=headers(session)).status_code==401
        assert c.get('/api/v1/garden',headers=headers(session)).status_code==401
        assert c.post('/api/v1/auth/refresh',json={'refreshToken':session['refreshToken']}).status_code==401
    assert c.post('/api/v1/auth/login',json=dict(email='child@example.com',password='Plantquest123!')).status_code==401
    with app.state.factory() as db:
        assert db.scalar(select(ChildConsent)) is None
        assert db.scalar(select(Garden)) is None
        assert db.scalar(select(Challenge)) is None
        assert db.scalar(select(Outbox)) is None
        user=db.get(User,t['user']['id'])
        for key,value in saved.items():setattr(user,key,value)
        db.add(ChildConsent(user_id=user.id,policy_version='2026-10-31',approved_at=clock[0],method='guardian_declaration_single_email'))
        db.commit()
    replay(app.state.factory,app.state.settings)
    with app.state.factory() as db:
        assert db.get(User,t['user']['id']).deleted_at is not None
        assert db.scalar(select(ChildConsent)) is None


def test_regular_account_cannot_use_child_withdrawal(env):
    _,c,_,_=env;t=register(env)
    assert t['user']['childConsent'] is None
    assert c.post('/api/v1/me/child-consent/withdraw',headers=headers(t),json={'password':'Plantquest123!'}).status_code==409
    assert c.get('/api/v1/me',headers=headers(t)).status_code==200


def test_open_test_signup_allows_unlisted_adult_and_child_accounts(env):
    app,c,_,_=env
    app.state.settings.public_signup=False;app.state.settings.open_test_signup=True
    app.state.settings.test_signup_emails=()
    assert c.get('/health').json()['publicSignup'] is True
    assert c.get('/api/v1/capabilities').json()['registrationMode']=='open_test'
    assert register(env,'unlisted-adult')['user']['email']=='unlisted-adult@example.com'
    data=dict(email='unlisted-child@example.com',password='Plantquest123!',ageBand='under14',acceptedPolicy='2026-10-30')
    assert c.post('/api/v1/auth/register',json=data).status_code==403
    assert single_email_child(env,'unlisted-child@example.com')['user']['childConsent']['identityVerified'] is False
    assert app.state.settings.public_signup is False and app.state.settings.public_release_approved is False
    app.state.settings.open_test_signup=False
    assert c.get('/api/v1/capabilities').json()['registrationMode']=='closed'
    data.update(email='another@example.com',ageBand='14plus')
    assert c.post('/api/v1/auth/register',json=data).status_code==503


def test_open_test_signup_still_limits_repeated_registration(env):
    app,c,_,_=env
    app.state.settings.public_signup=False;app.state.settings.open_test_signup=True;app.state.settings.test_signup_emails=()
    data=dict(email='repeat@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30')
    for _ in range(3):assert c.post('/api/v1/auth/register',json=data).status_code==202
    assert c.post('/api/v1/auth/register',json=data).status_code==429


def test_native_and_web_privacy_use_same_content_and_escape_operator(env):
    app,c,_,_=env
    app.state.settings.support_email='privacy@example.com'
    app.state.settings.operator_name='<script>not-markup</script>'
    for kind,route in [('general','/privacy'),('children','/privacy/children')]:
        response=c.get('/api/v1/privacy',params={'kind':kind})
        assert response.status_code==200
        policy=response.json();page=c.get(route).text
        assert policy['title'] in page and policy['version'] in page
        assert policy['revisionDate']=='2026-11-02'
        assert policy['version']==('2026-10-31' if kind=='children' else '2026-10-30')
        assert 'privacy@example.com' in page and 'Resend' in page
        assert '<script>not-markup</script>' not in page
        for section in policy['sections']:
            assert section['heading'] in page
        assert response.headers['cache-control']=='no-store'
    assert c.get('/api/v1/privacy?kind=unknown').status_code==422


@pytest.mark.parametrize('purpose',['verify','reset'])
def test_verification_mail_sends_matching_html_and_plain_text(env,monkeypatch,purpose):
    from types import SimpleNamespace
    from plantquest.mail import verification_html
    app,c,clock,_=env
    if purpose=='reset':register(env,'styled')
    if purpose=='verify':
        result=c.post('/api/v1/auth/register',json=dict(email='styled@example.com',password='Plantquest123!',ageBand='14plus',acceptedPolicy='2026-10-30'))
    else:
        result=c.post('/api/v1/auth/request-code?purpose=reset',json={'email':'styled@example.com'})
    assert result.status_code==202
    sent=[]
    def fake_post(url,**kwargs):
        sent.append(kwargs['json'])
        return SimpleNamespace(raise_for_status=lambda:None,json=lambda:{'id':'fake-provider'})
    monkeypatch.setattr('plantquest.mail.httpx.post',fake_post)
    assert deliver_one(app.state.factory,app.state.settings,None,clock[0])
    payload=sent[0];code=re.search(r'\b\d{6}\b',payload['text'])[0]
    assert code in payload['html'] and payload['to']==['styled@example.com']
    assert '<img' not in payload['html'] and '<script' not in payload['html']
    assert '十分钟' in payload['html'] and '最新邮件' in payload['html']
    with app.state.factory() as db:
        assert all(row.encrypted_payload=='' for row in db.scalars(select(Outbox)))
    assert not deliver_one(app.state.factory,app.state.settings,None,clock[0])
    assert '&lt;script&gt;' in verification_html('<script>','123456')


def test_first_furniture_gift_is_settled_once_and_survives_older_clients(env):
    _,c,_,_=env;t=register(env)
    s=initial()
    s.update(didCompleteGinkgoExample=True,didReceiveFirstGardenFurniture=True,inventory=['ginkgo',1,'stool',1])
    s['archives']=[dict(id=str(uuid.uuid4()),species='ginkgo',nickname='示例',isExample=True,isBoundToRealPlant=False,photos=[])]
    r=write(c,t,s);assert r.status_code==200,r.text
    s=r.json()['snapshot']
    from plantquest.economy import pairs
    assert pairs(s['inventory'])['stool']==1
    # Another device retrying the step cannot award another item, even if its
    # proposed inventory or receipt list has been changed.
    s['experienceEvents']=[]
    r=write(c,t,s,revision=1);assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert pairs(s['inventory'])['stool']==1
    s.pop('didReceiveFirstGardenFurniture',None)
    r=write(c,t,s,revision=2);assert r.status_code==200,r.text
    s=r.json()['snapshot'];assert s['didReceiveFirstGardenFurniture'] is True
    s['didReceiveFirstGardenFurniture']=True
    r=write(c,t,s,revision=3);assert r.status_code==200,r.text
    assert pairs(r.json()['snapshot']['inventory'])['stool']==1


def test_first_furniture_gift_requires_completed_teaching(env):
    _,c,_,_=env;t=register(env)
    s=initial();s['didReceiveFirstGardenFurniture']=True
    r=write(c,t,s);assert r.status_code==200,r.text
    from plantquest.economy import pairs
    assert pairs(r.json()['snapshot']['inventory']).get('stool',0)==0


def test_clear_garden_retains_account_and_profile_and_blocks_stale_retries(env):
    from plantquest.models import Mutation
    from plantquest.maintenance import cleanup
    app,c,clock,_=env;t=register(env);other=register(env,'other')
    assert c.patch('/api/v1/me',headers=headers(t),json=dict(version=0,displayName='保留昵称',city='上海市',presetAvatar='2')).status_code==200
    avatar=c.post('/api/v1/media?kind=avatar',headers=headers(t),files={'file':('avatar.jpg',image_bytes(),'image/jpeg')}).json()['id']
    profile=c.get('/api/v1/me',headers=headers(t)).json()
    pid=str(uuid.uuid4());s=initial();s['points']=123;s['inventory']=['ginkgo',2]
    s['archives']=[dict(id=str(uuid.uuid4()),species='ginkgo',nickname='待清除植物',isExample=False,isBoundToRealPlant=True,
                       photos=[dict(id=pid,origin='camera',imagePath='Photos/'+pid+'.jpg',capturedAt=1)])]
    old_id=str(uuid.uuid4())
    old_payload=dict(requestId=old_id,expectedRevision=0,snapshot=s,importSourceId=str(uuid.uuid4()),confirmedImport=True)
    assert c.post('/api/v1/garden/mutations',headers=headers(t),json=old_payload).status_code==200
    assert c.patch('/api/v1/photo-backup',headers=headers(t),json={'enabled':True}).status_code==200
    photo=c.post('/api/v1/media?kind=observation&photoId='+pid,headers=headers(t),files={'file':('photo.jpg',image_bytes(),'image/jpeg')}).json()['id']
    data=dict(requestId=str(uuid.uuid4()),password='Plantquest123!',confirmed=True)
    assert c.post('/api/v1/me/data/reset',json=data).status_code==401
    assert c.post('/api/v1/me/data/reset',headers=headers(t),json={**data,'password':'wrong'}).status_code==403
    assert c.post('/api/v1/me/data/reset',headers=headers(t),json={**data,'confirmed':False}).status_code==422
    assert c.get('/api/v1/garden',headers=headers(t)).json()['snapshot']['points']==123
    result=c.post('/api/v1/me/data/reset',headers=headers(t),json=data)
    assert result.status_code==200,result.text
    cleared=result.json();assert cleared['revision']==2 and cleared['snapshot']['points']==0
    assert cleared['snapshot']['archives']==[] and cleared['snapshot']['inventory']==[] and cleared['snapshot']['objects']==[]
    assert cleared['photoBackupEnabled'] is False
    assert c.get('/api/v1/me',headers=headers(t)).json()==profile
    assert c.get('/api/v1/media/'+photo,headers=headers(t)).status_code==404
    assert c.get('/api/v1/media/'+avatar,headers=headers(t)).status_code==200
    assert [r['id'] for r in c.get('/api/v1/media',headers=headers(t)).json()]==[avatar]
    assert c.post('/api/v1/garden/mutations',headers=headers(t),json=old_payload).status_code==409
    assert write(c,t,s,revision=2,importSourceId=str(uuid.uuid4()),confirmedImport=True).status_code==409
    assert c.get('/api/v1/garden',headers=headers(other)).json()['revision']==0
    # A delayed duplicate is a receipt lookup, never another reset of new work.
    fresh={**cleared['snapshot']};fresh['gardenName']='清除后的新花园'
    assert write(c,t,fresh,revision=2).status_code==200
    assert c.post('/api/v1/me/data/reset',headers=headers(t),json=data).json()==cleared
    assert c.get('/api/v1/garden',headers=headers(t)).json()['snapshot']['gardenName']=='清除后的新花园'
    cleanup(app.state.factory,app.state.settings,clock[0])
    from plantquest.models import Media
    with app.state.factory() as db:
        assert db.get(Media,photo) is None and db.get(Media,avatar) is not None
        assert db.scalar(select(Mutation).where(Mutation.request_id==old_id)) is None
    assert c.post('/api/v1/auth/login',json=dict(email='alice@example.com',password='Plantquest123!')).status_code==200


def test_clear_garden_is_replayed_after_pre_clear_database_restore(env):
    from plantquest.deletion import replay,journal_path
    from plantquest.models import Mutation
    app,c,clock,_=env;t=register(env)
    s=initial();s['points']=432
    assert write(c,t,s,importSourceId=str(uuid.uuid4()),confirmedImport=True).status_code==200
    with app.state.factory() as db:
        old_snapshot=db.get(Garden,t['user']['id']).snapshot
    data=dict(requestId=str(uuid.uuid4()),password='Plantquest123!',confirmed=True)
    assert c.post('/api/v1/me/data/reset',headers=headers(t),json=data).status_code==200
    journal=journal_path(app.state.settings).read_bytes()
    assert b'Plantquest123' not in journal and b'alice' not in journal and t['user']['id'].encode() not in journal
    with app.state.factory() as db:
        garden=db.get(Garden,t['user']['id']);garden.snapshot=old_snapshot;garden.revision=1
        db.execute(__import__('sqlalchemy').delete(Mutation));db.commit()
    replay(app.state.factory,app.state.settings)
    cleared=c.get('/api/v1/garden',headers=headers(t)).json()
    assert cleared['revision']==2 and cleared['snapshot']['points']==0
    assert c.get('/api/v1/me',headers=headers(t)).status_code==200
    fresh=cleared['snapshot'];fresh['gardenName']='恢复后的新进度'
    assert write(c,t,fresh,revision=2).status_code==200
    replay(app.state.factory,app.state.settings)
    assert c.get('/api/v1/garden',headers=headers(t)).json()['snapshot']['gardenName']=='恢复后的新进度'
    # The replay also recreates the reset receipt for a lost client response.
    assert c.post('/api/v1/me/data/reset',headers=headers(t),json=data).json()['revision']==2
    assert c.get('/api/v1/garden',headers=headers(t)).json()['revision']==3


def test_clear_garden_retains_child_authorization(env):
    _,c,_,_=env;t=single_email_child(env,'clear-child@example.com')
    profile=c.get('/api/v1/me',headers=headers(t)).json()
    result=c.post('/api/v1/me/data/reset',headers=headers(t),json=dict(requestId=str(uuid.uuid4()),password='Plantquest123!',confirmed=True))
    assert result.status_code==200,result.text
    assert c.get('/api/v1/me',headers=headers(t)).json()['childConsent']==profile['childConsent']
