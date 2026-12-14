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
    save(Path(__file__).resolve().parent/'limits.json',json.dumps(encode(rows,time.time())))
    print(data.get('model',{}).get('display_name','Claude')+' · '+' / '.join('—' if p is None else f'{p:g}%' for p,t in rows))
def save(file,s):
    with tempfile.NamedTemporaryFile(dir=file.parent,delete=False,mode='w') as f:f.write(s)
    os.replace(f.name,file)
def setup(base=base,settings=settings):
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
def codex(root=home/'.codex/sessions'):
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
def auth_error(result):
    # Classify locally; never forward raw CLI errors or URLs to the UI.
    message = str(result.stderr or b'', 'utf-8', 'replace').lower() + ' ' + str(result.stdout or b'', 'utf-8', 'replace').lower()
    if re.search(r'(?:session|token|credentials?).{0,16}expired|invalid_grant|unauthorized|\b401\b', message):
        return dict(auth='expired', msg='인증 만료 · 다시 로그인하세요')
    if 'no workspace selected' in message:
        return dict(auth='workspace', msg='워크스페이스 연결이 필요합니다')
    if re.search(r'not signed in|not logged in|unauthenticated|no credentials|login required|auth login|agy login',message):
        return dict(auth='required',msg='로그인이 필요합니다')
    return dict(msg='일시적으로 조회할 수 없습니다 · 새로고침하세요')

def managed(name):
    import sys
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    import installer
    return installer.location(base,name)

def missing(name):
    return dict(msg=name+' CLI 설치 필요 · 앱 전용 폴더에 설치',install=True)

def agy(i,login=False):
    exe=next((str(p) for p in [managed('agy'),home/'.gemini/bin/agy',Path('/opt/homebrew/bin/agy'),Path('/usr/local/bin/agy'),home/'.local/bin/agy'] if p.is_file()),None)
    if not exe:return missing('Antigravity')
    folder=base/('profile'+i)
    folder.mkdir(mode=0o700,parents=True,exist_ok=True)
    env=dict(HOME=str(folder),PATH='/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin',AGY_CLI_DISABLE_AUTO_UPDATE='true',LANG='en_US.UTF-8')
    # Restrict this child only. Never change the system keychain or share the main HOME.
    command=['/usr/bin/sandbox-exec','-p','(version 1)(allow default)(deny process-exec (literal "/usr/bin/security"))',exe]
    if login:
        cmd=folder/'Login.command'
        save(cmd,'#!/bin/zsh\ncd '+shlex.quote(str(folder))+'\nexec /usr/bin/env -i '+' '.join(k+'='+shlex.quote(v) for k,v in env.items())+' '+shlex.join(command)+' login\n')
        cmd.chmod(0o700)
        subprocess.run(['/usr/bin/open','-a','Terminal',cmd],check=True)
        return dict(msg='로그인 후 새로고침하세요')
    def run(*args):
        return subprocess.run([*command,*args],cwd=folder,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=45)
    status=run('login','--status')
    if status.returncode:
        if b'sandbox_apply' in status.stderr:return dict(msg='키체인 보호를 적용할 수 없어 조회 중지')
        return auth_error(status)
    result=run('usage','--json')
    if result.returncode:return auth_error(result)
    return parse(json.loads(result.stdout))
def claude():
    live = base / "claude-usage.json"
    try:
        managed_path = managed("claude")
        import claude_usage
        binary = next(p for p in [home/".local/bin/claude", Path("/opt/homebrew/bin/claude"),
                                   Path("/usr/local/bin/claude"), managed_path] if p.is_file())
        result = claude_usage.query(home, binary)
        if result:
            try:
                base.mkdir(mode=0o700, parents=True, exist_ok=True)
                save(live, json.dumps(result))
            except OSError:
                pass
            return result
    except Exception:
        pass
    previous = []
    for file in (live, cache):
        try:
            record = json.loads(file.read_text())
            if any(r.get("pct") is not None and (r.get("reset") or 0)>time.time()
                   for r in record.get("rows", [])):
                previous.append(record)
        except (OSError, ValueError):
            continue
    if previous:
        return dict(max(previous,key=lambda r:r["at"]),source="cached")
    return claude_setup_status()

def claude_setup_status():
    config=json.loads(settings.read_text()) if settings.exists() else {}
    line=config.get('statusLine') or {}
    script=base/'capture.py'
    expected='/usr/bin/python3 -I '+shlex.quote(str(script))+' capture'
    if line.get('command')!=expected or not script.is_file():
        if line and line.get('command')!=expected:
            return dict(msg='다른 상태줄 사용 중 · 기존 설정 유지')
        return dict(msg='Claude Code 상태줄을 연결하세요',connect=True)
    return dict(msg='Claude 실시간 조회 실패 · Claude Code 로그인과 /usage를 확인하세요.')

def profile_action(mode):
    match=re.fullmatch(r'(login)?([1-9][0-9]*)',mode)
    if not match or int(match[2])<2:raise ValueError("invalid profile")
    return match[2],bool(match[1])

def higgs_balance(raw):
    if not isinstance(raw,dict):return None
    for key in ('credits_exact','credits','available_credits','balance'):
        v=raw.get(key)
        if isinstance(v,(int,float,str)) and not isinstance(v,bool) and re.fullmatch(r'[0-9]+(?:\.[0-9]+)?',str(v)):
            return str(v)
    for key in ('data','account','workspace','balance','credits'):
        found=higgs_balance(raw.get(key))
        if found is not None:return found
    return None

def workspace_report(raw):
    spaces = raw.get("workspaces", raw.get("data")) if isinstance(raw, dict) else raw
    if not isinstance(spaces, list) or not all(isinstance(s, dict) for s in spaces):
        return dict(msg="워크스페이스 목록 형식 확인 필요")
    if not spaces:
        return dict(msg="사용 가능한 워크스페이스가 없습니다")
    selected = spaces if len(spaces) == 1 else [s for s in spaces if s.get("is_selected") is True]
    if len(selected) != 1:
        return dict(auth="workspace", msg="잔액을 확인할 워크스페이스를 선택하세요")
    credits = higgs_balance(selected[0])
    if credits is None:
        return dict(msg="크레딧 형식 확인 필요")
    credits = format(float(credits), ",.2f").rstrip("0").rstrip(".")
    return dict(at=time.time(), msg="남은 크레딧  " + credits)

def service_action(mode):
    match=re.fullmatch(r'(agy|higgs|claude|codex):(open|read|choose):([1-9][0-9]*)',mode)
    if not match or int(match[3])<2:raise ValueError('invalid service')
    provider,action,i=match.groups()
    if action=='choose' and provider!='higgs':raise ValueError('invalid provider')
    if provider=='agy':return agy(i,action=='open')
    folder=base/('profile'+i)/provider
    folder.mkdir(mode=0o700,parents=True,exist_ok=True)
    env=dict(HOME=str(folder),PATH='/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin',LANG='en_US.UTF-8')
    tools=['higgsfield','higgs'] if provider=='higgs' else [provider]
    paths=[home/'.local/bin',Path('/opt/homebrew/bin'),Path('/usr/local/bin'),home/'.npm-global/bin']
    exe=next((str(p/name) for p in paths for name in tools if (p/name).is_file()),None)
    if managed(provider).is_file():exe=str(managed(provider))
    if not exe:return missing(tools[0])
    if provider=='codex':
        env['CODEX_HOME']=str(folder/'.codex')
        if action=='read':
            return codex(folder/'.codex/sessions') if (folder/'.codex/sessions').exists() else dict(msg='실행을 눌러 별도 Codex 계정으로 로그인하세요.')
    if provider=='claude':
        env['CLAUDE_CONFIG_DIR']=str(folder/'.claude')
        if action=='read':
            return json.loads((folder/'limits.json').read_text()) if (folder/'limits.json').exists() else dict(msg='실행을 누르고 별도 Claude Code 계정에서 대화하세요.')
        result=setup(folder,folder/'.claude/settings.json')
        if '보류' in result['msg']:return result
    if not exe:return dict(msg=tools[0]+' CLI 설치 경로 확인 필요')
    if action in ('open','choose'):
        cmd=folder/'Start.command'
        env['PATH']=str(Path(exe).parent)+':'+env['PATH']
        prefix='/usr/bin/env -i '+' '.join(k+'='+shlex.quote(v) for k,v in env.items())+' '+shlex.quote(exe)
        lines=['#!/bin/zsh','cd '+shlex.quote(str(folder))+' || exit 1']
        if provider=='higgs':
            if action=='open':
                lines.append(prefix+' auth login || exit 1')
            else:
                lines.extend([prefix+' workspace list || exit 1',
                              'read "wid?Workspace ID: "',
                              'if [[ -n "$wid" ]]; then '+prefix+' workspace set "$wid"; fi'])
        else:lines.append('exec '+prefix)
        save(cmd,'\n'.join(lines)+'\n')
        cmd.chmod(0o700)
        subprocess.run(['/usr/bin/open','-a','Terminal',cmd],check=True)
        return dict(msg='터미널에서 계정을 연결한 뒤 새로고침하세요.')
    r=subprocess.run([exe,'workspace','list','--json'],env=env,cwd=folder,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=25)
    if r.returncode:return auth_error(r)
    return workspace_report(json.loads(r.stdout))

if __name__=='__main__':
    mode=sys.argv[1]
    if mode=='capture':capture();sys.exit()
    try:
        if mode.startswith('install:'):
            name=mode.split(':',1)[1]
            managed(name)
            import installer
            try:
                installer.install(base,name)
                out=dict(installed=True)
            except ValueError:out=dict(install=True,msg='설치 파일 검증 실패 · 설치하지 않았습니다')
            except Exception:out=dict(install=True,msg='설치 실패 · 연결과 저장 공간을 확인하세요')
        elif mode=='setup':out=setup()
        elif mode=='0':out=claude()
        elif mode=='1':out=codex()
        elif ":" in mode:out=service_action(mode)
        else:out=agy(*profile_action(mode))
    except Exception:out=dict(msg='조회 실패 · 설정 확인')
    if re.fullmatch(r'agy:read:[0-9]+',mode):
        folder=base/('profile'+mode.split(':')[-1])
        if folder.is_dir():
            try:save(folder/'last-check.json',json.dumps(dict(at=time.time(),ok=bool(out.get('rows')),auth=out.get('auth'))))
            except OSError:pass
    print(json.dumps(out))
