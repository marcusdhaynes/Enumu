import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync, symlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { verifyReleaseIntent, verifyOwnerMerge } from '../scripts/release-intent.mjs';

const repo = 'marcusdhaynes/Enumu', tag = 'v1.2.3', deb = 'Enumu_1.2.3_amd64.deb';
const intentPath = '.github/release-intents/v1.2.3.json';
const workflow = readFileSync(new URL('../.github/workflows/linux-release.yml', import.meta.url), 'utf8');
const publish = workflow.split('      - name: Verify staged bytes before making the release public\n')[1]
  .split('        run: |\n')[1].replace(/^ {10}/gm, '');
const json = (x) => JSON.stringify(x,null,2)+'\n';

function temp(t) {
  const dir = mkdtempSync(join(tmpdir(),'enumu-intent-test-'));
  t.after(() => rmSync(dir,{recursive:true,force:true}));
  return dir;
}
function fixture(t, mode) {
  const cwd = temp(t);
  const git = (...args) => execFileSync('git',args,{ cwd, encoding:'utf8',stdio:['ignore','pipe','pipe'] }).trim();
  git('init','-b','main');
  git('config','user.name','Fixture');
  git('config','user.email','fixture@example.invalid');
  writeFileSync(join(cwd,'source'),'app\n');
  git('add','.'); git('commit','-m','source');
  const before = git('rev-parse','HEAD'), tree = git('rev-parse','HEAD^{tree}');
  const intent = {schema:1,appId:'com.somniel.enumu',version:'1.2.3',artifact:deb,sourceSha:before,sourceTree:tree};
  mkdirSync(join(cwd,'.github/release-intents'),{recursive:true});
  if(mode==='version')intent.version='1.2.4';
  if(mode==='artifact')intent.artifact='test.exe';
  if(mode==='sha')intent.sourceSha='a'.repeat(40);
  if(mode==='tree')intent.sourceTree='b'.repeat(40);
  if(mode==='id')intent.appId='another.app';
  if(mode==='code')writeFileSync(join(cwd,'source'),'unapproved source change\n');
  if(mode==='modified') {
    writeFileSync(join(cwd,intentPath),json({...intent,schema:0}));
    git('add','.'); git('commit','-m','old intent');
  }
  if(mode==='symlink')symlinkSync('../../source',join(cwd,intentPath));
  else writeFileSync(join(cwd,mode==='filename'?intentPath.replace('1.2.3','01.2.3'):intentPath),
    mode==='duplicate'?json(intent).replace('"schema": 1,','"schema": 1,\n  "schema": 1,'):json(intent));
  const parent = git('rev-parse','HEAD');
  git('add','-A');git('commit','-m','intent');
  const after = git('rev-parse','HEAD');
  git('update-ref','refs/remotes/origin/main',mode==='unmerged'?before:after);
  const env = {repository:repo,eventName:'push',ref:'refs/heads/main',sha:after};
  const event = {repository:{full_name:repo},ref:env.ref,created:false,deleted:false,forced:false,before:mode==='modified'?parent:before,after};
  return {cwd,env,event,tree};
}

test('exact main intent pins source, version, artifact and tree', (t) => {
  const f=fixture(t);
  assert.deepEqual(verifyReleaseIntent(f),{tag,sourceSha:f.event.before,sourceTree:f.tree});
});
for(const mode of ['version','artifact','sha','tree','id','code','modified','symlink','filename','duplicate','unmerged']){
  test('reject '+mode,(t)=>assert.throws(()=>verifyReleaseIntent(fixture(t,mode))));
}
test('reject untrusted push context',(t)=>{
 const f=fixture(t);
 for(const env of [{eventName:'pull_request'},{ref:'refs/heads/staging'},{repository:'fork/Enumu'},{sha:f.event.before}]){
   assert.throws(()=>verifyReleaseIntent({...f,env:{...f.env,...env}}));
 }
 for(const event of [{forced:true},{created:true},{deleted:true},{before:'0'.repeat(40)},{ref:'refs/tags/v1.2.3'}]){
   assert.throws(()=>verifyReleaseIntent({...f,event:{...f.event,...event}}));
 }
});

test('exact owner-merged primary pull request only; direct pushes and forks do not qualify',()=>{
 const sha='a'.repeat(40);
 const pr={merged:true,merge_commit_sha:sha,base:{ref:'main',repo:{full_name:repo}},head:{repo:{full_name:repo}},merged_by:{login:'marcusdhaynes'}};
 assert.doesNotThrow(()=>verifyOwnerMerge(pr,sha));
 for(const patch of [{merged:false},{merge_commit_sha:'0'.repeat(40)},{merged_by:{login:'someone'}},{head:{repo:{full_name:'fork/Enumu'}}},{base:{ref:'other',repo:{full_name:repo}}}]){
   assert.throws(()=>verifyOwnerMerge({...pr,...patch},sha));
 }
 assert.throws(()=>verifyOwnerMerge(undefined,sha));
});

function mockedPublish(t, flags={}) {
 const d=temp(t), bin=join(d,'bin'), stage=join(d,'release'), state=join(d,'state.json');
 mkdirSync(bin);mkdirSync(stage);
 const sha='a'.repeat(40),tree='b'.repeat(40);
 const bytes='synthetic file, not an installer\n';
 writeFileSync(join(stage,deb),bytes);
 writeFileSync(join(stage,'SHA256SUMS.txt'),createHash('sha256').update(bytes).digest('hex')+'  '+deb+'\n');
 writeFileSync(join(stage,'BUILD-PROVENANCE.txt'),'Tag: '+tag+'\nCommit: '+(flags.badProvenance?tree:sha)+'\nSource tree: '+tree+'\n');
 writeFileSync(state,JSON.stringify({flags,sha,tree,tag,deb,trace:[],ref:!!(flags.legacy||flags.tagExists),draft:false}));
 const cli=String.raw`#!/usr/bin/env node
const fs=require('node:fs'),a=process.argv.slice(2),f=process.env.MOCK_STATE,s=JSON.parse(fs.readFileSync(f));
const ref='refs/tags/'+s.tag,files=[s.deb,'SHA256SUMS.txt','BUILD-PROVENANCE.txt'];
const save=(name)=>{s.trace.push(name);fs.writeFileSync(f,JSON.stringify(s));};
const out=x=>process.stdout.write(JSON.stringify(x)+'\n');
if(a[0]==='release'&&a[1]==='create'){
 if(!s.ref||s.draft||s.flags.releaseExists||a[2]!==s.tag||!a.includes('--verify-tag')||!a.includes('--draft'))process.exit(31);
 s.draft=true;save('draft');
}else if(a.includes('POST')){
 if(!a.includes('repos/marcusdhaynes/Enumu/git/refs')||!a.includes('ref='+ref)||!a.includes('sha='+s.sha)||s.ref)process.exit(32);
 save('post-tag');if(s.flags.postConflict)process.exit(33);
 s.ref=true;save('tag');out({ref,object:{type:'commit',sha:s.sha}});
}else if(a.includes('PATCH')){
 if(!s.draft||!a.includes('draft=false'))process.exit(34);
 save('promote');out({draft:false});
}else if(a.some(x=>x.endsWith('/git/commits/'+s.sha))){
 out({sha:s.sha,tree:{sha:s.flags.remoteMismatch?'c'.repeat(40):s.tree}});
}else if(a.some(x=>x.endsWith('/git/matching-refs/tags/'+s.tag))){
 if(s.flags.lookupFailure)process.exit(35);
 out(s.ref?[{ref}]:[{ref:ref+'0'}]);
}else if(a.some(x=>x.endsWith('/git/ref/tags/'+s.tag))){
 out({ref,object:{type:'commit',sha:s.flags.movedTag?'c'.repeat(40):s.sha}});
}else if(a.some(x=>x.includes('/releases?per_page='))){
 out(s.draft||s.flags.releaseExists?[[{tag_name:s.tag,id:10,draft:!s.flags.publicRelease}]]:[[]]);
}else if(a.some(x=>x.includes('/releases/10/assets?per_page='))){
 out([files.map((name,i)=>({name,id:i+1,state:'uploaded'}))]);
}else if(a.some(x=>/\/releases\/assets\/[1-3]$/.test(x))){
 const id=Number(a.at(-1).split('/').at(-1));
 process.stdout.write(fs.readFileSync(files[id-1]));
 if(s.flags.corrupt&&id===1)process.stdout.write('altered bytes');
}else{throw Error(JSON.stringify(a));}
`;
 writeFileSync(join(bin,'gh'),cli,{mode:0o700});
 const r=spawnSync('bash',['-c',publish],{cwd:d,encoding:'utf8',env:{
  PATH:bin+':'+process.env.PATH,MOCK_STATE:state,
  GITHUB_REF:flags.legacy?'refs/tags/'+tag:'refs/heads/main',
  GITHUB_REF_NAME:flags.legacy?tag:'main',GITHUB_EVENT_NAME:flags.pr?'pull_request':'push',GITHUB_REPOSITORY:repo,
  INTENT_TAG:tag,INTENT_SOURCE:sha,INTENT_TREE:tree,EVENT_BEFORE:flags.badBefore?tree:sha,
 }});
 return {...r,trace:JSON.parse(readFileSync(state,'utf8')).trace};
}
test('intent creates only the exact new tag before staging, comparing and promoting the draft',(t)=>{
 const r=mockedPublish(t);
 assert.equal(r.status,0,r.stderr);assert.deepEqual(r.trace,['post-tag','tag','draft','promote']);
});
test('legacy tag route never creates a tag',(t)=>{
 const r=mockedPublish(t,{legacy:true});
 assert.equal(r.status,0,r.stderr);assert.deepEqual(r.trace,['draft','promote']);
});
for(const [name,flags,trace] of [
 ['existing tag',{tagExists:true},[]],
 ['existing draft',{releaseExists:true},[]],
 ['existing public release',{releaseExists:true,publicRelease:true},[]],
 ['lookup failure',{lookupFailure:true},[]],
 ['creation race',{postConflict:true},['post-tag']],
 ['source provenance mismatch',{badProvenance:true},[]],
 ['event pin mismatch',{badBefore:true},[]],
 ['remote tree mismatch',{remoteMismatch:true},[]],
 ['pull request',{pr:true},[]],
 ['unverified remote bytes',{corrupt:true},['post-tag','tag','draft']],
 ['tag moved after staging',{movedTag:true},['post-tag','tag','draft']],
]){
 test('publisher rejects '+name,(t)=>{
  const r=mockedPublish(t,flags);assert.notEqual(r.status,0);assert.deepEqual(r.trace,trace);
 });
}
