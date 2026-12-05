"""Run as the dedicated OS user on the private server; no real email or accounts.

Creates and drops a UUID-named PostgreSQL schema. Never touches production rows.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json, re, shutil, tempfile, time, uuid
from datetime import datetime
from zoneinfo import ZoneInfo
from sqlalchemy import create_engine, text, select
from fastapi.testclient import TestClient
from plantquest.app import create_app
from plantquest.config import Settings
from plantquest.mail import deliver_one
from plantquest.models import Mutation, ChildConsent, Garden
from plantquest.economy import initial
from plantquest.harvest import EPOCH, MATERIALS
from plantquest.security import cipher


def check_harvest(client, headers, app, user_id, clock_values):
    """Seed only this smoke run's isolated schema; no production account data."""
    original_time = clock_values[0]
    clock_values[0] = datetime(2026, 10, 1, 9, tzinfo=ZoneInfo('Asia/Shanghai')).timestamp()
    now = clock_values[0]
    state = initial()
    state.update(city='杭州', didCompleteFirstGardenGuide=True, objects=[dict(
        id=str(uuid.uuid4()), kind='ginkgo', anchor=dict(column=5,row=5), facesRight=False,
        growth=100, preciseGrowth=100, plantedAt=now-EPOCH-10*86400, growthUpdatedAt=now-EPOCH-5*86400)])
    secure = cipher(app.state.settings.data_key or app.state.settings.secret)
    def seed(value):
        with app.state.factory() as db:
            row = db.get(Garden,user_id)
            row.snapshot = secure.encrypt(json.dumps(value).encode()).decode()
            revision = row.revision
            db.commit()
            return revision
    def submit(payload):
        return client.post('/api/v1/garden/mutations',headers=headers,json=payload)
    try:
        revision = seed(state)
        state['objects'][0]['lastHarvestAt'] = now-EPOCH
        payload = dict(requestId=str(uuid.uuid4()),expectedRevision=revision,snapshot=state,reason='收获果实')
        with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(lambda _:submit(payload),range(2)))
        assert [r.status_code for r in responses]==[200,200]
        assert responses[0].json()==responses[1].json()
        result=responses[0].json()
        assert result['revision']==revision+1 and result['snapshot']['harvestMaterials']=={'ginkgo':3}
        assert result['snapshot']['merchantJourney']['firstArrivedAt']==now-EPOCH
        state=json.loads(json.dumps(result['snapshot']))
        clock_values[0]+=1;state['objects'][0]['lastHarvestAt']=clock_values[0]-EPOCH
        denied=submit(dict(requestId=str(uuid.uuid4()),expectedRevision=result['revision'],snapshot=state,reason='收获果实'))
        assert denied.status_code==409 and denied.json()['detail']['code']=='harvest_action_rejected'
        assert client.get('/api/v1/garden',headers=headers).json()['revision']==result['revision']

        state=initial()
        state.update(harvestMaterials={key:100 for key in MATERIALS},merchantJourney=dict(seed=42,firstArrivedAt=now-EPOCH))
        revision=seed(state)
        state['merchantRedemption']=dict(id=str(uuid.uuid4()),visitIndex=0,kind='ginkgoRocker')
        state['inventory']=['ginkgoRocker',1]
        payload=dict(requestId=str(uuid.uuid4()),expectedRevision=revision,snapshot=state,reason='行商兑换')
        with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(lambda _:submit(payload),range(2)))
        assert [r.status_code for r in responses]==[200,200]
        assert responses[0].json()==responses[1].json()
        result=responses[0].json()
        assert result['revision']==revision+1
        assert result['snapshot']['harvestMaterials']['ginkgo']==88 and result['snapshot']['harvestMaterials']['camphor']==96
        assert result['snapshot']['inventory']==['ginkgoRocker',1]
        state=json.loads(json.dumps(result['snapshot']))
        state['merchantRedemption']['id']=str(uuid.uuid4());state['inventory']=['ginkgoRocker',2]
        clock_values[0]=now+48*3600
        denied=submit(dict(requestId=str(uuid.uuid4()),expectedRevision=result['revision'],snapshot=state,reason='行商兑换'))
        assert denied.status_code==409 and denied.json()['detail']['code']=='harvest_action_rejected'
        confirmed=client.get('/api/v1/garden',headers=headers).json()
        assert confirmed['revision']==result['revision'] and confirmed['snapshot']['harvestMaterials']['ginkgo']==88
    finally:
        clock_values[0]=original_time

def main():
    schema='pq_check_'+uuid.uuid4().hex
    url='postgresql+psycopg:///plantquest?host=/var/run/postgresql'
    engine=create_engine(url)
    with engine.begin() as db:db.execute(text('CREATE SCHEMA '+schema))
    root=Path(tempfile.mkdtemp(prefix='private-check-',dir='/var/lib/plantquest'))
    try:
        settings=Settings(environment='test',database_url=url+'&options=-csearch_path%3D'+schema,
                          secret='nonproduction-test-secret-'*3,public_signup=True,
                          media_root=root/'media',storage='local')
        sent=[];clock_values=[time.time()];clock=lambda:clock_values[0]
        app=create_app(settings,mail_transport=lambda payload:sent.append(payload) or 'fake',clock=clock)
        with TestClient(app) as client:
            response=client.post('/api/v1/auth/register',json=dict(email='isolated-check@example.com',password='PrivateCheck123!',ageBand='14plus',acceptedPolicy=settings.policy_version))
            assert response.status_code==202,response.status_code
            deliver_one(app.state.factory,settings,app.state.mail_transport,clock())
            code=re.search(r'\b\d{6}\b',sent[-1]['text'])[0]
            result=client.post('/api/v1/auth/verify-email',json=dict(challengeId=response.json()['challengeId'].upper(),code=code,password='PrivateCheck123!'))
            assert result.status_code==200,result.status_code
            token=result.json();headers={'Authorization':'Bearer '+token['accessToken']}
            snapshot=initial();payload=dict(requestId=str(uuid.uuid4()),expectedRevision=0,snapshot=snapshot)
            def submit(_):return client.post('/api/v1/garden/mutations',headers=headers,json=payload)
            with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(submit,range(2)))
            assert [r.status_code for r in responses]==[200,200]
            assert responses[0].json()==responses[1].json()
            assert responses[0].json()['revision']==1
            with app.state.factory() as db:assert len(db.scalars(select(Mutation)).all())==1
            check_harvest(client,headers,app,token['user']['id'],clock_values)
            def profile(_):return client.patch('/api/v1/me',headers=headers,json=dict(version=0,displayName='Private',city='杭州'))
            with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(profile,range(2)))
            assert sorted(r.status_code for r in responses)==[200,409]
            def refresh(_):return client.post('/api/v1/auth/refresh',json={'refreshToken':token['refreshToken']})
            with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(refresh,range(2)))
            assert sorted(r.status_code for r in responses)==[200,401]
            renewed=next(r.json() for r in responses if r.status_code==200)
            assert client.get('/api/v1/me',headers={'Authorization':'Bearer '+renewed['accessToken']}).status_code==401
            settings.public_signup=False;settings.test_signup_emails=('isolated-parent@example.com',)
            consent=client.post('/api/v1/guardian/request',json={'email':'isolated-parent@example.com'})
            assert consent.status_code==202
            deliver_one(app.state.factory,settings,app.state.mail_transport,clock())
            approval=sent[-1]['text'].split('token=')[1].split()[0]
            assert client.post('/api/v1/guardian/approve',json=dict(token=approval,agrees=True,adultGuardian=True,policyVersion=settings.policy_version)).status_code==200
            grant=client.post('/api/v1/guardian/status',json=consent.json()).json()['grantToken']
            def register_child(index):
                address=f'isolated-child-{index}@example.com'
                response=client.post('/api/v1/auth/register',json=dict(email=address,password='PrivateCheck123!',ageBand='under14',acceptedPolicy=settings.policy_version,guardianGrant=grant))
                return address,response
            with ThreadPoolExecutor(max_workers=2) as pool:children=list(pool.map(register_child,range(2)))
            assert sorted(response.status_code for _,response in children)==[202,403]
            child,registration=next((address,response) for address,response in children if response.status_code==202)
            deliver_one(app.state.factory,settings,app.state.mail_transport,clock())
            child_code=re.search(r'\b\d{6}\b',sent[-1]['text'])[0]
            child_session=client.post('/api/v1/auth/verify-email',json=dict(challengeId=registration.json()['challengeId'],code=child_code,password='PrivateCheck123!'))
            assert child_session.status_code==200 and child_session.json()['user']['email']==child
            settings.open_test_signup=True;settings.test_signup_emails=()
            assert client.get('/api/v1/capabilities').json()['registrationMode']=='open_test'
            assert client.get('/health').json()['publicSignup'] is True
            adult=client.post('/api/v1/auth/register',json=dict(email='open-adult@example.com',password='PrivateCheck123!',ageBand='14plus',acceptedPolicy=settings.policy_version))
            assert adult.status_code==202
            deliver_one(app.state.factory,settings,app.state.mail_transport,clock())
            adult_code=re.search(r'\b\d{6}\b',sent[-1]['text'])[0]
            assert client.post('/api/v1/auth/verify-email',json=dict(challengeId=adult.json()['challengeId'],code=adult_code,password='PrivateCheck123!')).status_code==200
            registration=client.post('/api/v1/auth/register',json=dict(email='isolated-single@example.com',password='PrivateCheck123!',ageBand='under14',acceptedPolicy=settings.policy_version,
                childConsent=dict(agrees=True,isGuardian=True,policyVersion='2026-10-31')))
            assert registration.status_code==202
            deliver_one(app.state.factory,settings,app.state.mail_transport,clock())
            single_code=re.search(r'\b\d{6}\b',sent[-1]['text'])[0]
            single=client.post('/api/v1/auth/verify-email',json=dict(challengeId=registration.json()['challengeId'],code=single_code,password='PrivateCheck123!')).json()
            assert single['user']['childConsent']['method']=='guardian_declaration_single_email'
            assert single['user']['childConsent']['identityVerified'] is False
            single_headers={'Authorization':'Bearer '+single['accessToken']}
            assert client.post('/api/v1/garden/mutations',headers=single_headers,json=dict(requestId=str(uuid.uuid4()),expectedRevision=0,snapshot=initial())).status_code==200
            def withdraw(_):
                return client.post('/api/v1/me/child-consent/withdraw',headers=single_headers,json={'password':'PrivateCheck123!'})
            with ThreadPoolExecutor(max_workers=2) as pool:responses=list(pool.map(withdraw,range(2)))
            assert sorted(response.status_code for response in responses)==[200,401]
            assert client.get('/api/v1/garden',headers=single_headers).status_code==401
            assert client.post('/api/v1/auth/refresh',json={'refreshToken':single['refreshToken']}).status_code==401
            with app.state.factory() as db:
                assert db.get(ChildConsent,single['user']['id']) is None
                assert db.get(Garden,single['user']['id']) is None
        print('PASS: PostgreSQL isolated harvest and merchant concurrency, expiry rollback, auth, idempotency, profile conflict, refresh replay and consent; fake email only')
    finally:
        with engine.begin() as db:db.execute(text('DROP SCHEMA '+schema+' CASCADE'))
        engine.dispose();shutil.rmtree(root)

if __name__=='__main__':main()
