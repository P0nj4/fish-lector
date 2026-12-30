"""Read text aloud with Fish Audio. Text on stdin.
Usage: echo hola | fish_say.py OUT.mp3 [--play] [--voice ID] [--model NAME]
       fish_say.py --speak   (reads long text in parts, keeps no files)
The API key comes from Bitwarden on each run, stays in memory, and is never printed."""
import argparse,json,os,queue,re,shlex,signal,subprocess,sys,tempfile,threading,urllib.request,urllib.error
BWS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','bws-2.1.0','bws')
# Fixed voice: without one, Fish Audio can pick a different voice on each request.
# To change it without rebuilding the app, write another voice ID in VOICE_FILE.
VOICE='e8f80fa9f51d4cad952e17d37b01a9fa'  # Uruguayan woman
VOICE_FILE=os.path.expanduser('~/.config/fish-lector/voice')
def default_voice():
    try: return open(VOICE_FILE).read().strip() or VOICE
    except OSError: return VOICE
def key():
    tok=None
    for l in open(os.path.expanduser('~/.secrets')):
        m=re.match(r'\s*(?:export\s+)?BWS_ACCESS_TOKEN\s*[=:]\s*(.*)',l)
        if m: tok=(shlex.split(m[1],comments=True) or [None])[0]
    if not tok: sys.exit('BWS_ACCESS_TOKEN is empty or missing')
    r=subprocess.run([BWS,'secret','list','--output','json'],env={**os.environ,'BWS_ACCESS_TOKEN':tok},capture_output=True,text=True,timeout=30)
    if r.returncode: sys.exit('Bitwarden failed: '+r.stderr.replace(tok,'***')[:300])
    s=json.loads(r.stdout)
    hit=[x['value'].strip() for x in s if x['key']=='FISH_AUDIO_API_KEY']
    if len(hit)!=1: sys.exit(f'FISH_AUDIO_API_KEY: {len(hit)} matches; {len(s)} secrets visible')
    return hit[0]
p=argparse.ArgumentParser(); p.add_argument('out',nargs='?'); p.add_argument('--play',action='store_true'); p.add_argument('--speak',action='store_true'); p.add_argument('--voice',default=default_voice()); p.add_argument('--model',default='s2.1-pro-free',choices=['s2.1-pro-free','s3-pro-free','s3-pro'])
a=p.parse_args(); text=sys.stdin.read().strip()
if not text: sys.exit('no text')
if not a.out and not a.speak: sys.exit('give OUT.mp3 or --speak')
def tts(t,k):
    body={'text':t,'format':'mp3','latency':'low','reference_id':a.voice}
    req=urllib.request.Request('https://api.fish.audio/v1/tts',json.dumps(body).encode(),{'Authorization':'Bearer '+k,'Content-Type':'application/json','model':a.model,'User-Agent':'tts-client/1.0'})
    try: return urllib.request.urlopen(req,timeout=60).read()
    except urllib.error.HTTPError as e: raise RuntimeError(f'Fish Audio HTTP {e.code}')
    except OSError as e: raise RuntimeError(f'Fish Audio: {e}')
def parts(t,n=400):
    out=[]; cur=''
    for s in re.split(r'(?<=[.!?:;])\s+|\n+',t):
        while len(s)>n:
            c=s.rfind(' ',0,n); c=c if c>0 else n
            if cur: out.append(cur); cur=''
            out.append(s[:c]); s=s[c:].strip()
        if cur and len(cur)+len(s)>=n: out.append(cur); cur=s
        else: cur=(cur+'\n'+s).strip()
    if cur: out.append(cur)
    return [x for x in out if re.search(r'\w',x)]
if a.speak:
    player=None
    def stop(*_):
        if player and player.poll() is None: player.kill()
        sys.exit(0)
    signal.signal(signal.SIGTERM,stop)
    k=key(); q=queue.Queue(2)
    def make():
        try:
            for t in parts(text): q.put(tts(t,k))
            q.put(None)
        except Exception as e: q.put(e)
    threading.Thread(target=make,daemon=True).start()
    with tempfile.TemporaryDirectory() as d:
        while (x:=q.get()) is not None:
            if isinstance(x,Exception): sys.exit(str(x))
            f=os.path.join(d,'a.mp3'); open(f,'wb').write(x)
            player=subprocess.Popen(['/usr/bin/afplay',f]); print('playing',flush=True); player.wait()
else:
    try: data=tts(text,key())
    except RuntimeError as e: sys.exit(str(e))
    open(a.out,'wb').write(data); print('ok',len(data),'bytes')
    if a.play: subprocess.run(['/usr/bin/afplay',a.out])
