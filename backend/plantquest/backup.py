"""Streaming authenticated encryption for private database backups (AES-256-GCM)."""
import argparse, os, sys
from pathlib import Path
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

HEADER=b'PQBK1'
def encrypt(source,target,key):
    nonce=os.urandom(12)
    worker=Cipher(algorithms.AES(key),modes.GCM(nonce)).encryptor()
    worker.authenticate_additional_data(HEADER)
    target.write(HEADER+nonce)
    while chunk:=source.read(65536):target.write(worker.update(chunk))
    target.write(worker.finalize());target.write(worker.tag)

def decrypt(source,target,key):
    if source.read(5)!=HEADER:raise ValueError('Unsupported backup format')
    nonce=source.read(12)
    source.seek(-16,2);end=source.tell();tag=source.read(16);source.seek(17)
    worker=Cipher(algorithms.AES(key),modes.GCM(nonce,tag)).decryptor()
    worker.authenticate_additional_data(HEADER)
    while source.tell()<end:target.write(worker.update(source.read(min(65536,end-source.tell()))))
    target.write(worker.finalize())

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('operation',choices=['encrypt','decrypt'])
    parser.add_argument('--key',required=True);parser.add_argument('--input')
    args=parser.parse_args();key=bytes.fromhex(Path(args.key).read_text().strip())
    if len(key)!=32:raise ValueError('A separate 32-byte backup key is required')
    if args.operation=='encrypt':encrypt(sys.stdin.buffer,sys.stdout.buffer,key)
    else:
        with open(args.input,'rb') as source:decrypt(source,sys.stdout.buffer,key)
