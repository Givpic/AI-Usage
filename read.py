import os, sys, json, time, datetime, shutil, subprocess, tempfile, re, shlex
from pathlib import Path
home=Path.home()
base=home/'Library/Application Support/QuotaPeek'
settings=home/'.claude/settings.json'
cache=base/'limits.json'
def stamp(v):
    if isinstance(v,(float,int)):return v
    try:return datetime.datetime.fromisoformat(re.sub(r'\.\d+','',v).replace('Z','+00:00')).timestamp()
    except Exception:return None
def encode(rows,ts):
    return dict(rows=[dict(pct=p,reset=stamp(t)) for p,t in rows],at=ts)
def capture():
    data=json.load(sys.stdin)
    limits=data.get('rate_limits') or {}
    rows=[]
    for k in ('five_hour','seven_day'):
        d=limits.get(k) or {}
        rows.append((100-d['used_percentage'] if d.get('used_percentage')!=None else d.get('remaining_percentage'),d.get('resets_at')))
    save(cache,json.dumps(encode(rows,time.time())))
    print(data.get('model',{}).get('display_name','Claude')+' · '+' / '.join('—' if p is None else f'{p:g}%' for p,t in rows))
def save(file,s):
    with tempfile.NamedTemporaryFile(dir=file.parent,delete=False,mode='w') as f:f.write(s)
    os.replace(f.name,file)
def setup():
    base.mkdir(parents=True,exist_ok=True,mode=0o700)
    settings.parent.mkdir(exist_ok=True)
    raw=settings.read_text() if settings.exists() else '{}'
    d=json.loads(raw)
    script=base/'capture.py'
    line=dict(type='command',command='/usr/bin/python3 -I '+shlex.quote(str(script))+' capture')
    if 'statusLine' in d and d['statusLine']!=line:return dict(msg='기존 상태줄 설정 유지 · 연결 보류')
    if settings.is_symlink():return dict(msg='연결된 설정 파일 확인 필요')
    save(script,Path(__file__).read_text())
    if 'statusLine' not in d:
        if settings.exists():save(base/('settings-%d.bak'%time.time()),raw)
        d['statusLine']=line
        save(settings,json.dumps(d,ensure_ascii=False,indent=2))
    return dict(msg='Claude Code 재시작 후 대화하면 갱신됩니다')
def codex():
    root=home/'.codex/sessions'
    days=sorted(root.glob('20??/??/??'),reverse=True)[:5]
    files=sorted((f for d in days for f in d.glob('*.jsonl')),key=lambda f:f.stat().st_mtime,reverse=True)
    latest={}
    for file in files[:12]:
        with file.open('rb') as f:
            size=f.seek(0,2)
            f.seek(max(0,size-1500000))
            for line in reversed(f.read().splitlines()):
                if b'"rate_limits"' not in line:continue
                try:e=json.loads(line)
                except ValueError:continue
                r=(e.get('payload') or {}).get('rate_limits')
                if not r or r.get('limit_id') not in ('codex',None):continue
                ts=stamp(e.get('timestamp')) or 0
                if ts<=latest.get('at',0):break
                by={v.get('window_minutes'):v for v in [r.get('primary'),r.get('secondary')] if v}
                rows=[]
                for m in (300,10080):
                    d=by.get(m,{})
                    rows.append((100-d['used_percent'] if d.get('used_percent')!=None else None,d.get('resets_at')))
                if by:latest=encode(rows,ts)
                break
    return latest or dict(msg='Codex 사용 기록 대기 중')
def parse(raw):
    d=raw.get('command',raw)
    groups=d.get('data',d).get('groups',[])
    rows=[(None,None)]*2
    for g in groups:
        rows=[(None,None)]*2
        if not re.search('gemini',json.dumps(g),re.I):continue
        q=g.get('buckets') or g.get('quota_buckets') or g.get('quotas') or g.get('limits') or [g]
        if isinstance(q,dict):q=[dict(v,window=k) for k,v in q.items() if isinstance(v,dict)]
        for item in q:
            if item.get('disabled') or item.get('enabled')==False:continue
            tag=re.sub('[^a-z0-9가-힣]','',str({k:v for k,v in item.items() if 'reset' not in k.lower() and 'remaining' not in k.lower()}).lower())
            idx=1 if re.search('week|7day|168h|주간|604800',tag) else 0 if re.search('5h|fivehour|hourly|5시간|18000',tag) else None
            if idx==None:continue
            p=item.get('remaining_fraction',item.get('remainingFraction'))
            p=p*100 if p!=None else item.get('remaining_percentage')
            reset=item.get('reset_time',item.get('resetTime'))
            sec=item.get('reset_in_seconds',item.get('resetInSeconds'))
            if sec!=None and not reset:reset=time.time()+int(sec)
            rows[idx]=(p,reset)
        if any(p!=None for p,t in rows):return encode(rows,time.time())
    return dict(msg='Gemini 한도 형식 확인 필요')
def agy(i,login=False):
    exe=next((str(p) for p in [home/'.gemini/bin/agy',Path('/opt/homebrew/bin/agy'),Path('/usr/local/bin/agy'),home/'.local/bin/agy'] if p.is_file()),None)
    if not exe:return dict(msg='Antigravity CLI 설치 필요')
    folder=base/('profile'+i)
    folder.mkdir(mode=0o700,parents=True,exist_ok=True)
    env=dict(HOME=str(folder),PATH='/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin',AGY_CLI_DISABLE_AUTO_UPDATE='true',LANG='en_US.UTF-8')
    if login:
        cmd=folder/'Login.command'
        save(cmd,'#!/bin/zsh\ncd '+shlex.quote(str(folder))+'\nexec /usr/bin/env -i '+' '.join(k+'='+shlex.quote(v) for k,v in env.items())+' '+shlex.quote(exe)+' login\n')
        cmd.chmod(0o700)
        subprocess.run(['/usr/bin/open','-a','Terminal',cmd],check=True)
        return dict(msg='로그인 후 새로고침하세요')
    def run(*args):
        return subprocess.run([exe,*args],cwd=folder,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=45)
    status=run('login','--status')
    if status.returncode:return dict(msg='Google 로그인 필요')
    result=run('usage','--json')
    if result.returncode:return dict(msg='조회 실패 · 연결 확인')
    return parse(json.loads(result.stdout))
def claude():
    config=json.loads(settings.read_text()) if settings.exists() else {}
    line=config.get('statusLine') or {}
    script=base/'capture.py'
    expected='/usr/bin/python3 -I '+shlex.quote(str(script))+' capture'
    if line.get('command')!=expected or not script.is_file():
        if line and line.get('command')!=expected:
            return dict(msg='다른 상태줄 사용 중 · 기존 설정 유지')
        return dict(msg='Claude Code 상태줄을 연결하세요',connect=True)
    if cache.exists():
        report=json.loads(cache.read_text())
        if any(row.get('pct') is not None for row in report.get('rows',[])):return report
    return dict(msg='설정 완료 · 터미널에서 Claude Code를 다시 열고 대화하면 표시됩니다.')

def profile_action(mode):
    match=re.fullmatch(r'(login)?([1-9][0-9]*)',mode)
    if not match or int(match[2])<2:raise ValueError("invalid profile")
    return match[2],bool(match[1])

if __name__=='__main__':
    mode=sys.argv[1]
    if mode=='capture':capture();sys.exit()
    try:
        if mode=='setup':out=setup()
        elif mode=='0':out=claude()
        elif mode=='1':out=codex()
        else:out=agy(*profile_action(mode))
    except Exception:out=dict(msg='조회 실패 · 설정 확인')
    print(json.dumps(out))
