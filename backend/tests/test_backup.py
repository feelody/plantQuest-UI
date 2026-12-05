import io, os
import pytest
from cryptography.exceptions import InvalidTag
from plantquest.backup import encrypt,decrypt

def test_authenticated_backup_detects_tampering_and_wrong_key():
    secret=os.urandom(32);payload=b'private records\n'*10000
    output=io.BytesIO();encrypt(io.BytesIO(payload),output,secret)
    value=output.getvalue();assert b'private records' not in value
    restored=io.BytesIO();decrypt(io.BytesIO(value),restored,secret)
    assert restored.getvalue()==payload
    with pytest.raises(InvalidTag):decrypt(io.BytesIO(value),io.BytesIO(),os.urandom(32))
    changed=bytearray(value);changed[100]^=1
    with pytest.raises(InvalidTag):decrypt(io.BytesIO(changed),io.BytesIO(),secret)
